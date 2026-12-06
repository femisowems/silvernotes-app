import AppKit
import UniformTypeIdentifiers
import Quartz

extension NSPasteboard.PasteboardType {
    /// Drag-reorder payload: a note's UUID string (audit 6.14).
    static let snNote = NSPasteboard.PasteboardType("com.starterdev.silvernotes.note")
}

/// Read-more cap policy (v0.7.3, Femi's suggestion of Nov 28): a note
/// whose text is taller than the cap renders at the cap in the list,
/// with a "Read more" row to expand it fully — so one long note can
/// never dominate the panel or trap the scroll. Editing always
/// uncaps (you can't edit what you can't see), and a manual expand
/// holds until "Show less". Pure value math, unit-tested.
enum NoteTextCap {
    static let maxVisibleHeight: CGFloat = 300

    static func isCapped(fullHeight: CGFloat, expanded: Bool, isEditing: Bool) -> Bool {
        fullHeight > maxVisibleHeight && !expanded && !isEditing
    }

    static func visibleHeight(fullHeight: CGFloat, expanded: Bool, isEditing: Bool) -> CGFloat {
        isCapped(fullHeight: fullHeight, expanded: expanded, isEditing: isEditing)
            ? maxVisibleHeight : fullHeight
    }
}

/// (The v0.7.4 Aa-popover placement helper lived here until v0.7.8:
/// the popover it placed is gone — Variation 2's inline formatting
/// strip, which lives inside the card and has no placement to get
/// wrong, replaced it. See buildSubviews.)

/// One note card in the stack. The card is the editor: it hosts a
/// NoteTextView, an attachments area, and the per-note footer
/// (Aa · pin · gear · timestamp · share · trash).
///
/// Decision 6 lives here: double-clicking the FOOTER STRIP folds/unfolds the
/// card; double-clicking the body is standard macOS word selection (handled
/// by NSTextView, untouched).
final class NoteCardView: NSView, NSTextViewDelegate, NSDraggingSource {

    private(set) var noteID: UUID
    private var folderID: UUID
    private let store = NoteStore.shared

    /// In Trash mode cards are read-only with Restore / Delete Forever actions.
    var isTrashMode: Bool = false {
        didSet { applyTrashMode() }
    }

    /// The content controller tracks the most recently edited card so panel
    /// keyboard shortcuts (⌥⌘P, ⌥⌘⏎, ⌥⌘1/2/3) act on it.
    var onBecomeActive: ((NoteCardView) -> Void)?

    /// Press-hold-drag on the footer strip starts a reorder drag
    /// (audit 6.14); the content controller runs the session's drop side.
    var onReorderDragBegan: ((NoteCardView, NSEvent) -> Void)?

    /// Compact density renders the footer icon-only (audit 7.1): the
    /// timestamp is hidden.
    var isCompactFooter: Bool = false {
        didSet { timestampLabel.isHidden = isCompactFooter }
    }

