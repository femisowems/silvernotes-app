// Uninstall SilverNotes — small helper app (Silver Minimal, v0.9.2).
//
// Flow: confirm + choose (keep my notes / remove everything / cancel),
// quit SilverNotes if running, move /Applications/SilverNotes.app to the
// Trash, and — only when "Remove everything" was chosen — also move the
// notes store, preferences, caches and saved state to the Trash. Nothing
// is permanently deleted; everything lands in the Trash and can be put
// back. Notes are kept by default.
import AppKit

let bundleID = "io.starterdev.silvernotes"
let fm = FileManager.default
let home = fm.homeDirectoryForCurrentUser

func alert(_ title: String, _ text: String, buttons: [String]) -> Int {
    let a = NSAlert()
    a.messageText = title
    a.informativeText = text
    a.alertStyle = .informational
    for b in buttons { a.addButton(withTitle: b) }
    NSApp.activate(ignoringOtherApps: true)
    return a.runModal().rawValue - NSApplication.ModalResponse.alertFirstButtonReturn.rawValue
}

@discardableResult
func trash(_ url: URL) -> Bool {
    guard fm.fileExists(atPath: url.path) else { return false }
    do { try fm.trashItem(at: url, resultingItemURL: nil); return true }
    catch { return false }
}

let app = NSApplication.shared
app.setActivationPolicy(.regular)

let appURL = URL(fileURLWithPath: "/Applications/SilverNotes.app")
let notesURL = home.appendingPathComponent("Library/Application Support/SilverNotes")
let dataURLs: [(String, URL)] = [
    ("Notes (Application Support/SilverNotes)", notesURL),
    ("Preferences", home.appendingPathComponent("Library/Preferences/\(bundleID).plist")),
    ("Caches", home.appendingPathComponent("Library/Caches/\(bundleID)")),
    ("Saved state", home.appendingPathComponent(
        "Library/Saved Application State/\(bundleID).savedState")),
]

if !fm.fileExists(atPath: appURL.path) && !fm.fileExists(atPath: notesURL.path) {
    _ = alert("SilverNotes isn't installed",
              "No SilverNotes.app was found in /Applications and no notes "
              + "folder was found, so there is nothing to uninstall.",
              buttons: ["OK"])
    exit(0)
}

let choice = alert(
    "Uninstall SilverNotes?",
    "SilverNotes.app will be moved to the Trash.\n\n"
    + "Keep my notes leaves your notes and settings on this Mac, so a "
    + "future install picks up where you left off.\n\n"
    + "Remove everything also moves your notes, preferences and caches "
    + "to the Trash. Nothing is permanently deleted — you can put "
    + "anything back from the Trash.",
    buttons: ["Keep my notes", "Remove everything", "Cancel"])
if choice == 2 { exit(0) }
let removeEverything = (choice == 1)

// Quit SilverNotes first so its files are not in use.
for running in NSRunningApplication.runningApplications(withBundleIdentifier: bundleID) {
    running.terminate()
}
Thread.sleep(forTimeInterval: 1.0)

var moved: [String] = []
var failed: [String] = []
if trash(appURL) { moved.append("SilverNotes.app") }
else if fm.fileExists(atPath: appURL.path) { failed.append("SilverNotes.app") }

if removeEverything {
    for (label, url) in dataURLs {
        if trash(url) { moved.append(label) }
        else if fm.fileExists(atPath: url.path) { failed.append(label) }
    }
    UserDefaults.standard.removePersistentDomain(forName: bundleID)
}

var done = moved.isEmpty
    ? "Nothing was moved to the Trash."
    : "Moved to the Trash:\n• " + moved.joined(separator: "\n• ")
if !removeEverything {
    done += "\n\nYour notes are still in ~/Library/Application Support/SilverNotes."
}
if !failed.isEmpty {
    done += "\n\nCould not move: " + failed.joined(separator: ", ")
        + ". Drag those to the Trash yourself, or quit SilverNotes and run this again."
}
_ = alert(failed.isEmpty ? "SilverNotes uninstalled" : "Partly uninstalled",
          done, buttons: ["Done"])
