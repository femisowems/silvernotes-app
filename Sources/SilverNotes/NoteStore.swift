import Foundation
import AppKit

/// Local-first persistence for SilverNotes v0.1.0.
///
/// Storage choice (documented deviation from the research register, which
/// recommended SQLite via a third-party dependency): this first build is
/// deliberately dependency-free, so the store is a single versioned JSON
/// document (`store.json`, `schemaVersion` field) in Application Support,
/// written atomically, with rotating backup snapshots alongside. The Codable
/// models are storage-agnostic, so migrating this document into SQLite later
/// is a store-layer change only — no view or editor code depends on JSON.
///
/// Attachments choice (revised v0.4.0, audit 6.11): dropped IMAGES are
/// copied (embedded) into the app's Attachments directory; dropped files
/// of other kinds are LINKED — the attachment records the original path
/// and no copy is made, per the design package's "linked, not copied —
/// images are embedded" rule. A linked file that later moves renders a
/// missing-file state on its card. Attachments embedded by earlier
/// versions are untouched.
final class NoteStore {

    static let shared = NoteStore()

    private(set) var data: StoreData = .empty

    /// Called after *structural* changes (folder/note create, delete, pin,
    /// fold, colour, mode, trash, restore). Body edits from typing do NOT
    /// fire this — the editing card already has the text; a full reload
    /// mid-typing would destroy the editor state.
    var onStructuralChange: (() -> Void)?

    /// The most recent save failure, cleared by the next successful
    /// save (v0.7.7). Before this, save() swallowed encode/write
    /// errors entirely: a disk-full or permissions failure silently
    /// diverged the in-memory store from store.json, and the user
    /// learned about it only as "my notes reverted."
    private(set) var lastSaveError: Error?

    /// Called when a save fails (see lastSaveError). No UI consumes
    /// this yet — it exists so the failure is observable (and a
    /// future surface can hook in) instead of silent.
    var onSaveError: ((Error) -> Void)?

    // MARK: Locations

    let rootDirectory: URL
    var storeFileURL: URL { rootDirectory.appendingPathComponent("store.json") }
    var attachmentsDirectory: URL { rootDirectory.appendingPathComponent("Attachments", isDirectory: true) }
    var backupsDirectory: URL { rootDirectory.appendingPathComponent("Backups", isDirectory: true) }

    private var saveTimer: Timer?
    private var lastBackupAt: Date = .distantPast