    private let textView = NoteTextView()
    private let textScroll = PassthroughScrollView()
    // Internal (not private) so the behaviour tests can assert the
    // folded layout directly — the v0.7.9 folded overlap (#42) is a
    // frame-geometry bug that only a frame assertion can pin.
    let foldedLabel = NSTextField(labelWithString: "")
    private let attachmentsStack = NSStackView()
    private let footerView = FooterStripView()
    private let timestampLabel = NSTextField(labelWithString: "")
    let progressLabel = NSTextField(labelWithString: "")
    let progressBar = ProgressBarView()
    /// Left-bar colour strip (Appearance → colour as a left bar, 2.19).
    private let colorStrip = NSView()
    /// Second shadow layer: CALayer supports one shadow, the package
    /// specifies two (audit 2.29), so the soft outer shadow lives on
    /// this backing layer filled with the card's surface colour.
    private let softShadowLayer = CALayer()
    private var surfaceColor: NSColor = SNTheme.cardBackground
    private var pinButton: NSButton!
    /// Footer elements whose visibility depends on the fold state
    /// (rubric §2 A5): the rule and share/trash hide on a folded card,
    /// the unfold chevron shows only there.
    private var shareButton: NSButton!
    private var trashButton: NSButton!
    private var unfoldButton: NSButton!
    /// Kept so the panel's ⇧⌘M can open this card's gear menu
    /// without a click (v0.8.0).
    private var gearButton: NSButton!
    private let footerRule = NSView()
    private var textHeightConstraint: NSLayoutConstraint!
    private var progressHeightConstraint: NSLayoutConstraint!
    private var progressBarHeightConstraint: NSLayoutConstraint!
    /// The progress row hangs under the body text view when the
    /// note is expanded — and under the folded title label when it
    /// is folded (Stacked Summary, #42). Exactly one is active.
    private var progressTopToTextConstraint: NSLayoutConstraint!
    private var progressTopToFoldedConstraint: NSLayoutConstraint!
    private var textTopConstraint: NSLayoutConstraint!
    /// "+ Add item" row (v0.7.2): sits between the progress label and
    /// the footer on notes that contain tasks; its height constraint
    /// collapses it away otherwise, and the footer's top constraint
    /// compensates so a hidden row costs no extra space.
    private let addItemButton = NSButton(title: "+ Add item", target: nil, action: nil)
    private var addItemHeightConstraint: NSLayoutConstraint!
    private var footerTopConstraint: NSLayoutConstraint!
    /// "Read more / Show less" row (v0.7.3): sits between the Add-item
    /// row and the footer on notes taller than the cap; same collapse
    /// mechanics as the Add-item row. Internal (not private) so the
    /// behaviour tests can assert the counted title (v0.7.14).
    let readMoreButton = NSButton(title: "Read more", target: nil, action: nil)
    private var readMoreHeightConstraint: NSLayoutConstraint!
    /// Cap fade (v0.7.14): a gradient at the bottom of the text area,
    /// transparent at the top and the card's surface colour at the
    /// bottom, shown only while the note is capped — the text melts
    /// into the card instead of ending mid-line. Click-through.
    /// Internal so the behaviour tests can assert its visibility.
    let capFadeView = CapFadeView()
    /// Inline formatting strip (v0.7.8, Variation 2): Aa expands it
    /// inside the card, between the Read-more row and the footer;
    /// its height constraint collapses it to zero when closed.
    private let formattingStrip = NSView()
    private let stripRule = NSView()
    private var formattingStripHeightConstraint: NSLayoutConstraint!
    /// Internal setter scope so the behaviour tests can read it.
    private(set) var isFormattingStripOpen = false
    /// The one card whose strip is open, if any — opening a second
    /// card's strip closes the first (the mockup's rule). Weak:
    /// cards come and go with the list's diffed reloads.
    private static weak var formattingStripOwner: NoteCardView?
    /// Session-only (never persisted, like folding): the user has
    /// expanded this oversize note past the cap.
    private var isOversizeExpanded = false
    /// Rendered lines hidden below the line-bounded cap (v0.7.14);
    /// counted in updateTextHeight, named in the Read-more title.
    private var hiddenLineCount = 0
    /// Set by toggleReadMore so the height change it triggers runs
    /// through the constraint's animator (v0.7.14); consumed by
    /// updateTextHeight, and cleared by the toggle either way so it
    /// can never leak into an unrelated height change.
    private var animateNextHeightChange = false
    /// The text's full laid-out height at the current width, before
    /// the Read-more cap is applied.
    private var fullTextHeight: CGFloat = 28
    /// Container width at the last updateTextHeight() measurement;
    /// layout() re-measures when the card settles at a different
    /// width (v0.7.13 — see layout()).
    private var lastMeasuredTextWidth: CGFloat = -1
    /// True while this card's gear menu is open: the card keeps an
    /// accent ring so the menu's owner is never ambiguous (Nov 28 —
    /// the menu opens over neighbouring notes).
    private var isMenuHighlighted = false
    /// Hover delete for task lines (v0.7.2): a small × floated at the
    /// card's right edge, vertically aligned with the hovered task.
    private let taskDeleteButton = NSButton(title: "×", target: nil, action: nil)
    private var hoveredTaskLineRange: NSRange?
    private var taskTrackingArea: NSTrackingArea?
    private var lastColorStyle: NoteColorStyle?
    private var isEditing = false
    private var renderWorkItem: DispatchWorkItem?
    /// The note this card was last configured with. `configure(with:)`
    /// is a no-op when handed the same note again — most reloads follow
    /// a change to some OTHER note in the folder.
    private var lastConfiguredNote: SNNote?

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "h:mm a"
        return f
    }()

    private static let weekdayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "EEE"
        return f
    }()

    /// Footer timestamp in the design package's shape: "Today · 9:12 AM",
    /// "Yesterday · 6:47 PM", and the weekday form "Mon · 2:15 PM" for
    /// anything older (audit 4.10).
    private static func timestampText(for date: Date) -> String {
        let calendar = Calendar.current
        let time = timeFormatter.string(from: date)
        if calendar.isDateInToday(date) { return "Today · \(time)" }
        if calendar.isDateInYesterday(date) { return "Yesterday · \(time)" }
        return "\(weekdayFormatter.string(from: date)) · \(time)"
    }

    init(note: SNNote) {
        self.noteID = note.id
        self.folderID = note.folderID
        super.init(frame: .zero)
        buildSubviews()
        configure(with: note)
    }

    required init?(coder: NSCoder) {
        // Cards are only ever built in code; this exists to satisfy NSCoding.
        self.noteID = UUID()
        self.folderID = UUID()
        super.init(coder: coder)
    }

    // MARK: Build

    private func buildSubviews() {
        wantsLayer = true
        layer?.cornerRadius = 12
        // No card border (audit 2.28): shadow only. The border returns
        // at 2 pt in the accent ring colour while the card is edited.
        layer?.borderWidth = 0
        softShadowLayer.cornerRadius = 12
        layer?.insertSublayer(softShadowLayer, at: 0)
        applyCardSurface()

        // Left-bar colour strip (hidden unless the Appearance colour
        // style is Left bar and the note has a colour).
        colorStrip.wantsLayer = true
        colorStrip.layer?.cornerRadius = 12
        colorStrip.layer?.maskedCorners = [.layerMinXMinYCorner, .layerMinXMaxYCorner]
        colorStrip.translatesAutoresizingMaskIntoConstraints = false
        colorStrip.isHidden = true
        addSubview(colorStrip)

        // Text view inside a non-scrolling scroll view (the card grows with
        // its content; the panel's outer scroll view does the scrolling).
        textScroll.drawsBackground = false
        textScroll.hasVerticalScroller = false
        textScroll.translatesAutoresizingMaskIntoConstraints = false
        textView.delegate = self
        textView.onCommandReturn = { [weak self] in self?.toggleTaskAtCursor() ?? false }
        textView.translatesAutoresizingMaskIntoConstraints = false
        textScroll.documentView = textView
        addSubview(textScroll)

        // Cap fade (v0.7.14): gradient layer over the bottom of the
        // text area; its colours are baked in applyCardSurface from
        // the card's current surface colour. Geometry (Quartz):
        // startPoint is the TOP of the layer, endPoint the bottom —
        // transparent into the surface colour.
        capFadeView.wantsLayer = true
        capFadeView.layer = CAGradientLayer()
        if let gradient = capFadeView.layer as? CAGradientLayer {
            gradient.startPoint = CGPoint(x: 0.5, y: 1)
            gradient.endPoint = CGPoint(x: 0.5, y: 0)
        }
        capFadeView.translatesAutoresizingMaskIntoConstraints = false
        capFadeView.isHidden = true
        addSubview(capFadeView)

        foldedLabel.font = SNTheme.titleFont
        foldedLabel.textColor = SNTheme.primaryText
        foldedLabel.lineBreakMode = .byTruncatingTail
        foldedLabel.maximumNumberOfLines = 1
        foldedLabel.translatesAutoresizingMaskIntoConstraints = false
        foldedLabel.isHidden = true
        addSubview(foldedLabel)

        // Attachments sit ABOVE the body text (audit 4.27).
        attachmentsStack.orientation = .vertical
        attachmentsStack.spacing = 6
        attachmentsStack.alignment = .leading
        attachmentsStack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(attachmentsStack)

        // Task progress: the 5 pt bar (audit 4.22) over the "n of m
        // done" label, in the body area above the footer rule. Both
        // collapse to zero height on notes without tasks.
        progressBar.translatesAutoresizingMaskIntoConstraints = false
        addSubview(progressBar)
        progressBarHeightConstraint = progressBar.heightAnchor.constraint(equalToConstant: 0)
        progressLabel.font = NSFont.systemFont(ofSize: 10.5)
        progressLabel.textColor = SNTheme.tertiaryText
        progressLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(progressLabel)
        progressHeightConstraint = progressLabel.heightAnchor.constraint(equalToConstant: 0)

        // "+ Add item" (v0.7.2): one click appends a fresh task and
        // focuses it — no hunting for the end of the last task line.
        // Tertiary, borderless, left-aligned with the body text.
        addItemButton.target = self
        addItemButton.action = #selector(addTaskItem)
        addItemButton.bezelStyle = .inline
        addItemButton.isBordered = false
        addItemButton.font = NSFont.systemFont(ofSize: 11)
        addItemButton.contentTintColor = SNTheme.tertiaryText
        addItemButton.alignment = .left
        addItemButton.translatesAutoresizingMaskIntoConstraints = false
        addItemButton.isHidden = true
        addSubview(addItemButton)
        addItemHeightConstraint = addItemButton.heightAnchor.constraint(equalToConstant: 0)

        // "Read more / Show less" (v0.7.3): same row treatment as
        // Add item; shown only on notes taller than the cap. v0.7.4:
        // accent colour + semibold so the row reads as an action, not
        // a caption — in the capture round it worked but Femi had to
        // hunt for it ("make it more prominent", Nov 28).
        readMoreButton.target = self
        readMoreButton.action = #selector(toggleReadMore)
        readMoreButton.bezelStyle = .inline
        readMoreButton.isBordered = false
        readMoreButton.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        readMoreButton.contentTintColor = SNTheme.accent
        readMoreButton.alignment = .left
        // Prominence, strengthened (v0.7.8, issue #20, Femi's call):
        // the accent-semibold text (v0.7.4) becomes an accent-tinted
        // chip with a chevron in the title (set in
        // updateReadMoreVisibility). The layer colour is re-baked in
        // refreshAppearanceSurfaces like the card's other surfaces.
        readMoreButton.wantsLayer = true
        // Pill-shaped since the v0.9.0 styling pass (radius = half the
        // chip's 22 pt height).
        readMoreButton.layer?.cornerRadius = 11
        readMoreButton.layer?.backgroundColor = SNTheme.accentTint.cgColor
        readMoreButton.translatesAutoresizingMaskIntoConstraints = false
        readMoreButton.isHidden = true
        addSubview(readMoreButton)
        readMoreHeightConstraint = readMoreButton.heightAnchor.constraint(equalToConstant: 0)

        // Inline formatting strip (v0.7.8, Variation 2 — Femi's pick
        // from the formatting mockups, Nov 30): tapping Aa expands
        // this row INSIDE the card instead of opening a popover. A
        // strip that lives in the card can never be misplaced — the
        // popover it replaces opened below bottom cards, flush with
        // the panel's edge, covering the note count (issue #19).
        // Compact letter buttons mirror the floating selection
        // toolbar's specs, with tooltips naming each action.
        formattingStrip.translatesAutoresizingMaskIntoConstraints = false
        formattingStrip.isHidden = true
        addSubview(formattingStrip)
        stripRule.wantsLayer = true
        stripRule.layer?.backgroundColor = SNTheme.hairline.cgColor
        stripRule.translatesAutoresizingMaskIntoConstraints = false
        formattingStrip.addSubview(stripRule)
        let stripStack = NSStackView()
        stripStack.orientation = .horizontal
        stripStack.spacing = 2
        stripStack.translatesAutoresizingMaskIntoConstraints = false
        formattingStrip.addSubview(stripStack)
        let stripSpecs: [(String, String, Selector)] = [
            ("B", "Bold", #selector(fmtBold)),
            ("I", "Italic", #selector(fmtItalic)),
            ("U", "Underline", #selector(fmtUnderline)),
            ("S", "Strikethrough", #selector(fmtStrike)),
            ("H", "Highlight", #selector(fmtHighlight)),
            ("<>", "Inline code", #selector(fmtCode)),
            ("Link", "Insert link", #selector(fmtLink)),
            ("☑", "Make checklist item", #selector(fmtTask)),
        ]
        for (title, tip, action) in stripSpecs {
            let button = NSButton(title: title, target: self, action: action)
            button.bezelStyle = .inline
            button.isBordered = false
            button.toolTip = tip
            button.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
            button.contentTintColor = SNTheme.primaryText
            button.translatesAutoresizingMaskIntoConstraints = false
            button.widthAnchor.constraint(greaterThanOrEqualToConstant: 25).isActive = true
            button.heightAnchor.constraint(equalToConstant: 25).isActive = true
            if tip == "Highlight" {
                // The package's yellow chip, as on the floating
                // selection toolbar (rubric §1.15).
                button.wantsLayer = true
                button.layer?.cornerRadius = 3
                button.layer?.backgroundColor = NSColor(srgbRed: 0xFF/255, green: 0xD6/255, blue: 0x0A/255, alpha: 1).cgColor
                button.contentTintColor = NSColor(srgbRed: 0x26/255, green: 0x26/255, blue: 0x2B/255, alpha: 1)
            }
            stripStack.addArrangedSubview(button)
        }
        NSLayoutConstraint.activate([
            stripRule.topAnchor.constraint(equalTo: formattingStrip.topAnchor),
            stripRule.leadingAnchor.constraint(equalTo: formattingStrip.leadingAnchor, constant: 13),
            stripRule.trailingAnchor.constraint(equalTo: formattingStrip.trailingAnchor, constant: -13),
            stripRule.heightAnchor.constraint(equalToConstant: 1),
            stripStack.leadingAnchor.constraint(equalTo: formattingStrip.leadingAnchor, constant: 13),
            stripStack.trailingAnchor.constraint(lessThanOrEqualTo: formattingStrip.trailingAnchor, constant: -13),
            stripStack.centerYAnchor.constraint(equalTo: formattingStrip.centerYAnchor, constant: 1),
        ])
        formattingStripHeightConstraint = formattingStrip.heightAnchor.constraint(equalToConstant: 0)

        // Hover × for task lines (v0.7.2): frame-positioned over the
        // text area's right edge; updateTaskDeleteButton() places it.
        taskDeleteButton.target = self
        taskDeleteButton.action = #selector(deleteHoveredTask)
        taskDeleteButton.bezelStyle = .inline
        taskDeleteButton.isBordered = false
        taskDeleteButton.font = NSFont.systemFont(ofSize: 13)
        taskDeleteButton.contentTintColor = SNTheme.tertiaryText
        taskDeleteButton.toolTip = "Delete item"
        taskDeleteButton.isHidden = true
        addSubview(taskDeleteButton)

        buildFooter()
        addSubview(footerView)

        // Hairline rule above the footer, per the design package.
        // Stored (not a local) since v0.6.0: a folded card drops the
        // rule (rubric §2 A5), so applyFold toggles it.
        footerRule.wantsLayer = true
        footerRule.layer?.backgroundColor = SNTheme.hairline.cgColor
        footerRule.translatesAutoresizingMaskIntoConstraints = false
        footerView.addSubview(footerRule)

        textHeightConstraint = textScroll.heightAnchor.constraint(equalToConstant: 60)
        // The footer hangs below the (collapsible) formatting strip;
        // updateFooterTopSpacing adjusts this constant so hidden
        // rows leave the footer's spacing exactly as it was before.
        footerTopConstraint = footerView.topAnchor.constraint(equalTo: formattingStrip.bottomAnchor, constant: 0)
        // Card padding per the rendered package (audit 1.6): 11 top /
        // 13 sides / 7 bottom. The text view's own 6 pt inset counts
        // toward the top and sides: 5 + 6 = 11, 7 + 6 = 13.
        textTopConstraint = textScroll.topAnchor.constraint(equalTo: attachmentsStack.bottomAnchor, constant: 0)
        progressTopToTextConstraint = progressBar.topAnchor.constraint(equalTo: textScroll.bottomAnchor, constant: 7)
        // Starts inactive; updateProgressPlacement activates it
        // when a checklist note is folded (Stacked Summary, #42).
        progressTopToFoldedConstraint = progressBar.topAnchor.constraint(equalTo: foldedLabel.bottomAnchor, constant: 6)
        NSLayoutConstraint.activate([
            attachmentsStack.topAnchor.constraint(equalTo: topAnchor, constant: 11),
            attachmentsStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 13),
            attachmentsStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -13),

            textTopConstraint,
            textScroll.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 7),
            textScroll.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -7),
            textHeightConstraint,

            capFadeView.leadingAnchor.constraint(equalTo: textScroll.leadingAnchor),
            capFadeView.trailingAnchor.constraint(equalTo: textScroll.trailingAnchor),
            capFadeView.bottomAnchor.constraint(equalTo: textScroll.bottomAnchor),
            capFadeView.heightAnchor.constraint(equalToConstant: 26),

            foldedLabel.topAnchor.constraint(equalTo: topAnchor, constant: 11),
            foldedLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 13),
            foldedLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -13),

            colorStrip.leadingAnchor.constraint(equalTo: leadingAnchor),
            colorStrip.topAnchor.constraint(equalTo: topAnchor),
            colorStrip.bottomAnchor.constraint(equalTo: bottomAnchor),
            colorStrip.widthAnchor.constraint(equalToConstant: 4),

            progressTopToTextConstraint,
            progressBar.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 13),
            progressBar.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -13),
            progressBarHeightConstraint,

            progressLabel.topAnchor.constraint(equalTo: progressBar.bottomAnchor, constant: 3),
            progressLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 13),
            progressHeightConstraint,

            addItemButton.topAnchor.constraint(equalTo: progressLabel.bottomAnchor, constant: 2),
            addItemButton.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 13),
            addItemHeightConstraint,

            readMoreButton.topAnchor.constraint(equalTo: addItemButton.bottomAnchor, constant: 2),
            readMoreButton.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 13),
            readMoreHeightConstraint,

            formattingStrip.topAnchor.constraint(equalTo: readMoreButton.bottomAnchor, constant: 2),
            formattingStrip.leadingAnchor.constraint(equalTo: leadingAnchor),
            formattingStrip.trailingAnchor.constraint(equalTo: trailingAnchor),
            formattingStripHeightConstraint,

            footerTopConstraint,
            footerView.leadingAnchor.constraint(equalTo: leadingAnchor),
            footerView.trailingAnchor.constraint(equalTo: trailingAnchor),
            footerView.bottomAnchor.constraint(equalTo: bottomAnchor),
            footerView.heightAnchor.constraint(equalToConstant: 36),

            footerRule.topAnchor.constraint(equalTo: footerView.topAnchor),
            footerRule.leadingAnchor.constraint(equalTo: footerView.leadingAnchor),
            footerRule.trailingAnchor.constraint(equalTo: footerView.trailingAnchor),
            footerRule.heightAnchor.constraint(equalToConstant: 1),
        ])

        footerView.onDoubleClick = { [weak self] in self?.toggleFold() }
        footerView.onFocusRequest = { [weak self] in
            // A plain click on the bottom strip puts the caret at the
            // end of the note (v0.7.3): the strip used to be a dead
            // zone for editing, and it is where clicks naturally land.
            guard let self = self, !self.isTrashMode,
                  self.lastConfiguredNote?.isFolded == false else { return }
            self.focusEditor()
        }
        footerView.onDragInitiated = { [weak self] event in
            guard let self = self else { return }
            self.onReorderDragBegan?(self, event)
        }

        registerForDraggedTypes([.fileURL])
    }

    override func layout() {
        super.layout()
        softShadowLayer.frame = bounds
        // The editor must OWN the area its text is drawn in
        // (v0.7.11, #34): the text view is created with a zero frame
        // and AppKit's document-view sizing never grows it in this
        // construction, so the text paints outside the view's frame
        // and clicks there hit-test to the scroll view's CLIP view —
        // NoteTextView.mouseDown (the checkbox test, drag-selection)
        // never runs for them, which is why checklist circles could
        // not be clicked on device while every helper test passed.
        // Keep the editor's frame exactly covering its clip view.
        let clipSize = textScroll.contentView.bounds.size
        if clipSize.width > 0, clipSize.height > 0, textView.frame.size != clipSize {
            textView.frame = NSRect(origin: .zero, size: clipSize)
        }
        // Height follows width (v0.7.13): configure() measures the
        // text before the editor has any width (container at 0, text
        // laid out unwrapped), so a line that wraps at the card's
        // real width was never counted and fell below the editor's
        // frame — the seeded build checklist clipped its last task
        // in every probe capture (frame 146 pt vs 161.8 pt needed).
        // When layout settles at a width the height was not measured
        // at, measure again — then pin the editor's height straight
        // from the fresh constraint, in this same pass: the clip
        // height the pin read above still carries the OLD
        // constraint, and without the re-pin the corrected height
        // only arrives on some later layout pass that may never be
        // scheduled (the diagnostic needed a forced pass to settle).
        // The guard keys on width only, so the height change cannot
        // loop this.
        if clipSize.width > 0 {
            let renderWidth = clipSize.width - textView.textContainerInset.width * 2
            if renderWidth > 0, abs(renderWidth - lastMeasuredTextWidth) > 0.5 {
                updateTextHeight()
                let settled = NSSize(width: clipSize.width,
                                     height: textHeightConstraint.constant)
                if textView.frame.size != settled {
                    textView.frame = NSRect(origin: .zero, size: settled)
                }
            }
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        refreshAppearanceSurfaces()
    }

    /// Re-bakes every layer surface this card owns, resolved inside
    /// the card's OWN effective appearance (see
    /// NSView.bakeWithOwnAppearance): the surface, the footer
    /// hairline, and the configured note's colour treatment (full-card
    /// tint / left-bar strip, via applyColour). Runs on an appearance
    /// flip and again whenever the panel is shown, so a card can
    /// never sit in the wrong appearance's colours.
    func refreshAppearanceSurfaces() {
        bakeWithOwnAppearance {
            applyCardSurface()
            footerRule.layer?.backgroundColor = SNTheme.hairline.cgColor
            stripRule.layer?.backgroundColor = SNTheme.hairline.cgColor
            readMoreButton.layer?.backgroundColor = SNTheme.accentTint.cgColor
            if let note = lastConfiguredNote {
                applyColour(note)
            }
        }
    }

    /// Card surface + the package's dual shadow (audit 2.29): light gets
    /// 0 1 3 rgba(20,22,30,.08) on the card layer plus 0 4 14
    /// rgba(20,22,30,.05) on the backing layer; dark gets the single
    /// 0 1 3 rgba(0,0,0,.4). (CSS blur radii are halved into
    /// shadowRadius, the usual Core Animation approximation.)
    private func applyCardSurface() {
        // Resolve the surface colour inside the card's own appearance:
        // callers include layout and configuration passes where the
        // ambient drawing appearance may not be this card's.
        bakeWithOwnAppearance {
            layer?.backgroundColor = surfaceColor.cgColor
            softShadowLayer.backgroundColor = surfaceColor.cgColor
            // Cap fade (v0.7.14) melts the capped text into whatever
            // surface the card currently wears — plain, focused, or
            // a note colour — so it re-bakes with the surface.
            if let gradient = capFadeView.layer as? CAGradientLayer {
                gradient.colors = [surfaceColor.withAlphaComponent(0).cgColor,
                                   surfaceColor.cgColor]
            }
        }
        let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        if dark {
            layer?.shadowColor = NSColor.black.cgColor
            layer?.shadowOpacity = 0.4
            layer?.shadowRadius = 1.5
            layer?.shadowOffset = NSSize(width: 0, height: -1)
            softShadowLayer.shadowOpacity = 0
        } else {
            let ink = NSColor(srgbRed: 20/255, green: 22/255, blue: 30/255, alpha: 1)
            layer?.shadowColor = ink.cgColor
            layer?.shadowOpacity = 0.08
            layer?.shadowRadius = 1.5
            layer?.shadowOffset = NSSize(width: 0, height: -1)
            softShadowLayer.shadowColor = ink.cgColor
            // Softer, larger ambient shadow (v0.9.0 styling pass —
            // the design's 0 2px 10px rgba(20,22,30,.07), halved blur).
            softShadowLayer.shadowOpacity = 0.07
            softShadowLayer.shadowRadius = 10
            softShadowLayer.shadowOffset = NSSize(width: 0, height: -5)
        }
    }

    private func buildFooter() {
        footerView.translatesAutoresizingMaskIntoConstraints = false

        // Footer buttons are 23×23 (audit 4.8) in the footer colour
        // (audit 2.10).
        func footerButton(symbol: String, tip: String, action: Selector) -> NSButton {
            let button = HoverFooterButton(image: NSImage(systemSymbolName: symbol, accessibilityDescription: tip) ?? NSImage(),
                                           target: self, action: action)
            button.bezelStyle = .inline
            button.isBordered = false
            button.toolTip = tip
            button.contentTintColor = SNTheme.footerText
            button.wantsLayer = true
            button.layer?.cornerRadius = 6
            button.translatesAutoresizingMaskIntoConstraints = false
            button.widthAnchor.constraint(equalToConstant: 23).isActive = true
            button.heightAnchor.constraint(equalToConstant: 23).isActive = true
            return button
        }

        // The "Aa" button is the package's serif letters (Georgia, 700,
        // 11 pt), not the SF Symbol (audit 4.9).
        let aaButton = HoverFooterButton(title: "Aa", target: self, action: #selector(toggleFormattingStrip))
        aaButton.bezelStyle = .inline
        aaButton.isBordered = false
        aaButton.toolTip = "Formatting"
        aaButton.font = NSFont(name: "Georgia-Bold", size: 11) ?? NSFont.systemFont(ofSize: 11, weight: .bold)
        aaButton.contentTintColor = SNTheme.footerText
        aaButton.wantsLayer = true
        aaButton.layer?.cornerRadius = 6
        aaButton.translatesAutoresizingMaskIntoConstraints = false
        aaButton.widthAnchor.constraint(equalToConstant: 23).isActive = true
        aaButton.heightAnchor.constraint(equalToConstant: 23).isActive = true

        pinButton = footerButton(symbol: "pin", tip: "Pin note (⌥⌘P)", action: #selector(togglePin))
        gearButton = footerButton(symbol: "gearshape", tip: "Note options", action: #selector(showGearMenu(_:)))
        shareButton = footerButton(symbol: "square.and.arrow.up", tip: "Share", action: #selector(shareNote(_:)))
        trashButton = footerButton(symbol: "trash", tip: "Move to Trash", action: #selector(trashNote))
        // Folded cards swap share/trash for an unfold chevron
        // (rubric §2 A5); applyFold drives its visibility.
        unfoldButton = footerButton(symbol: "chevron.down", tip: "Unfold", action: #selector(unfoldTapped))
        unfoldButton.isHidden = true

        timestampLabel.font = NSFont.systemFont(ofSize: 10.5)
        timestampLabel.textColor = SNTheme.footerText
        timestampLabel.alignment = .center
        timestampLabel.translatesAutoresizingMaskIntoConstraints = false

        // Footer order per the design package: Aa · pin · gear ·
        // timestamp · share · trash (the unfold chevron rides at the
        // end, visible only while folded, where share/trash hide).
        let stack = NSStackView(views: [aaButton, pinButton, gearButton, timestampLabel, shareButton, trashButton, unfoldButton])
        stack.orientation = .horizontal
        stack.spacing = 2
        stack.alignment = .centerY
        stack.translatesAutoresizingMaskIntoConstraints = false
        // Push share/trash to the right by letting the timestamp area expand.
        timestampLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)
        footerView.addSubview(stack)
        NSLayoutConstraint.activate([
            // Footer content aligns with the card's 13 pt text inset,
            // and sits 6 pt under the footer rule (1 pt rule + 5 pt
            // padding, rubric §1.7) inside the 36 pt footer block.
            stack.leadingAnchor.constraint(equalTo: footerView.leadingAnchor, constant: 13),
            stack.trailingAnchor.constraint(equalTo: footerView.trailingAnchor, constant: -13),
            stack.topAnchor.constraint(equalTo: footerView.topAnchor, constant: 6),
        ])
    }

    // MARK: Configure

    func configure(with note: SNNote) {
        let markup = UserDefaults.standard.bool(forKey: Preferences.showMarkupKey)
        let colorStyle = Preferences.colorStyle
        // Fast path: every render-relevant field matches the last
        // configuration, so skip the render, the attachment rebuild, and
        // the layout pass entirely. (updatedAt is deliberately excluded:
        // typing bumps it constantly, and a structural reload passing
        // over the card being edited must not re-render it — only the
        // timestamp label follows it.)
        if let last = lastConfiguredNote,
           last.id == note.id, last.body == note.body, last.mode == note.mode,
           last.color == note.color, last.isPinned == note.isPinned,
           last.isFolded == note.isFolded, last.folderID == note.folderID,
           last.attachments == note.attachments,
           lastColorStyle == colorStyle,
           textView.string == note.body, textView.showMarkup == markup {
            timestampLabel.stringValue = NoteCardView.timestampText(for: note.updatedAt)
            lastConfiguredNote = note
            return
        }
        lastColorStyle = colorStyle
        noteID = note.id
        folderID = note.folderID
        // Assigned BEFORE applyFold/updateTextHeight (v0.7.9 fix):
        // both read the note being configured — updateTextHeight's
        // folded-height zeroing read the PREVIOUS note's fold state
        // when the assignment sat at the end, so the height lagged
        // one configuration behind (the fold-height test caught it).
        lastConfiguredNote = note
        applyColour(note)
        if textView.string != note.body {
            textView.string = note.body
        }
        // Setting mode / showMarkup each fire a render from their didSet
        // observers; suppress those so this configuration renders exactly
        // once — the explicit refreshRendering() below.
        textView.suppressesRenderOnPropertyChange = true
        textView.mode = note.mode
        textView.showMarkup = markup
        textView.suppressesRenderOnPropertyChange = false
        textView.isEditable = !isTrashMode
        pinButton.image = NSImage(systemSymbolName: note.isPinned ? "pin.fill" : "pin", accessibilityDescription: "Pin")
        pinButton.contentTintColor = note.isPinned ? SNTheme.pinnedActive : SNTheme.footerText
        timestampLabel.stringValue = NoteCardView.timestampText(for: note.updatedAt)
        updateProgressLabel(note)
        rebuildAttachments(note)
        applyFold(note.isFolded, note: note)
        textView.refreshRendering()
        updateTextHeight()
        updateAddItemVisibility(for: note)
        updateReadMoreVisibility(for: note)
    }

    func reloadFromStore() {
        guard let note = store.note(id: noteID) else { return }
        configure(with: note)
    }

    private func updateProgressLabel(_ note: SNNote) {
        let progress = note.taskProgress
        progressLabel.stringValue = progress.total > 0 ? "\(progress.done) of \(progress.total) done" : ""
        progressHeightConstraint?.constant = progress.total > 0 ? 14 : 0
        progressBarHeightConstraint?.constant = progress.total > 0 ? 5 : 0
        progressBar.fraction = progress.total > 0 ? Double(progress.done) / Double(progress.total) : 0
        updateProgressPlacement(for: note)
    }

    /// Stacked Summary (Type 2, Femi's pick Dec 1, 2026; #42): a
    /// folded checklist's progress row sits in its own row UNDER
    /// the folded title. Before v0.7.10 the row stayed anchored
    /// under the (zero-height) body, so it slid up and struck
    /// through the title — plain notes have no progress row, which
    /// is why only checklists collided. Expanded notes, and folded
    /// notes without tasks, keep the body anchor.
    private func updateProgressPlacement(for note: SNNote) {
        let stacked = note.isFolded && note.taskProgress.total > 0
        progressTopToTextConstraint?.isActive = !stacked
        progressTopToFoldedConstraint?.isActive = stacked
    }

    private func applyFold(_ folded: Bool, note: SNNote) {
        if folded { closeFormattingStrip() }
        textScroll.isHidden = folded
        attachmentsStack.isHidden = folded
        foldedLabel.isHidden = !folded
        // Folded footer per the package's render (rubric §2 A5): no
        // top rule, and an unfold chevron where share/trash sat.
        footerRule.isHidden = folded
        shareButton.isHidden = folded
        trashButton.isHidden = folded
        unfoldButton.isHidden = !folded
        if folded {
            // Plain first line, no disclosure prefix (audit 4.12).
            foldedLabel.stringValue = note.title
        }
        hideTaskDeleteButton()
        updateAddItemVisibility(for: note)
        updateReadMoreVisibility(for: note)
        updateProgressPlacement(for: note)
    }

    /// Applies the note's colour in the Appearance pane's chosen style:
    /// a full card background (the package's default), or a left bar —
    /// a 4 pt strip in the colour on the card's left edge over the
    /// plain card surface (audit 2.19's Settings option).
    private func applyColour(_ note: SNNote) {
        if Preferences.colorStyle == .leftBar, note.color != .none {
            colorStrip.isHidden = false
            bakeWithOwnAppearance {
                colorStrip.layer?.backgroundColor = SNTheme.tint(for: note.color).cgColor
            }
            surfaceColor = isEditing ? SNTheme.cardFocusedBackground : SNTheme.cardBackground
        } else {
            colorStrip.isHidden = true
            surfaceColor = (isEditing && note.color == .none)
                ? SNTheme.cardFocusedBackground
                : SNTheme.tint(for: note.color)
        }
        applyCardSurface()
    }

    private func applyTrashMode() {
        textView.isEditable = !isTrashMode
        if isTrashMode { hideTaskDeleteButton() }
        if let note = lastConfiguredNote {
            updateAddItemVisibility(for: note)
            updateReadMoreVisibility(for: note)
        }
    }

    /// The "+ Add item" row shows only where appending a task makes
    /// sense: a Standard-mode note that already contains at least one
    /// task, unfolded, and not in the Trash. Its height collapses to
    /// zero otherwise, with the footer's top constant compensating so
    /// the card's spacing is unchanged.
    private func updateAddItemVisibility(for note: SNNote?) {
        let visible = !isTrashMode
            && note?.isFolded == false
            && note?.mode == .standard
            && (note?.taskProgress.total ?? 0) > 0
        addItemButton.isHidden = !visible
        addItemHeightConstraint?.constant = visible ? 16 : 0
        updateFooterTopSpacing()
    }

    /// Appends a fresh empty task at the end of the body and puts the
    /// caret in it, through the text view's own editing path so the
    /// change is undoable and persists like typed text.
    @objc private func addTaskItem() {
        guard !isTrashMode else { return }
        let ns = textView.string as NSString
        let insertion = ns.length == 0 ? "- [ ] " : (textView.string.hasSuffix("\n") ? "- [ ] " : "\n- [ ] ")
        let endRange = NSRange(location: ns.length, length: 0)
        if textView.shouldChangeText(in: endRange, replacementString: insertion) {
            textView.insertText(insertion, replacementRange: endRange)
            textView.didChangeText()
        }
        focusEditor(cursorAt: (textView.string as NSString).length)
    }

    // MARK: Focus appearance

    func textDidBeginEditing(_ notification: Notification) {
        isEditing = true
        applyFocusAppearance()
        // Editing uncaps an oversize note (NoteTextCap): the full
        // text must be reachable while typing.
        updateTextHeight()
    }

    func textDidEndEditing(_ notification: Notification) {
        isEditing = false
        applyFocusAppearance()
        // Clicking away collapses the formatting strip (the
        // mockup's rule for Variation 2).
        closeFormattingStrip()
        // Re-apply the Read-more cap now that editing has ended
        // (unless the user expanded the note manually).
        updateTextHeight()
    }

    /// The card being edited gets the design package's focus treatment:
    /// dark lifts the card a step (#3A3A41 on uncoloured notes); both
    /// appearances draw the 2 pt accent ring (audit 2.6). Unedited
    /// cards have no border at all (audit 2.28).
    private func applyFocusAppearance() {
        guard let note = lastConfiguredNote else { return }
        refreshCardBorder()
        applyColour(note)
    }

    /// The 2 pt accent ring shows while the card is being edited OR
    /// while its gear menu is open (so the menu's owner is obvious).
    private func refreshCardBorder() {
        if isEditing || isMenuHighlighted {
            layer?.borderWidth = 2
            layer?.borderColor = SNTheme.accentRing.cgColor
        } else {
            layer?.borderWidth = 0
        }
    }

    private func setMenuHighlight(_ on: Bool) {
        isMenuHighlighted = on
        refreshCardBorder()
    }

    // MARK: Text sizing

    /// The card's text area has no scroller of its own — the outer
    /// list scrolls whole cards — so the card's height must always
    /// equal the text's full laid-out height. That height depends on
    /// the width the text was laid out at: when the card's width
    /// changes (panel resize, density or width switch) the text
    /// re-wraps, and a height measured at the old width would clip
    /// lines with no way to scroll to them. Re-measure on every real
    /// width change. Folded cards skip it: their text is hidden and
    /// configure() re-measures when they unfold.
    override func setFrameSize(_ newSize: NSSize) {
        let oldWidth = frame.width
        super.setFrameSize(newSize)
        guard newSize.width > 0, newSize.width != oldWidth,
              lastConfiguredNote?.isFolded == false else { return }
        updateTextHeight()
    }

    private func updateTextHeight() {
        guard let layoutManager = textView.layoutManager, let container = textView.textContainer else { return }
        // Measure at the width the text actually renders at
        // (v0.7.13): during configure() the editor has no width yet
        // (its container sits at 0 and the layout manager lays out
        // unwrapped — the diagnostic printed used height 133.3 for
        // text that needs 155.8 at its real width), so whenever the
        // clip view has a real width, pin the container to it before
        // measuring. The width this measurement is taken at is also
        // recorded — layout() compares it against the width the card
        // settles at and re-measures when they differ.
        let clipWidth = textScroll.contentView.bounds.width
        if clipWidth > 0 {
            let renderWidth = clipWidth - textView.textContainerInset.width * 2
            if renderWidth > 0,
               abs(container.containerSize.width - renderWidth) > 0.5 {
                container.containerSize = NSSize(width: renderWidth,
                                                 height: CGFloat.greatestFiniteMagnitude)
            }
        }
        lastMeasuredTextWidth = container.containerSize.width
        layoutManager.ensureLayout(for: container)
        let used = layoutManager.usedRect(for: container)
        let height = ceil(used.height) + textView.textContainerInset.height * 2
        fullTextHeight = max(28, height)
        // Folded cards collapse the body to zero height (v0.7.9):
        // applyFold hides the text view, but this manual constraint
        // chain does not collapse a hidden view's height, so without
        // the explicit zero the card kept its full body height as a
        // tall empty shell (Femi's Dec 1 screenshot on v0.7.8).
        // fullTextHeight is still measured so Unfold restores it.
        //
        // Line-bounded cap (v0.7.14): the raw 300 pt cap sliced the
        // last visible line mid-glyph (visible in the v0.7.13 probe
        // capture — the Welcome note's "marks" at half height). A
        // capped card now stops at the last line fragment that fits
        // ENTIRELY under the cap, and counts the lines below it for
        // the Read-more title.
        let folded = lastConfiguredNote?.isFolded == true
        let capped = !folded && NoteTextCap.isCapped(
            fullHeight: fullTextHeight, expanded: isOversizeExpanded, isEditing: isEditing)
        var bodyHeight = fullTextHeight
        hiddenLineCount = 0
        if capped {
            let fit = lineBoundedFit(layoutManager: layoutManager, container: container)
            bodyHeight = fit.height
            hiddenLineCount = fit.hiddenLines
        }
        let target = folded ? 0 : bodyHeight
        if animateNextHeightChange {
            textHeightConstraint.animator().constant = target
            animateNextHeightChange = false
        } else {
            textHeightConstraint.constant = target
        }
        updateReadMoreVisibility(for: lastConfiguredNote)
    }

    /// The line-bounded cap fit (v0.7.14): walks the laid-out line
    /// fragments and finds the last one that fits entirely under the
    /// cap. Geometry: a fragment renders at container y + the TOP
    /// inset inside the text view, so it is fully visible in a view
    /// of height H iff its bottom ≤ H − inset — the capped height
    /// therefore ends exactly on a fragment bottom (+ the top
    /// inset), NOT on the full-height formula's bottom padding:
    /// keeping that padding would leave a 6 pt slice of the next
    /// line showing (the first CI run's test failure: fragment
    /// bottom 290.8 vs the 269 boundary the naive formula implied).
    /// Returns that height plus how many fragments fall below it.
    /// Falls back to the raw cap when not even one fragment fits.
    private func lineBoundedFit(layoutManager: NSLayoutManager,
                                container: NSTextContainer) -> (height: CGFloat, hiddenLines: Int) {
        let inset = textView.textContainerInset.height
        let capText = NoteTextCap.maxVisibleHeight - inset
        var bottoms: [CGFloat] = []
        var glyphIndex = 0
        let glyphCount = layoutManager.numberOfGlyphs
        while glyphIndex < glyphCount {
            var range = NSRange(location: 0, length: 0)
            let rect = layoutManager.lineFragmentRect(forGlyphAt: glyphIndex,
                                                      effectiveRange: &range)
            bottoms.append(rect.maxY)
            if range.length == 0 { break }
            glyphIndex = NSMaxRange(range)
        }
        let visibleCount = bottoms.filter { $0 <= capText + 0.5 }.count
        guard visibleCount > 0 else {
            return (NoteTextCap.maxVisibleHeight, max(0, bottoms.count - 1))
        }
        return (ceil(bottoms[visibleCount - 1]) + inset,
                bottoms.count - visibleCount)
    }

    /// The Read-more row shows on any unfolded, non-Trash note whose
    /// full text is taller than the cap — as "Read more" while capped,
    /// "Show less" once expanded. Its height collapse shares the
    /// footer's top-spacing bookkeeping with the Add-item row.
    private func updateReadMoreVisibility(for note: SNNote?) {
        let visible = !isTrashMode
            && note?.isFolded == false
            && fullTextHeight > NoteTextCap.maxVisibleHeight
        readMoreButton.isHidden = !visible
        readMoreHeightConstraint?.constant = visible ? 22 : 0
        if visible {
            // Counted title (v0.7.14): name what expanding reveals,
            // so the tap is informed — a paragraph or a novel.
            if isOversizeExpanded {
                readMoreButton.title = "Show less ⌃"
            } else if hiddenLineCount > 0 {
                readMoreButton.title = "Read more · \(hiddenLineCount) more line\(hiddenLineCount == 1 ? "" : "s") ⌄"
            } else {
                readMoreButton.title = "Read more ⌄"
            }
        }
        // The cap fade shows only while the text is actually cut:
        // oversize, not expanded, not being edited (editing uncaps).
        capFadeView.isHidden = !(visible && !isOversizeExpanded && !isEditing)
        updateFooterTopSpacing()
    }

    /// The footer sits 2 pt below whichever optional row (Add item,
    /// Read more, the formatting strip) is lowest and visible, and
    /// flush when all are gone.
    private func updateFooterTopSpacing() {
        let anyRowVisible = !addItemButton.isHidden || !readMoreButton.isHidden || isFormattingStripOpen
        footerTopConstraint?.constant = anyRowVisible ? 2 : 0
    }

    @objc private func toggleReadMore() {
        isOversizeExpanded.toggle()
        // Animated expand/collapse (v0.7.14): the height change runs
        // through the constraint's animator inside an animation
        // context, so the card grows/shrinks over a beat instead of
        // snapping. The flag is consumed by updateTextHeight; it is
        // also cleared here so an early return there can never leak
        // the animation into an unrelated height change.
        animateNextHeightChange = true
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.25
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            updateTextHeight()
        }
        animateNextHeightChange = false
    }

    // MARK: NSTextViewDelegate

    func textDidChange(_ notification: Notification) {
        onBecomeActive?(self)
        hideTaskDeleteButton()
        store.updateNoteBody(id: noteID, body: textView.string)
        // Everything derived from the text — the (attribute-only)
        // re-render, the height pass, the timestamp, the task progress —
        // is debounced together, so a keystroke does NO layout work at
        // all; the card catches up once typing pauses for 0.25 s.
        renderWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self = self else { return }
            self.textView.refreshRendering()
            self.updateTextHeight()
            if let note = self.store.note(id: self.noteID) {
                self.timestampLabel.stringValue = NoteCardView.timestampText(for: note.updatedAt)
                self.updateProgressLabel(note)
                self.updateAddItemVisibility(for: note)
            }
        }
        renderWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: work)
    }

    func textViewDidChangeSelection(_ notification: Notification) {
        if textView.selectedRange().length > 0, !isTrashMode {
            FormattingToolbar.shared.show(for: textView)
        } else {
            FormattingToolbar.shared.hide()
        }
    }

    // MARK: Task line keys (v0.7.2)

    /// The editor's command seam: Enter, Backspace, Tab and
    /// Shift-Tab get checklist behaviour on task lines, computed by
    /// the pure TaskLineEditing helpers and applied through the text
    /// view's own editing path (undoable, persisted like typing).
    /// Anything the helpers decline falls through to the standard
    /// command, untouched.
    func textView(_ textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        guard !isTrashMode, self.textView.mode == .standard,
              self.textView.selectedRange().length == 0 else { return false }
        let source = self.textView.string
        let cursor = self.textView.selectedRange().location

        if commandSelector == #selector(NSTextView.insertNewline(_:)) {
            guard let edit = TaskLineEditing.enterOnTask(source: source, cursor: cursor) else { return false }
            applyTaskLineEdit(edit)
            return true
        }
        if commandSelector == #selector(NSTextView.deleteBackward(_:)) {
            guard let edit = TaskLineEditing.backspaceAtTaskStart(source: source, cursor: cursor) else { return false }
            applyTaskLineEdit(edit)
            return true
        }
        if commandSelector == #selector(NSTextView.insertTab(_:))
            || commandSelector == #selector(NSTextView.insertBacktab(_:)) {
            let lineIndex = TaskLineEditing.lineIndex(at: cursor, in: source)
            let edit: TaskLineEdit?
            if commandSelector == #selector(NSTextView.insertTab(_:)) {
                edit = TaskLineEditing.indentTask(atLine: lineIndex, in: source)
            } else {
                edit = TaskLineEditing.outdentTask(atLine: lineIndex, in: source)
            }
            guard let edit = edit else { return false }
            // The caret keeps its position relative to the line's
            // content: it shifts by the indentation delta, clamped
            // to the line's start.
            let ns = source as NSString
            let lineStart = ns.lineRange(for: NSRange(location: min(cursor, ns.length), length: 0)).location
            let delta = (edit.replacement as NSString).length - edit.range.length
            let newCursor = min(max(cursor + delta, lineStart), (edit.source as NSString).length)
            if self.textView.shouldChangeText(in: edit.range, replacementString: edit.replacement) {
                self.textView.insertText(edit.replacement, replacementRange: edit.range)
                self.textView.didChangeText()
            }
            self.textView.setSelectedRange(NSRange(location: newCursor, length: 0))
            return true
        }
        return false
    }

    /// Applies one helper edit and lands the caret where the helper
    /// says it belongs in the new source.
    private func applyTaskLineEdit(_ edit: TaskLineEdit) {
        if textView.shouldChangeText(in: edit.range, replacementString: edit.replacement) {
            textView.insertText(edit.replacement, replacementRange: edit.range)
            textView.didChangeText()
        }
        textView.setSelectedRange(NSRange(location: min(edit.cursor, (textView.string as NSString).length), length: 0))
    }

    /// ⌘⏎ (wired from NoteTextView.keyDown): toggles the task on the
    /// caret's line, flipping its checkbox character through the same
    /// editing path a checkbox click uses. False when the caret is
    /// not on a task line, so the key keeps its default meaning.
    private func toggleTaskAtCursor() -> Bool {
        guard !isTrashMode, textView.mode == .standard else { return false }
        let ns = textView.string as NSString
        let cursor = min(textView.selectedRange().location, ns.length)
        let lineRange = ns.lineRange(for: NSRange(location: cursor, length: 0))
        guard let marker = textView.taskMarkers.first(where: {
            NSLocationInRange($0.markerRange.location, lineRange)
        }) else { return false }
        toggleTaskMarker(marker)
        return true
    }

    /// Flips one task's checkbox character through the editor's own
    /// undoable editing path — the single toggle seam shared by the
    /// ⌘⏎ handler above and the card's click handling (v0.7.11).
    private func toggleTaskMarker(_ marker: TaskMarker) {
        let replacement = marker.isChecked ? " " : "x"
        if textView.shouldChangeText(in: marker.checkboxCharRange, replacementString: replacement) {
            textView.insertText(replacement, replacementRange: marker.checkboxCharRange)
            textView.didChangeText()
        }
    }

    // MARK: Task hover delete (v0.7.2)

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let area = taskTrackingArea { removeTrackingArea(area) }
        let area = NSTrackingArea(rect: bounds,
                                  options: [.mouseMoved, .mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect],
                                  owner: self, userInfo: nil)
        addTrackingArea(area)
        taskTrackingArea = area
    }

    override func mouseMoved(with event: NSEvent) {
        super.mouseMoved(with: event)
        updateTaskDeleteButton(for: event)
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        hideTaskDeleteButton()
    }

    /// While this card is being edited, hovering a task line floats
    /// the × at the card's right edge, aligned with that line. The
    /// hit-test mirrors the checkbox click path in NoteTextView:
    /// window point → container coordinates → character index →
    /// the line's task marker.
    private func updateTaskDeleteButton(for event: NSEvent) {
        guard isEditing, !isTrashMode, textView.mode == .standard,
              let note = lastConfiguredNote, !note.isFolded,
              let layoutManager = textView.layoutManager, let container = textView.textContainer
        else { hideTaskDeleteButton(); return }
        let pointInCard = convert(event.locationInWindow, from: nil)
        guard textScroll.frame.contains(pointInCard) else { hideTaskDeleteButton(); return }
        var pointInContainer = textView.convert(event.locationInWindow, from: nil)
        pointInContainer.x -= textView.textContainerInset.width
        pointInContainer.y -= textView.textContainerInset.height
        layoutManager.ensureLayout(for: container)
        var fraction: CGFloat = 0
        let charIndex = layoutManager.characterIndex(for: pointInContainer, in: container,
                                                     fractionOfDistanceBetweenInsertionPoints: &fraction)
        let ns = textView.string as NSString
        guard charIndex <= ns.length else { hideTaskDeleteButton(); return }
        let lineRange = ns.lineRange(for: NSRange(location: charIndex, length: 0))
        guard let marker = textView.taskMarkers.first(where: {
            NSLocationInRange($0.markerRange.location, lineRange)
        }) else { hideTaskDeleteButton(); return }

        // The line's fragment rect, in container coordinates like
        // the layout manager's tick drawing; offset by the text
        // inset (the same correction the click path applies in
        // reverse), then converted up into card coordinates.
        let glyphIndex = layoutManager.glyphIndexForCharacter(at: marker.markerRange.location)
        let fragment = layoutManager.lineFragmentRect(forGlyphAt: glyphIndex, effectiveRange: nil)
        let rectInText = NSRect(x: fragment.minX + textView.textContainerInset.width,
                                y: fragment.minY + textView.textContainerInset.height,
                                width: fragment.width, height: fragment.height)
        let rectInCard = textView.convert(rectInText, to: self)
        hoveredTaskLineRange = lineRange
        taskDeleteButton.frame = NSRect(x: bounds.width - 13 - 18,
                                        y: rectInCard.midY - 8,
                                        width: 18, height: 16)
        taskDeleteButton.isHidden = false
    }

    private func hideTaskDeleteButton() {
        taskDeleteButton.isHidden = true
        hoveredTaskLineRange = nil
    }

    /// Removes the hovered task's whole line — including its line
    /// terminator, or the preceding one when it is the final line —
    /// through the text view's editing path.
    @objc private func deleteHoveredTask() {
        guard let lineRange = hoveredTaskLineRange else { return }
        let ns = textView.string as NSString
        var deletion = lineRange
        if deletion.location + deletion.length >= ns.length, deletion.location > 0,
           !textView.string.hasSuffix("\n") {
            deletion = NSRange(location: deletion.location - 1, length: deletion.length + 1)
        }
        hideTaskDeleteButton()
        if textView.shouldChangeText(in: deletion, replacementString: "") {
            textView.insertText("", replacementRange: deletion)
            textView.didChangeText()
        }
        window?.makeFirstResponder(textView)
    }

    /// Clicks that land on the card's own chrome — the padding, the
    /// progress row, gaps between attachments — reach the card itself
    /// rather than the text view. They used to die there (v0.7.3:
    /// Femi clicked cards repeatedly and never landed in the editor);
    /// now they put the caret at the nearest text position, like
    /// clicking the text itself. Interactive subviews (footer
    /// buttons, checkboxes, attachment cards) keep their own clicks.
    override func mouseDown(with event: NSEvent) {
        if !isTrashMode, lastConfiguredNote?.isFolded == false {
            let pointInCard = convert(event.locationInWindow, from: nil)
            // Checklist ticks first (v0.7.11, #34): clicks over the
            // text reach the card whenever the editor's own mouseDown
            // doesn't get them (its frame never covered its text —
            // see layout()), so run the editor's checkbox test here,
            // in the editor's coordinates, and toggle through the
            // shared editing path. Clicks elsewhere on the card keep
            // the click-to-focus behaviour below.
            if event.clickCount == 1, textScroll.frame.contains(pointInCard),
               let marker = textView.taskMarker(forClickAt: textView.convert(pointInCard, from: self)) {
                toggleTaskMarker(marker)
                return
            }
            focusEditorAtNearestPosition(to: pointInCard)
            return
        }
        super.mouseDown(with: event)
    }

    /// Focuses the editor with the caret at the text position nearest
    /// the given point in card coordinates (the same window →
    /// container → character-index math as the checkbox click path).
    private func focusEditorAtNearestPosition(to pointInCard: NSPoint) {
        guard let layoutManager = textView.layoutManager, let container = textView.textContainer else {
            focusEditor()
            return
        }
        var pointInContainer = textView.convert(pointInCard, from: self)
        pointInContainer.x -= textView.textContainerInset.width
        pointInContainer.y -= textView.textContainerInset.height
        layoutManager.ensureLayout(for: container)
        var fraction: CGFloat = 0
        let charIndex = layoutManager.characterIndex(for: pointInContainer, in: container,
                                                      fractionOfDistanceBetweenInsertionPoints: &fraction)
        focusEditor(cursorAt: charIndex)
    }

    /// Focuses the editor, placing the cursor at the end of the text —
    /// or at `cursorAt` (a character offset, clamped to the text) when
    /// the caller knows a better spot: a fresh checklist note wants
    /// the cursor right after the first line's "- [ ] " prefix, ready
    /// to type the first task.
    func focusEditor(cursorAt: Int? = nil) {
        // Make the window key first (v0.7.4): programmatic focus into
        // a non-key window leaves the editor first responder on paper
        // but receiving no keystrokes — the capture round's failures.
        if let window = window, !window.isKeyWindow { window.makeKey() }
        window?.makeFirstResponder(textView)
        let length = (textView.string as NSString).length
        let location = cursorAt.map { min(max($0, 0), length) } ?? length
        textView.setSelectedRange(NSRange(location: location, length: 0))
    }

    // MARK: Footer actions

    /// Aa: expand or collapse the inline formatting strip
    /// (v0.7.8, Variation 2). Opening it closes any other card's
    /// strip; tapping Aa again, folding the card, or clicking away
    /// (editing ends) collapses it. Internal rather than private
    /// so the behaviour tests can drive it.
    @objc func toggleFormattingStrip() {
        guard !isTrashMode else { return }
        onBecomeActive?(self)
        if isFormattingStripOpen {
            closeFormattingStrip()
            return
        }
        if let owner = NoteCardView.formattingStripOwner, owner !== self {
            owner.closeFormattingStrip()
        }
        isFormattingStripOpen = true
        NoteCardView.formattingStripOwner = self
        formattingStrip.isHidden = false
        formattingStripHeightConstraint.constant = 34
        updateFooterTopSpacing()
        layoutSubtreeIfNeeded()
    }

    func closeFormattingStrip() {
        guard isFormattingStripOpen else { return }
        isFormattingStripOpen = false
        if NoteCardView.formattingStripOwner === self {
            NoteCardView.formattingStripOwner = nil
        }
        formattingStrip.isHidden = true
        formattingStripHeightConstraint.constant = 0
        updateFooterTopSpacing()
        layoutSubtreeIfNeeded()
    }

    @objc private func fmtBold() { EditorActions.bold(textView); afterFormat() }
    @objc private func fmtItalic() { EditorActions.italic(textView); afterFormat() }
    @objc private func fmtUnderline() { EditorActions.underline(textView); afterFormat() }
    @objc private func fmtHighlight() { EditorActions.highlight(textView); afterFormat() }
    @objc private func fmtStrike() { EditorActions.strikethrough(textView); afterFormat() }
    @objc private func fmtCode() { EditorActions.inlineCode(textView); afterFormat() }
    @objc private func fmtLink() { EditorActions.insertLink(textView); afterFormat() }
    @objc private func fmtTask() { EditorActions.makeTaskList(textView); afterFormat() }

    private func afterFormat() {
        store.updateNoteBody(id: noteID, body: textView.string)
        textView.refreshRendering()
        updateTextHeight()
        // The strip's buttons take the click; hand the keyboard
        // straight back to the editor so the flow is select → Aa →
        // Bold → keep typing.
        window?.makeFirstResponder(textView)
    }

    @objc private func togglePin() {
        // No reloadFromStore() here: the store change fires
        // onStructuralChange, and the controller's diffed reload
        // reconfigures this card with its new pin state and order.
        // Reloading here too would re-render a card the reload may have
        // just detached, for nothing.
        store.toggleNotePin(id: noteID)
    }

    @objc private func showGearMenu(_ sender: NSButton) {
        onBecomeActive?(self)
        let note = store.note(id: noteID)
        // The menu opens over the notes below this one; keep the
        // accent ring on THIS card while it is open so its owner is
        // never in doubt (Nov 28).
        setMenuHighlight(true)
        GearMenu.show(relativeTo: sender,
                      isPinned: note?.isPinned ?? false,
                      isFolded: note?.isFolded ?? false,
                      color: note?.color ?? .none,
                      mode: note?.mode ?? .standard,
                      actions: GearMenu.Actions(
                        onPin: { [weak self] in self?.togglePin() },
                        onFold: { [weak self] in self?.toggleFold() },
                        onDuplicate: isTrashMode ? nil : { [weak self] in
                            guard let self = self else { return }
                            // The store change fires onStructuralChange;
                            // the controller's reload shows the copy
                            // below the original.
                            self.store.duplicateNote(id: self.noteID)
                        },
                        onColor: { [weak self] token in
                            guard let self = self else { return }
                            self.store.setNoteColor(id: self.noteID, color: token)
                            self.reloadFromStore()
                        },
                        onMode: { [weak self] mode in
                            guard let self = self else { return }
                            // Mode is rendering only — switching never
                            // mutates the source (register §3.12).
                            self.store.setNoteMode(id: self.noteID, mode: mode)
                            self.reloadFromStore()
                        },
                        onClearCompletedTasks: { [weak self] in self?.clearCompletedTasks() },
                        onExport: { [weak self] in self?.exportNote() },
                        folders: isTrashMode ? [] : store.folders.map {
                            GearMenu.FolderItem(id: $0.id, name: $0.name, color: $0.color)
                        },
                        currentFolderID: folderID,
                        recentFolderIDs: Preferences.recentMoveFolderIDs,
                        onMove: isTrashMode ? nil : { [weak self] targetID in
                            guard let self = self else { return }
                            self.store.moveNote(id: self.noteID, to: targetID)
                            Preferences.recordMove(to: targetID)
                        },
                        onNewFolder: isTrashMode ? nil : { [weak self] in self?.createFolderAndMove() },
                        onExportImage: isTrashMode ? nil : { [weak self] in self?.exportNoteAsImage() },
                        onDismiss: { [weak self] in self?.setMenuHighlight(false) }
                      ))
    }

    /// Opens this card's gear menu from the keyboard (the panel's
    /// ⇧⌘M, v0.8.0) — the same menu the gear button shows, anchored
    /// to that button.
    func openGearMenu() {
        showGearMenu(gearButton)
    }

    /// The Move to Folder page's New Folder… escape: name a folder,
    /// create it, and file this note into it.
    private func createFolderAndMove() {
        let alert = NSAlert()
        alert.messageText = "New Folder"
        alert.informativeText = "Name the new folder — this note moves into it."
        alert.addButton(withTitle: "Create and Move")
        alert.addButton(withTitle: "Cancel")
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
        field.placeholderString = "Folder name"
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        PanelController.shared.beginChildInteraction()
        let response = alert.runModal()
        PanelController.shared.endChildInteraction()
        guard response == .alertFirstButtonReturn else { return }
        let name = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        let folder = store.createFolder(name: name)
        store.moveNote(id: noteID, to: folder.id)
        Preferences.recordMove(to: folder.id)
    }

    /// Renders this note's card to a PNG (v0.8.0): a fresh card for
    /// the same note, laid out off-screen at this card's width and
    /// its full expanded (or folded) height, snapshotted with the
    /// same view-rendering the CI probe uses — no screen recording,
    /// no window ever shown.
    @objc private func exportNoteAsImage() {
        guard let note = store.note(id: noteID) else { return }
        let width = max(bounds.width, 300)
        let card = NoteCardView(note: note)
        let window = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: width, height: 200),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = card
        card.frame = NSRect(x: 0, y: 0, width: width, height: 200)
        card.layoutSubtreeIfNeeded()
        let height = max(ceil(card.fittingSize.height), 60)
        window.setContentSize(NSSize(width: width, height: height))
        card.frame = NSRect(x: 0, y: 0, width: width, height: height)
        card.layoutSubtreeIfNeeded()
        guard let rep = card.bitmapImageRepForCachingDisplay(in: card.bounds) else { return }
        card.cacheDisplay(in: card.bounds, to: rep)
        guard let png = rep.representation(using: .png, properties: [:]) else { return }

        let panel = NSSavePanel()
        panel.nameFieldStringValue = note.title + ".png"
        panel.allowedContentTypes = [.png]
        PanelController.shared.beginChildInteraction()
        panel.begin { result in
            PanelController.shared.endChildInteraction()
            guard result == .OK, let url = panel.url else { return }
            try? png.write(to: url)
        }
    }

    /// The folded card's unfold chevron (rubric §2 A5) needs an
    /// @objc entry point; the fold itself is the same toggleFold()
    /// the footer double-click runs.
    @objc private func unfoldTapped() { toggleFold() }

    func toggleFold() {
        guard let note = store.note(id: noteID) else { return }
        let folded = !note.isFolded
        // 200 ms ease-in-out, per the design package's motion table.
        // The flip goes through the FULL configure path (v0.7.8), not
        // a bare applyFold: setNoteFolded now notifies, and
        // reloadFromStore reconfigures the card end-to-end — fold
        // visuals, a fresh render, and a re-measured text height.
        // The old local-only applyFold left the card's configured
        // state stale against the store, and the Part 5 re-test
        // (Nov 30) recorded an unfolded card whose body never came
        // back. Constraint changes inside configure animate under
        // this context; visibility flips apply immediately.
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.2
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            context.allowsImplicitAnimation = true
            store.setNoteFolded(id: noteID, folded: folded)
            reloadFromStore()
            layoutSubtreeIfNeeded()
        }
    }

    @objc private func clearCompletedTasks() {
        guard let note = store.note(id: noteID) else { return }
        let kept = note.body.components(separatedBy: "\n").filter { line in
            let t = line.trimmingCharacters(in: .whitespaces)
            return !(t.hasPrefix("- [x]") || t.hasPrefix("- [X]"))
        }
        textView.string = kept.joined(separator: "\n")
        store.updateNoteBody(id: noteID, body: textView.string)
        textView.refreshRendering()
        updateTextHeight()
        reloadProgress()
    }

    private func reloadProgress() {
        if let note = store.note(id: noteID) { updateProgressLabel(note) }
    }

    @objc private func exportNote() {
        guard let note = store.note(id: noteID) else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = note.title + ".md"
        panel.allowedContentTypes = [.plainText]
        PanelController.shared.beginChildInteraction()
        panel.begin { [weak self] result in
            PanelController.shared.endChildInteraction()
            guard result == .OK, let url = panel.url else { return }
            try? note.body.write(to: url, atomically: true, encoding: .utf8)
            _ = self
        }
    }

    @objc private func shareNote(_ sender: NSButton) {
        guard let note = store.note(id: noteID) else { return }
        var items: [Any] = [note.body]
        for attachment in note.attachments {
            items.append(store.attachmentURL(attachment))
        }
        let picker = NSSharingServicePicker(items: items)
        PanelController.shared.beginChildInteraction()
        picker.show(relativeTo: sender.bounds, of: sender, preferredEdge: .minY)
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
            PanelController.shared.endChildInteraction()
        }
    }

    @objc private func trashNote() {
        if isTrashMode {
            store.deletePermanently(id: noteID)
        } else {
            store.moveToTrash(id: noteID)
        }
    }

    // MARK: Attachments UI

    /// Decoded card images keyed by attachment ID, so attachment rebuilds
    /// never decode the same image twice.
    private static let imageCache: NSCache<NSUUID, NSImage> = {
        let cache = NSCache<NSUUID, NSImage>()
        cache.countLimit = 64
        return cache
    }()

    /// The image a card displays for an attachment: the store-written
    /// thumbnail when one exists (attachments added in v0.1.1+), else the
    /// original file — decoded once, then served from the cache.
    private static func cardImage(for attachment: SNAttachment, store: NoteStore) -> NSImage? {
        let key = attachment.id as NSUUID
        if let cached = imageCache.object(forKey: key) { return cached }
        let thumbURL = store.thumbnailURL(for: attachment)
        let url = FileManager.default.fileExists(atPath: thumbURL.path) ? thumbURL : store.attachmentURL(attachment)
        guard let image = NSImage(contentsOf: url) else { return nil }
        imageCache.setObject(image, forKey: key)
        return image
    }

    private func rebuildAttachments(_ note: SNNote) {
        for sub in attachmentsStack.arrangedSubviews {
            attachmentsStack.removeArrangedSubview(sub)
            sub.removeFromSuperview()
        }
        for attachment in note.attachments {
            let view = attachmentView(for: attachment)
            attachmentsStack.addArrangedSubview(view)
            view.widthAnchor.constraint(equalTo: attachmentsStack.widthAnchor).isActive = true
        }
        attachmentsStack.isHidden = note.attachments.isEmpty || note.isFolded
        // Text starts 5 pt below the card top when there is no file
        // block (5 + the text view's 6 pt inset = the package's 11);
        // below a file block it gets a small gap instead.
        textTopConstraint?.constant = note.attachments.isEmpty ? -6 : 7
    }

    /// "JPEG image · 3.8 MB · dropped in from Finder" — type from the
    /// extension, size from disk, and the provenance segment recorded
    /// at capture time (audit 4.25). Attachments recorded before
    /// origins existed show no provenance segment — never a fabricated
    /// one.
    private func attachmentMeta(for attachment: SNAttachment, url: URL) -> String {
        let ext = url.pathExtension.lowercased()
        let typeName: String
        switch ext {
        case "jpg", "jpeg": typeName = "JPEG image"
        case "png": typeName = "PNG image"
        case "gif": typeName = "GIF image"
        case "heic", "heif": typeName = "HEIC image"
        case "tiff", "tif": typeName = "TIFF image"
        case "pdf": typeName = "PDF document"
        case "txt", "md": typeName = "Text file"
        case "": typeName = "File"
        default: typeName = "\(ext.uppercased()) file"
        }
        var parts = [typeName]
        if let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
           let size = attributes[.size] as? Int64 {
            parts.append(ByteCountFormatter.string(fromByteCount: size, countStyle: .file))
        }
        if let origin = attachment.origin, !origin.isEmpty {
            parts.append(origin)
        }
        return parts.joined(separator: " · ")
    }

    /// The package's file card (audits 4.24–4.28): no container — the
    /// thumbnail and text sit directly on the card. Filename 12.5 pt at
    /// weight 700 over the meta line, with the "Open in Quick Look" link
    /// row under the meta. A linked file that has gone missing renders
    /// a graceful missing-file state instead of a dead link.
    private func attachmentView(for attachment: SNAttachment) -> NSView {
        let container = NSView()
        container.translatesAutoresizingMaskIntoConstraints = false

        let url = store.attachmentURL(attachment)
        let exists = store.attachmentFileExists(attachment)

        let nameLabel = NSTextField(labelWithString: attachment.fileName)
        nameLabel.font = NSFont.systemFont(ofSize: 12.5, weight: .bold)
        nameLabel.textColor = SNTheme.primaryText
        nameLabel.lineBreakMode = .byTruncatingTail
        nameLabel.translatesAutoresizingMaskIntoConstraints = false

        let metaLabel = NSTextField(labelWithString: exists ? attachmentMeta(for: attachment, url: url)
                                                            : "Original file not found")
        metaLabel.font = NSFont.systemFont(ofSize: 11)
        metaLabel.textColor = SNTheme.tertiaryText
        metaLabel.lineBreakMode = .byTruncatingTail
        metaLabel.translatesAutoresizingMaskIntoConstraints = false

        let metaStack = NSStackView(views: [nameLabel, metaLabel])
        metaStack.orientation = .vertical
        metaStack.alignment = .leading
        metaStack.spacing = 2
        metaStack.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(metaStack)

        // "Open in Quick Look" link row under the meta (audit 4.26),
        // aligned with the name/meta column.
        let quickLookButton = NSButton(title: "Open in Quick Look", target: self, action: #selector(openQuickLook(_:)))
        quickLookButton.bezelStyle = .inline
        quickLookButton.isBordered = false
        quickLookButton.font = NSFont.systemFont(ofSize: 11)
        quickLookButton.contentTintColor = SNTheme.link
        quickLookButton.alignment = .left
        quickLookButton.identifier = NSUserInterfaceItemIdentifier(attachment.id.uuidString)
        quickLookButton.translatesAutoresizingMaskIntoConstraints = false
        quickLookButton.isHidden = !exists
        container.addSubview(quickLookButton)

        let leadingAnchor: NSLayoutXAxisAnchor
        if exists, attachment.isImage, let image = NoteCardView.cardImage(for: attachment, store: store) {
            let imageView = NSImageView(image: image)
            imageView.imageScaling = .scaleProportionallyUpOrDown
            imageView.wantsLayer = true
            imageView.layer?.cornerRadius = 7
            imageView.layer?.masksToBounds = true
            imageView.layer?.borderWidth = 1
            imageView.layer?.borderColor = SNTheme.fileThumbBorder.cgColor
            imageView.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(imageView)
            NSLayoutConstraint.activate([
                imageView.topAnchor.constraint(equalTo: container.topAnchor),
                imageView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
                imageView.widthAnchor.constraint(equalToConstant: 74),
                imageView.heightAnchor.constraint(equalToConstant: 62),
                metaStack.topAnchor.constraint(equalTo: container.topAnchor, constant: 4),
            ])
            leadingAnchor = imageView.trailingAnchor
            NSLayoutConstraint.activate([
                metaStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            ])
        } else {
            let icon = NSImageView(image: NSWorkspace.shared.icon(forFile: url.path))
            icon.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(icon)
            NSLayoutConstraint.activate([
                icon.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 2),
                icon.topAnchor.constraint(equalTo: container.topAnchor, constant: 2),
                icon.widthAnchor.constraint(equalToConstant: 28),
                icon.heightAnchor.constraint(equalToConstant: 28),
                metaStack.topAnchor.constraint(equalTo: container.topAnchor, constant: 2),
            ])
            leadingAnchor = icon.trailingAnchor
            NSLayoutConstraint.activate([
                metaStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            ])
        }
        NSLayoutConstraint.activate([
            metaStack.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            quickLookButton.leadingAnchor.constraint(equalTo: metaStack.leadingAnchor),
            quickLookButton.topAnchor.constraint(equalTo: metaStack.bottomAnchor, constant: 5),
            quickLookButton.bottomAnchor.constraint(equalTo: container.bottomAnchor),
        ])

        // Clicking the thumbnail/meta opens the file in its default app
        // (unchanged behaviour); the Quick Look row sits below the
        // covered area and keeps its own action.
        if exists {
            let openButton = NSButton(title: "", target: self, action: #selector(openAttachment(_:)))
            openButton.isTransparent = true
            openButton.identifier = NSUserInterfaceItemIdentifier(attachment.id.uuidString)
            openButton.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(openButton)
            NSLayoutConstraint.activate([
                openButton.leadingAnchor.constraint(equalTo: container.leadingAnchor),
                openButton.trailingAnchor.constraint(equalTo: container.trailingAnchor),
                openButton.topAnchor.constraint(equalTo: container.topAnchor),
                openButton.bottomAnchor.constraint(equalTo: metaStack.bottomAnchor, constant: 2),
            ])
        }
        return container
    }

    @objc private func openAttachment(_ sender: NSButton) {
        guard let raw = sender.identifier?.rawValue,
              let note = store.note(id: noteID),
              let attachment = note.attachments.first(where: { $0.id.uuidString == raw }) else { return }
        NSWorkspace.shared.open(store.attachmentURL(attachment))
    }

    @objc private func openQuickLook(_ sender: NSButton) {
        guard let raw = sender.identifier?.rawValue,
              let note = store.note(id: noteID),
              let attachment = note.attachments.first(where: { $0.id.uuidString == raw }) else { return }
        QuickLookPresenter.shared.present(url: store.attachmentURL(attachment))
    }

    // MARK: Reorder drag (audit 6.14)

    /// Begins a drag session carrying this note's ID. Called by the
    /// content controller when the footer strip reports a
    /// press-hold-drag; the controller owns the drop side.
    func beginReorderDrag(with event: NSEvent) {
        let pasteboardItem = NSPasteboardItem()
        pasteboardItem.setString(noteID.uuidString, forType: .snNote)
        let draggingItem = NSDraggingItem(pasteboardWriter: pasteboardItem)
        if let rep = bitmapImageRepForCachingDisplay(in: bounds) {
            cacheDisplay(in: bounds, to: rep)
            let image = NSImage(size: bounds.size)
            image.addRepresentation(rep)
            draggingItem.setDraggingFrame(bounds, contents: image)
        } else {
            draggingItem.setDraggingFrame(bounds, contents: nil)
        }
        beginDraggingSession(with: [draggingItem], event: event, source: self)
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        return .move
    }

    // MARK: Drag & drop (files onto a card: images embed, files link)

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard !isTrashMode else { return [] }
        // Temporary accent ring while a drag hovers (cards otherwise
        // carry no border, audit 2.28).
        layer?.borderColor = SNTheme.accent.cgColor
        layer?.borderWidth = 2
        return .copy
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        restoreDragBorder()
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        restoreDragBorder()
        let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: nil) as? [URL] ?? []
        guard !urls.isEmpty else { return false }
        var added = false
        for url in urls {
            if store.addAttachment(noteID: noteID, from: url, origin: "dropped in from Finder") != nil { added = true }
        }
        if added { reloadFromStore() }
        return added
    }

    private func restoreDragBorder() {
        if isEditing {
            layer?.borderColor = SNTheme.accentRing.cgColor
            layer?.borderWidth = 2
        } else {
            layer?.borderWidth = 0
        }
    }
}

