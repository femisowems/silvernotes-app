# SilverNotes — Guided Capture Script (visual audit, Variation A)

One continuous Loom recording, silent is fine — the frames are what's
graded. Go slow: **pause ~2 seconds at every numbered stop** so each
state lands on clean frames. If a step doesn't work, don't stop —
keep recording; the failure is data too. Total: ~3–4 minutes.

## Prep (before you hit record)

1. SilverNotes **v0.7.6** installed (Settings → Check for Updates).
   (v0.7.5–v0.7.6 changed only the header — it is now a flat
   toolbar with a subline under the title, not a floating pill.
   That's expected, not a bug; the Part 5 re-test below is
   unchanged.)
2. Settings → Appearance: density **Standard**, width **Standard**.
   Panel side: right. macOS appearance: **Light**.
3. Have a Finder window open behind the panel with **one image file**
   visible (for the drag beat — optional, skip if awkward).
4. Panel closed, desktop visible.

## The take

1. **Sliver** — desktop only, panel closed. Pause on the edge tab.
2. **Slide-in** — open the panel with **⌃⌥⌘Space**.
3. **Folders home** — pause on the folder list.
4. **All Notes (Standard)** — open it, pause. *(This is also v0.5.1
   check 36: cards with text + footers, correct bottom-bar count.)*
5. **Scroll** — slowly to the bottom of the list, then back to the top.
6. **Gear menu** — open it on the first card, pause, then close it.
7. **Fold** — fold a note (gear → Fold), pause, unfold it.
8. **Formatting toolbar** — click into the Welcome note, drag-select a
   sentence, pause with the toolbar showing, then Esc.
9. **Aa popover** — open it on any card, pause, close it.
10. **Drag-in** *(optional)* — drag the image from Finder onto the
    panel, pause on the drop highlight, drop it.
11. **Empty state** — Back → open the empty "Testing..." folder, pause.
12. **Trash** — Back → Trash, pause.
13. **Search** — open search, type `welcome`, pause on the results,
    then clear and close search.
14. **Settings** — open via the bottom-bar gear: General pane, pause;
    Appearance pane, pause; close Settings.
15. **Compact + expand** — Settings → Appearance → density Compact;
    All Notes; the list should open with **every note already
    expanded** into its full card — pause on that. *(The
    everything-expanded default, corrected in v0.6.2.)* Then **double-click the "Welcome
    to SilverNotes" row** so it expands into its card, pause.
    *(v0.5.1 check 38.)* Then set density back to Standard.
16. **Keyboard** — close the panel, reopen with ⌃⌥⌘Space, and press
    **Esc without clicking anything**. *(v0.5.1 check 37.)*
    Stop the recording.

## Part 2 — dark mode (separate short recording, whenever)

1. Start in **Light**. Open the panel with ⌃⌥⌘Space and go to the
   **Folders home** — leave the panel open for the next step.
2. macOS appearance → **Dark** (Control Centre) *while the panel
   stays open*. Pause on the folder home: names should stay
   readable — dark cards, light text, nothing white-on-white.
   *(The v0.7.1 flip check — the panel must follow the system
   without being reopened.)*
3. Click into All Notes (Standard), pause; scroll once; open the
   gear menu on the first card, pause.
4. Switch appearance back to **Light**, still with the panel open,
   and pause — surfaces should follow back.
5. Stop.

## Part 3 — the v0.7.2 surfaces (same session, ~1 minute)

1. **Gear-menu dismiss** — open any note's gear menu, then click a
   different note in the panel: the menu should close and the
   click should do nothing else.
2. **Checklist editing** — create a Checklist Note (+ menu), type
   a task, press Enter (a fresh task starts), use **+ Add item**
   once, then fold the note from its gear menu: the folded title
   should read your task text (or "Checklist · 0 of 3 done").
3. **Trash rows** — trash any note, open Trash: full-width rows
   with the deleted date and Restore / Delete Forever; tap
   Restore and confirm the note is back.

## Part 4 — the v0.7.3 surfaces (same session, ~1 minute)

1. **Click-to-edit** — in All Notes, click once on a note's TEXT
   and type a word (the card should ring and take the text); undo
   it. Then click once on the card's bottom strip and type again;
   undo. Then click the card's edge/padding and type once more.