    /// `baseDirectory` is a test seam: production passes nil and gets
    /// the Application Support default below; tests pass a temporary
    /// directory so a store can be built (and reloaded) against
    /// throwaway storage. The "SilverNotes" component is appended
    /// either way, exactly as the default path has always been built.
    init(baseDirectory: URL? = nil) {
        // CI-probe seam: SILVERNOTES_STORE_BASE redirects the store to a
        // throwaway directory so the probe (Probe.swift) can run the real
        // app against seeded data without touching a real user's notes.
        // Never set outside CI; unset, behaviour is exactly as before.
        let envBase = ProcessInfo.processInfo.environment["SILVERNOTES_STORE_BASE"]
            .flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0) }
        let base = baseDirectory
            ?? envBase
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        rootDirectory = base.appendingPathComponent("SilverNotes", isDirectory: true)
    }

    // MARK: Load / save

    func load() {
        let fm = FileManager.default
        try? fm.createDirectory(at: rootDirectory, withIntermediateDirectories: true)
        try? fm.createDirectory(at: attachmentsDirectory, withIntermediateDirectories: true)
        try? fm.createDirectory(at: backupsDirectory, withIntermediateDirectories: true)

        // Only write the store back at the end if something actually
        // changed (seeded, restored from backup, or trash purged) — a
        // clean load of an existing store leaves the file untouched.
        var changed = false
        if let raw = try? Data(contentsOf: storeFileURL),
           let decoded = try? JSONDecoder.storeDecoder.decode(StoreData.self, from: raw) {
            data = decoded
        } else if fm.fileExists(atPath: storeFileURL.path) {
            // Corrupt store: quarantine it, never delete it, then try the
            // newest backup before falling back to seed content.
            let quarantine = rootDirectory.appendingPathComponent("store-corrupt-\(Int(Date().timeIntervalSince1970)).json")
            try? fm.moveItem(at: storeFileURL, to: quarantine)
            if !restoreNewestBackup() {
                seedIfNeeded()
            }
            changed = true
        } else {
            seedIfNeeded()
            changed = true
        }
        // Notes default to expanded (v0.6.0): folded state is
        // session-only, so a load — which is to say, an app launch —
        // unfolds every note. Folding still works exactly as before
        // within the session (gear menu, footer double-click,
        // fold-all); it just no longer survives a relaunch.
        for i in data.notes.indices where data.notes[i].isFolded {
            data.notes[i].isFolded = false
            changed = true
        }
        let noteCountBeforePurge = data.notes.count
        purgeExpiredTrash()
        if data.notes.count != noteCountBeforePurge { changed = true }
        if changed { save() }
    }

    /// Atomic write of the whole document. Small data, called on a debounce
    /// for typing and immediately for structural changes. Failures are
    /// recorded (lastSaveError), reported (onSaveError), and logged —
    /// never swallowed (v0.7.7).
    func save() {
        do {
            let raw = try JSONEncoder.storeEncoder.encode(data)
            try raw.write(to: storeFileURL, options: [.atomic])
        } catch {
            lastSaveError = error
            logSaveFailure(error)
            onSaveError?(error)
            return
        }
        lastSaveError = nil
        makeBackupIfDue()
    }

    /// Appends one line per failure to save-errors.log in the store
    /// directory — the same spirit as App.swift's last-exception.log,
    /// but append-only: save failures can repeat, and the history is
    /// the diagnostic. Best-effort throughout: failing to log a
    /// failure must never itself throw.
    private func logSaveFailure(_ error: Error) {
        let line = "\(ISO8601DateFormatter().string(from: Date())) save failed: \(error.localizedDescription)\n"
        let logURL = rootDirectory.appendingPathComponent("save-errors.log")
        if let handle = try? FileHandle(forWritingTo: logURL) {
            handle.seekToEndOfFile()
            handle.write(Data(line.utf8))
            handle.closeFile()
        } else {
            try? line.write(to: logURL, atomically: true, encoding: .utf8)
        }
    }

    /// Debounced save used by the editor while typing.
    func scheduleSave() {
        saveTimer?.invalidate()
        saveTimer = Timer.scheduledTimer(withTimeInterval: 0.6, repeats: false) { [weak self] _ in
            self?.save()
        }
    }

    private func makeBackupIfDue() {
        let now = Date()
        guard now.timeIntervalSince(lastBackupAt) > 3600 else { return }
        lastBackupAt = now
        let name = "store-backup-\(Int(now.timeIntervalSince1970)).json"
        let dest = backupsDirectory.appendingPathComponent(name)
        try? FileManager.default.copyItem(at: storeFileURL, to: dest)
        // Keep the 7 newest snapshots. Backup file names embed the epoch
        // second, so sorting by name sorts by age.
        let files = (try? FileManager.default.contentsOfDirectory(at: backupsDirectory,
                                                                  includingPropertiesForKeys: nil)) ?? []
        let sorted = files.sorted { $0.lastPathComponent > $1.lastPathComponent }
        for old in sorted.dropFirst(7) { try? FileManager.default.removeItem(at: old) }
    }

    @discardableResult
    private func restoreNewestBackup() -> Bool {
        let files = (try? FileManager.default.contentsOfDirectory(at: backupsDirectory,
                                                                  includingPropertiesForKeys: nil)) ?? []
        let sorted = files.sorted { $0.lastPathComponent > $1.lastPathComponent }
        for file in sorted {
            if let raw = try? Data(contentsOf: file),
               let decoded = try? JSONDecoder.storeDecoder.decode(StoreData.self, from: raw) {
                data = decoded
                return true
            }
        }
        return false
    }

    // MARK: Queries

    /// False only in the genuine first-run state: a fresh (or freshly
    /// seeded) store in which the user has not yet created a note of
    /// their own. Drives the welcome variant of the empty-folder state.
    var hasUserCreatedNote: Bool { data.userCreatedNote }

    var folders: [SNFolder] {
        data.folders.sorted { a, b in
            if a.isPinned != b.isPinned { return a.isPinned }
            return a.sortIndex < b.sortIndex
        }
    }

    func folder(id: UUID) -> SNFolder? { data.folders.first { $0.id == id } }

    func notes(in folderID: UUID) -> [SNNote] {
        data.notes
            .filter { $0.folderID == folderID && $0.deletedAt == nil }
            .sorted { a, b in
                if a.isPinned != b.isPinned { return a.isPinned }
                return a.sortIndex < b.sortIndex
            }
    }

    func note(id: UUID) -> SNNote? { data.notes.first { $0.id == id } }

    /// Every live note across all folders (the folder home's All Notes
    /// view, audit 4.29): pinned first, then manual order.
    var allNotes: [SNNote] {
        data.notes
            .filter { $0.deletedAt == nil }
            .sorted { a, b in
                if a.isPinned != b.isPinned { return a.isPinned }
                return a.sortIndex < b.sortIndex
            }
    }

    /// Every pinned live note (the folder home's Pinned view, audit 4.30).
    var pinnedNotes: [SNNote] {
        data.notes
            .filter { $0.deletedAt == nil && $0.isPinned }
            .sorted { $0.sortIndex < $1.sortIndex }
    }

    var pinnedNoteCount: Int { data.notes.filter { $0.deletedAt == nil && $0.isPinned }.count }

    func noteCount(in folderID: UUID) -> Int {
        data.notes.filter { $0.folderID == folderID && $0.deletedAt == nil }.count
    }

    var trashedNotes: [SNNote] {
        data.notes.filter { $0.deletedAt != nil }
            .sorted { ($0.deletedAt ?? .distantPast) > ($1.deletedAt ?? .distantPast) }
    }

    /// Search across all folders, title matches first, then body matches.
    func search(_ query: String) -> [SNNote] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return [] }
        let live = data.notes.filter { $0.deletedAt == nil }
        let titleHits = live.filter { $0.title.lowercased().contains(q) }
        let bodyHits = live.filter { !$0.title.lowercased().contains(q) && $0.body.lowercased().contains(q) }
        return titleHits + bodyHits
    }

    // MARK: Folder mutations

    @discardableResult
    func createFolder(name: String) -> SNFolder {
        let nextIndex = (data.folders.map(\.sortIndex).max() ?? 0) + 1
        let folder = SNFolder(name: name, sortIndex: nextIndex)
        data.folders.append(folder)
        save(); onStructuralChange?()
        return folder
    }

    func renameFolder(id: UUID, to name: String) {
        guard let i = data.folders.firstIndex(where: { $0.id == id }) else { return }
        data.folders[i].name = name
        save(); onStructuralChange?()
    }

    func toggleFolderPin(id: UUID) {
        guard let i = data.folders.firstIndex(where: { $0.id == id }) else { return }
        data.folders[i].isPinned.toggle()
        save(); onStructuralChange?()
    }

    /// Deleting a folder moves its live notes to the Trash (recoverable)
    /// rather than destroying them.
    func deleteFolder(id: UUID) {
        let now = Date()
        for i in data.notes.indices where data.notes[i].folderID == id && data.notes[i].deletedAt == nil {
            data.notes[i].deletedAt = now
        }
        data.folders.removeAll { $0.id == id }
        save(); onStructuralChange?()
    }

    // MARK: Note mutations

    /// New notes land at the TOP of their folder. `mode` is the
    /// rendering mode the note starts in (the note-kind presets in
    /// the + menu pass .code / .plain; every other caller keeps the
    /// .standard default).
    @discardableResult
    func createNote(in folderID: UUID, body: String = "", mode: NoteMode = .standard) -> SNNote {
        let topIndex = (data.notes.filter { $0.folderID == folderID }.map(\.sortIndex).min() ?? 1) - 1
        let note = SNNote(folderID: folderID, body: body, mode: mode, sortIndex: topIndex)
        data.notes.append(note)
        // Every creation path funnels through here (new-note button,
        // capture field, drop-to-create), so this is the one place the
        // first-run flag flips. seedIfNeeded() resets it after seeding —
        // seed content is not the user creating a note.
        data.userCreatedNote = true
        save(); onStructuralChange?()
        return note
    }

    /// A full copy of a note, placed directly BELOW the original in
    /// the same folder's live ordering: the copy's sortIndex is the
    /// midpoint between the original's and the next note down (or
    /// original + 1 when the original is last). Content fields carry
    /// over (body, mode, colour, pin); identity does not — new id,
    /// fresh timestamps, never folded, never trashed. Attachments get
    /// new ids too: linked attachments are copied as records (the
    /// file stays where it lives), while embedded files are copied
    /// into the new note's own Attachments directory and get a fresh
    /// thumbnail — a duplicate must survive the original's deletion.
    /// An embedded file that cannot be copied is skipped rather than
    /// failing the whole duplicate.
    @discardableResult
    func duplicateNote(id: UUID) -> SNNote? {
        guard let original = note(id: id) else { return nil }
        let now = Date()

        let nextBelow = data.notes
            .filter { $0.folderID == original.folderID && $0.deletedAt == nil
                      && $0.id != original.id && $0.sortIndex > original.sortIndex }
            .map(\.sortIndex)
            .min()
        let sortIndex = nextBelow.map { (original.sortIndex + $0) / 2 } ?? original.sortIndex + 1

        let newID = UUID()
        var attachments: [SNAttachment] = []
        for attachment in original.attachments {
            if attachment.isLinked {
                var record = attachment
                record.id = UUID()
                attachments.append(record)
                continue
            }
            // Embedded: copy the file (under its on-disk name, which
            // can carry a de-clobbering suffix the display name lacks)
            // into the new note's directory before building the
            // record, so makeThumbnail can resolve it through the
            // record's relativePath.
            let source = attachmentURL(attachment)
            let noteDir = attachmentsDirectory.appendingPathComponent(newID.uuidString, isDirectory: true)
            try? FileManager.default.createDirectory(at: noteDir, withIntermediateDirectories: true)
            let destination = noteDir.appendingPathComponent(source.lastPathComponent)
            do {
                try FileManager.default.copyItem(at: source, to: destination)
            } catch {
                continue
            }
            let copied = SNAttachment(
                fileName: attachment.fileName,
                relativePath: "\(newID.uuidString)/\(destination.lastPathComponent)",
                isImage: attachment.isImage,
                origin: attachment.origin
            )
            makeThumbnail(for: copied)
            attachments.append(copied)
        }

        let copy = SNNote(id: newID,
                          folderID: original.folderID,
                          body: original.body,
                          mode: original.mode,
                          color: original.color,
                          isPinned: original.isPinned,
                          isFolded: false,
                          sortIndex: sortIndex,
                          createdAt: now,
                          updatedAt: now,
                          deletedAt: nil,
                          attachments: attachments)
        data.notes.append(copy)
        save(); onStructuralChange?()
        return copy
    }

    /// Body edits from typing: persist (debounced) without a structural
    /// reload, and without touching sort order.
    func updateNoteBody(id: UUID, body: String) {
        guard let i = data.notes.firstIndex(where: { $0.id == id }) else { return }
        data.notes[i].body = body
        data.notes[i].updatedAt = Date()
        scheduleSave()
    }

    func setNoteMode(id: UUID, mode: NoteMode) {
        guard let i = data.notes.firstIndex(where: { $0.id == id }) else { return }
        // Mode is rendering-only: body is deliberately untouched here.
        data.notes[i].mode = mode
        save(); onStructuralChange?()
    }

    func setNoteColor(id: UUID, color: NoteColorToken) {
        guard let i = data.notes.firstIndex(where: { $0.id == id }) else { return }
        data.notes[i].color = color
        save(); onStructuralChange?()
    }

    /// Moves a note to another folder (v0.8.0, the gear menu's Move
    /// to Folder page). The note lands at the END of the target
    /// folder's manual order — its sortIndex becomes the folder's
    /// current maximum + 1 — so the move reads as deliberate filing,
    /// not a shuffle. A move to the folder it already lives in (or a
    /// folder that doesn't exist) is a no-op.
    func moveNote(id: UUID, to folderID: UUID) {
        guard let i = data.notes.firstIndex(where: { $0.id == id }),
              data.notes[i].folderID != folderID,
              folder(id: folderID) != nil else { return }
        let maxIndex = data.notes
            .filter { $0.folderID == folderID && $0.deletedAt == nil }
            .map { $0.sortIndex }
            .max() ?? 0
        data.notes[i].folderID = folderID
        data.notes[i].sortIndex = maxIndex + 1
        data.notes[i].updatedAt = Date()
        save(); onStructuralChange?()
    }

    func toggleNotePin(id: UUID) {
        guard let i = data.notes.firstIndex(where: { $0.id == id }) else { return }
        data.notes[i].isPinned.toggle()
        save(); onStructuralChange?()
    }

    func setNoteFolded(id: UUID, folded: Bool) {
        guard let i = data.notes.firstIndex(where: { $0.id == id }) else { return }
        data.notes[i].isFolded = folded
        save()
        // Notify like every other mutation (v0.7.8): fold used to be
        // the one silent change, so the card's lastConfiguredNote went
        // stale against the store and a later configure could resurrect
        // the pre-fold visuals — the Part 5 re-test (Nov 30) recorded
        // an unfolded card that stayed blank. The controller's diffed
        // reload now reconfigures the card from the store, in step
        // with pin / colour / mode changes.
        onStructuralChange?()
    }

    /// Fold/unfold a whole list at once (the bottom bar's fold-all
    /// button, audit 4.37).
    func setFolded(ids: [UUID], folded: Bool) {
        let targets = Set(ids)
        var changed = false
        for i in data.notes.indices where targets.contains(data.notes[i].id) {
            if data.notes[i].isFolded != folded {
                data.notes[i].isFolded = folded
                changed = true
            }
        }
        if changed { save(); onStructuralChange?() }
    }

    /// Manual reorder (audit 6.14): the notes named in `ids` adopt the
    /// given order by permuting their EXISTING sortIndex values among
    /// themselves — the values' relationship to every other note (and
    /// the pinned grouping the caller preserves) is untouched. The
    /// schema needed no new field: sortIndex has been the manual-order
    /// field since v0.1.0, and existing stores already carry a value
    /// for every note from its current sort.
    func assignOrder(ids: [UUID]) {
        let indices = ids.compactMap { id in data.notes.firstIndex(where: { $0.id == id }) }
        guard indices.count == ids.count, indices.count > 1 else { return }
        let values = indices.map { data.notes[$0].sortIndex }.sorted()
        for (position, index) in indices.enumerated() {
            data.notes[index].sortIndex = values[position]
        }
        save(); onStructuralChange?()
    }

    // MARK: Trash (Decision 1: 30-day retention)

    func moveToTrash(id: UUID) {
        guard let i = data.notes.firstIndex(where: { $0.id == id }) else { return }
        data.notes[i].deletedAt = Date()
        save(); onStructuralChange?()
    }

    func restoreFromTrash(id: UUID) {
        guard let i = data.notes.firstIndex(where: { $0.id == id }) else { return }
        data.notes[i].deletedAt = nil
        // If the note's folder was deleted while it sat in Trash, give it a home.
        if folder(id: data.notes[i].folderID) == nil {
            if let inbox = data.folders.first {
                data.notes[i].folderID = inbox.id
            } else {
                let recreated = createFolder(name: "Notes")
                data.notes[i].folderID = recreated.id
            }
        }
        save(); onStructuralChange?()
    }

    func deletePermanently(id: UUID) {
        guard let note = note(id: id) else { return }
        for attachment in note.attachments { removeAttachmentFile(attachment) }
        data.notes.removeAll { $0.id == id }
        save(); onStructuralChange?()
    }

    func emptyTrash() {
        for note in trashedNotes {
            for attachment in note.attachments { removeAttachmentFile(attachment) }
        }
        data.notes.removeAll { $0.deletedAt != nil }
        save(); onStructuralChange?()
    }

    /// Auto-purge anything that has been in Trash for 30+ days.
    func purgeExpiredTrash() {
        let cutoff = Date().addingTimeInterval(-30 * 24 * 3600)
        let expired = data.notes.filter { ($0.deletedAt ?? .distantFuture) < cutoff }
        guard !expired.isEmpty else { return }
        for note in expired {
            for attachment in note.attachments { removeAttachmentFile(attachment) }
        }
        let expiredIDs = Set(expired.map(\.id))
        data.notes.removeAll { expiredIDs.contains($0.id) }
    }

    // MARK: Backups (surfaced read-only in Settings → Backups, audit 4.52)

    /// (snapshot count, most recent snapshot date) for the Backups pane.
    func backupInfo() -> (count: Int, mostRecent: Date?) {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: backupsDirectory, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        var mostRecent: Date?
        for file in files {
            if let date = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate {
                if mostRecent == nil || date > mostRecent! { mostRecent = date }
            }
        }
        return (files.count, mostRecent)
    }

    // MARK: Attachments (images embedded; other files linked — audit 6.11)

    private static let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "gif", "heic", "tiff", "bmp", "webp"]

    /// Records the file at `url` on a note. Images are still COPIED into
    /// Attachments/<noteID>/ (embedded, with a thumbnail); every other
    /// file is LINKED — the attachment records the original's path and
    /// no copy is made (audit 6.11). `origin` is the provenance label
    /// for the meta line (audit 4.25), recorded at capture time.
    @discardableResult
    func addAttachment(noteID: UUID, from url: URL, origin: String? = nil) -> SNAttachment? {
        guard let i = data.notes.firstIndex(where: { $0.id == noteID }) else { return nil }
        let isImage = NoteStore.imageExtensions.contains(url.pathExtension.lowercased())

        if !isImage {
            let attachment = SNAttachment(
                fileName: url.lastPathComponent,
                relativePath: "",
                isImage: false,
                origin: origin,
                linkedPath: url.path
            )
            data.notes[i].attachments.append(attachment)
            data.notes[i].updatedAt = Date()
            save(); onStructuralChange?()
            return attachment
        }

        let noteDir = attachmentsDirectory.appendingPathComponent(noteID.uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: noteDir, withIntermediateDirectories: true)

        var destination = noteDir.appendingPathComponent(url.lastPathComponent)
        // Avoid clobbering a same-named file.
        if FileManager.default.fileExists(atPath: destination.path) {
            let base = url.deletingPathExtension().lastPathComponent
            let ext = url.pathExtension
            destination = noteDir.appendingPathComponent("\(base)-\(Int(Date().timeIntervalSince1970)).\(ext)")
        }
        do {
            try FileManager.default.copyItem(at: url, to: destination)
        } catch {
            return nil
        }
        let attachment = SNAttachment(
            fileName: url.lastPathComponent,
            relativePath: "\(noteID.uuidString)/\(destination.lastPathComponent)",
            isImage: true,
            origin: origin
        )
        makeThumbnail(for: attachment)
        data.notes[i].attachments.append(attachment)
        data.notes[i].updatedAt = Date()
        save(); onStructuralChange?()
        return attachment
    }

    func removeAttachment(noteID: UUID, attachmentID: UUID) {
        guard let i = data.notes.firstIndex(where: { $0.id == noteID }),
              let j = data.notes[i].attachments.firstIndex(where: { $0.id == attachmentID }) else { return }
        let attachment = data.notes[i].attachments[j]
        removeAttachmentFile(attachment)
        data.notes[i].attachments.remove(at: j)
        save(); onStructuralChange?()
    }

    func attachmentURL(_ attachment: SNAttachment) -> URL {
        if let linked = attachment.linkedPath {
            return URL(fileURLWithPath: linked)
        }
        return attachmentsDirectory.appendingPathComponent(attachment.relativePath)
    }

    /// Whether the attachment's file is actually there. A linked file
    /// can be moved or deleted after the drop; its card renders a
    /// missing-file state instead of a dead link (audit 6.11).
    func attachmentFileExists(_ attachment: SNAttachment) -> Bool {
        FileManager.default.fileExists(atPath: attachmentURL(attachment).path)
    }

    /// Downscaled preview written beside an image attachment when it is
    /// added, so cards display (and decode) the small file instead of the
    /// full-resolution original. Attachments added before v0.1.1 have no
    /// thumbnail; callers fall back to the original for those.
    func thumbnailURL(for attachment: SNAttachment) -> URL {
        attachmentsDirectory.appendingPathComponent(attachment.relativePath + ".thumb.png")
    }

    private func makeThumbnail(for attachment: SNAttachment) {
        let source = attachmentURL(attachment)
        guard let image = NSImage(contentsOf: source),
              image.size.width > 0, image.size.height > 0 else { return }
        // Cards render images ~110 pt tall in a ~256 pt-wide slot; 220 px
        // of height (and a 440 px width cap) covers Retina at that size.
        let scale = min(1, min(440 / image.size.width, 220 / image.size.height))
        let target = NSSize(width: max(1, (image.size.width * scale).rounded()),
                            height: max(1, (image.size.height * scale).rounded()))
        let thumb = NSImage(size: target)
        thumb.lockFocus()
        NSGraphicsContext.current?.imageInterpolation = .high
        image.draw(in: NSRect(origin: .zero, size: target),
                   from: NSRect(origin: .zero, size: image.size),
                   operation: .copy, fraction: 1)
        thumb.unlockFocus()
        guard let tiff = thumb.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else { return }
        try? png.write(to: thumbnailURL(for: attachment), options: [.atomic])
    }

    private func removeAttachmentFile(_ attachment: SNAttachment) {
        // A linked attachment's file belongs to the user, not the store:
        // removing the attachment never touches the original.
        guard !attachment.isLinked else { return }
        try? FileManager.default.removeItem(at: attachmentURL(attachment))
        try? FileManager.default.removeItem(at: thumbnailURL(for: attachment))
    }

    // MARK: Seed content (all original, written for SilverNotes)

    private func seedIfNeeded() {
        guard data.folders.isEmpty && data.notes.isEmpty else { return }
        let notes = createFolder(name: "Notes")
        let projects = createFolder(name: "Projects")
        let personal = createFolder(name: "Personal")
        data.folders[0].isPinned = false
        _ = personal

        let welcome = """
        # Welcome to SilverNotes

        This panel lives at the edge of your screen. Push your pointer to the edge and hold a beat, press the global shortcut, or click the sliver — your notes slide in over whatever you are doing, and slide away when you click elsewhere.

        A few things worth trying:
        - Type ::around a phrase:: to highlight it
        - Make a word **bold** or *italic* just by typing the marks
        - Start a line with - [ ] to make a checklist item you can tick
        - Drag any file onto a note to keep a copy inside it
        - Double-click a note's bottom strip to fold it down to one line

        Everything is stored on this Mac, in your Application Support folder. No account, no server — the only time SilverNotes goes online is to check GitHub for app updates.
        """
        let welcomeNote = createNote(in: notes.id, body: welcome)
        _ = welcomeNote

        let checklist = """
        SilverNotes build checklist
        - [x] Panel slides in from the right edge
        - [x] Notes save themselves as you type
        - [ ] Test the panel over a full-screen app
        - [ ] Tune the edge trigger until it stops surprising me
        - [ ] Show it to someone and watch where they get stuck
        """
        _ = createNote(in: projects.id, body: checklist)

        let coffee = """
        Coffee, my way

        Small double-double, grabbed on the way home. Two sugars, two creams — sweet enough to think with, strong enough to start.

        Rule for late work: one cup to begin, water after that.
        """
        _ = createNote(in: notes.id, body: coffee)

        let ideas = """
        Back burner

        - A reading queue that lives at the screen edge, one card per article
        - Recipe cards, folded until the step I am on
        - A tiny "parking lot" folder for thoughts that interrupt deep work
        """
        _ = createNote(in: projects.id, body: ideas)
        // The four notes above are seed content: creating them flipped
        // the first-run flag via createNote, so put it back — the user
        // has still created nothing of their own.
        data.userCreatedNote = false
        save()
    }
}

// MARK: - Coders

extension JSONEncoder {
    static var storeEncoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        // Compact output: the store file is machine-read only, and
        // pretty-printing + key sorting are the encoder's most expensive
        // formatting options. (Files written by v0.1.0 still decode —
        // formatting is not part of the format.)
        return encoder
    }
}

extension JSONDecoder {
    static var storeDecoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