/// The checklist progress bar (audit 4.22): 5 pt, rounded, track
/// rgba(120,120,135,0.2), fill in the task green.
final class ProgressBarView: NSView {
    var fraction: Double = 0 {
        didSet { needsDisplay = true }
    }

    override func draw(_ dirtyRect: NSRect) {
        let track = NSBezierPath(roundedRect: bounds, xRadius: 2.5, yRadius: 2.5)
        SNTheme.progressTrack.setFill()
        track.fill()
        let clamped = min(max(fraction, 0), 1)
        guard clamped > 0 else { return }
        let width = max(bounds.height, bounds.width * CGFloat(clamped))
        let fill = NSBezierPath(roundedRect: NSRect(x: 0, y: 0, width: width, height: bounds.height),
                                xRadius: 2.5, yRadius: 2.5)
        SNTheme.taskDone.setFill()
        fill.fill()
    }
}

/// Presents one file in Quick Look (the file card's link row, 4.26).
final class QuickLookPresenter: NSObject, QLPreviewPanelDataSource, QLPreviewPanelDelegate {
    static let shared = QuickLookPresenter()
    private var url: URL?

    func present(url: URL) {
        self.url = url
        guard let panel = QLPreviewPanel.shared() else { return }
        panel.dataSource = self
        panel.delegate = self
        panel.currentPreviewItemIndex = 0
        PanelController.shared.beginChildInteraction()
        panel.makeKeyAndOrderFront(nil)
        panel.reloadData()
    }