2. **Wheel over a note** — park the pointer over the middle of a
   note card and scroll: the list should move, same as over the
   gaps.
3. **Read more** — find the Welcome note (or any long one): it
   should sit capped with a "Read more" row. Click Read more —
   full note; click "Show less" — capped again.
4. **Gear menu at the bottom** — scroll so a note sits at the
   panel's bottom edge and open its gear menu: it should open
   ABOVE the note, and the note should keep an accent ring while
   the menu is open. Close the menu — ring gone.

## Part 5 — the v0.7.4 re-test round (~2 minutes)

The v0.7.3 capture (Nov 28) confirmed five failures and left six
checks unperformed. This part re-tests all of them. Tip from that
round: PIN the panel open (Settings → General) before recording,
and mark each step in the guide AFTER its take, so clicking the
guide doesn't close the panel mid-step.

1. **Type in a note** — click a note's text and type a sentence:
   the words should appear as you type. Undo.
2. **Checklist typing** — + menu → Checklist, click the first
   task line and type a task, press Enter, type a second task.
   Both should appear; the count should read "0 of 2 done".
3. **Search typing** — open search (⌘F or the magnifier), type a
   word from one of your notes: the word appears in the field and
   the list filters. Clear and close search.
4. **Wheel over a note** — pointer over the middle of a note,
   scroll down until the LAST note is fully visible, footer and
   all; scroll back up. (Re-tests Part 4 step 2 and the Part 1
   scroll-to-bottom step together.)
5. **Esc closes** — close the panel, reopen it with the hotkey
   (⌃⌥⌘Space), DON'T click anything, press Esc: the panel should
   close.
6. **Bottom bar on Folders home** — open Folders home: the bottom
   bar (folder count + Settings gear) should be fully visible,
   nothing hidden behind the Dock. Tap the gear — Settings opens.
7. **Aa popover** — on a note near the panel's BOTTOM, tap Aa:
   the popover should open above the card (or below a top card),
   centred over the card, not spilling past the panel's edge.
8. **Appearance option** — Settings → Appearance: switch to Dark
   (panel and Settings both go dark), then Light, then back to
   System. Folder names stay readable in each.
9. **Fold** — gear menu → Fold on any note: it collapses to its
   title row. Gear menu → Unfold: full card again.
10. **Formatting toolbar** — click into a note, drag across a few
    words to select them: the floating toolbar should appear;
    tap Bold — the words gain ** marks.

## What this covers

Rubric states A1–A9, A11–A15 (A10 first-run welcome is prose-only in
the mockup and can't be captured without a fresh store), v0.5.1
confirmation checks 36–38, the all-expanded default in every
density (beat 15), the v0.7.2 checks 39–43 (Part 3), and the
v0.7.3 checks 44–48 (Part 4; check 47 is the Part 2 flip with
Settings open), and the v0.7.4 re-test round (Part 5) covering the
five confirmed v0.7.3 failures and the six checks the Nov 28
capture never performed.
Grading: VISUAL-AUDIT-RUBRIC.md (119 rows).

## Part 6 — v0.7.8 confirmation (added Nov 30, 2026)

Guided Video Recording session 5 ("SilverNotes — v0.7.8 confirmation capture (Part 6)"). Nine steps re-testing the v0.7.8 round on-device: (1) checklist create → type → Enter → type yields exactly 2 tasks; (2) checkbox click toggles both ways; (3) Fold → Unfold restores the body — and since v0.7.9/v0.7.10 the folded card itself is graded here too: slim (not a tall shell), and a folded checklist shows its progress bar + count in their own row under the title, never struck through it (#40/#42); (4) search type → clear restores the full list; (5) mouse drag-select + Bold; (6) Aa inline strip opens in-card, one at a time; (7) Read more chip expands/collapses (the step Part 5 missed — settles #20 on device); (8) Spaces: tab present on the other desktop, panel state identical across desktops; (9) Settings visual pass — since v0.7.10 this grades **Variation A** (grouped boxes, native controls, filled sidebar selection; Femi switched from B on Dec 1) + Appearance Dark → System. Prep: update to the latest release first, pin the panel open, have a checklist + a long note + ordinary notes ready, two desktops available. Any failure reopens its GitHub issue (#15/#34, #30, #31, #32, #19, #20, #33, #42, #43 respectively).