    func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int {
        url == nil ? 0 : 1
    }

    func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> QLPreviewItem! {
        guard let url = url else { return nil }
        return url as NSURL
    }

    func previewPanelWillClose(_ panel: QLPreviewPanel!) {
        PanelController.shared.endChildInteraction()
    }
}

/// A footer icon button with the design package's hover treatment:
/// a soft wash in a 6 pt-radius rounded rect while the pointer is over it.
final class HoverFooterButton: NSButton {
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas where area.owner === self {
            removeTrackingArea(area)
        }
        addTrackingArea(NSTrackingArea(rect: bounds,
                                       options: [.mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        layer?.backgroundColor = SNTheme.hoverBackground.cgColor
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        layer?.backgroundColor = NSColor.clear.cgColor
    }
}

/// The footer strip: a plain area whose double-click toggles fold
/// (Decision 6). Buttons inside it consume their own clicks first.
/// It is also the drag handle for reordering (audit 6.14): a press
/// held ~150 ms that then moves past ~4 pt starts a reorder drag.
final class FooterStripView: NSView {
    var onDoubleClick: (() -> Void)?
    var onDragInitiated: ((NSEvent) -> Void)?
    /// A plain single click on the strip asks the card to focus its
    /// editor (v0.7.3). Fires on mouse-down, so it composes with the
    /// strip's other gestures: a double-click still folds (focus
    /// first is harmless) and a press-hold-drag still reorders.
    var onFocusRequest: (() -> Void)?
    private var downTimestamp: TimeInterval = 0
    private var downLocation: NSPoint = .zero
    private var dragStarted = false

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 {
            onDoubleClick?()
            return
        }
        onFocusRequest?()
        downTimestamp = event.timestamp
        downLocation = event.locationInWindow
        dragStarted = false
        super.mouseDown(with: event)
    }

    override func mouseDragged(with event: NSEvent) {
        if !dragStarted,
           event.timestamp - downTimestamp >= 0.15,
           hypot(event.locationInWindow.x - downLocation.x,
                 event.locationInWindow.y - downLocation.y) > 4 {
            dragStarted = true
            onDragInitiated?(event)
            return
        }
        super.mouseDragged(with: event)
    }
}
