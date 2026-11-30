# SilverNotes — production readiness plan

Opened Fri Nov 27, 2026 at Femi's word: get SilverNotes to a
production-level working version with little to no bugs, on a
develop-branch workflow. The honest headline: the app is
feature-complete for a 1.0 and CI-gated by 70 automated tests. Its
first complete on-device verification round ran Nov 28, 2026 and
surfaced five real failures — fixed in v0.7.4 — and the confirming
re-test is still owed; that re-test, and the distribution gates
around it, is most of what "production" takes now.

## Branch workflow (from Nov 27, 2026)

- `main` is release-only: it always matches the latest published
  release.
- `develop` is the integration branch. New work lands through
  short-lived feature branches + PRs into `develop`.
- Releases are cut `develop` → `main` through the existing
  pipeline: CI test suite green, inner-zip verified (app at root,
  bundle version, sha256 recorded), GitHub release marked Latest.
- The self-updater reads GitHub releases, so `main`/releases stay
  the single distribution channel.

## Status — Nov 29, 2026

- **Verification round 1: complete.** The milestone capture ran
  Nov 28, 2026 on v0.7.3 (Guided Video Recording session 1); five
  failures were confirmed on camera and fixed in v0.7.4, followed
  by the v0.7.5/v0.7.6 header rounds. GitHub issues #15–#21 were
  filed Nov 28, auto-closed by the release merges in error, and
  **reopened Nov 29** — they stay open until the Part 5 re-test
  (Guided Video Recording session 4) passes on-device.
- **Full audit + hardening round: done.** A full audit
  (AUDIT-2026-11-29.md) covered code, tests, docs and repo state;
  v0.7.7 shipped its fixes — the updater trust chain (digest
  mandatory, bundle verified before swap, backup kept until first
  launch), save failures surfaced instead of swallowed, and
  data-safety tests for the store's quarantine/restore path and
  the updater. Suite: 70 tests.
- **Remaining gates:** the Part 5 re-test (item 1's confirmation),
  visual grading (item 2), the fresh-user pass (item 4), Developer
  ID signing + notarization (item 6), and trademark clearance
  (item 7) — then v1.0.0 (item 8).

## The list, in order

### A. Verification — the core of "little to no bugs"
1. [x] **Milestone capture round** — DONE Nov 28, 2026 (on
   v0.7.3, Guided Video Recording session 1; CAPTURE-SCRIPT.md):
   five failures confirmed on camera (keyboard input, wheel
   scroll, Esc close, Folders bottom bar, Aa popover), fixed in
   v0.7.4; GitHub issues #15–#21 filed Nov 28, auto-closed by the
   release merges in error, reopened Nov 29 — they stay open
   until the **Part 5 re-test** (CAPTURE-SCRIPT.md Part 5;
   Guided Video Recording session 4, on v0.7.6) passes on-device.
   That re-test is the live item now.
2. [ ] **Visual grading** against VISUAL-AUDIT-RUBRIC.md (109
   rows, Variation A) from the capture; produce the residual
   fix list, including the 8 capture-verify items left open by
   v0.6.0 (panel blur/shadow rendering, caption dot, dark-mode
   folder-row shadow, empty-state measure/button width, card
   dual shadow, checklist rhythm, gear-menu backdrop, toolbar
   background, sliver shadow). (Rubric updated Nov 29, 2026: the
   pill-header sections are marked superseded and the shipped
   native toolbar has its own spec, §1.2A, and grading rows,
   §3.1A — grade the header against those.)
3. [ ] **Fix release** for everything items 1–2 surface, each fix
   covered by a new automated test wherever the failure is logic
   (the population-suite pattern), so the suite grows teeth with
   every bug found. (Round 1's fix release was v0.7.4; anything
   the Part 5 re-test or the grading surfaces gets the same
   treatment.)
4. [ ] **Fresh-user pass**: true first launch on a clean account —
   seeding, welcome state, Gatekeeper first-open, empty states,
   self-update from the previous release. (A second user account
   on Femi's Mac covers most of this; a rented cloud Mac is the
   full clean-room version.)
5. [ ] **The unenumerated "few bugs"** Femi noted on the first
   working build (Nov 25) — collected during the capture round
   and item 3, not before.

### B. Distribution
6. [ ] **Developer ID signing + notarization** (ROADMAP item 15)
   — DECISION OWED (Femi): needs the paid Apple Developer
   enrolment. The same enrolment covers ClipKeep's identical
   item; one decision unlocks both. Until then every new user
   hits Gatekeeper's "Open Anyway" on first launch. The pipeline
   needs work too, not just the certificate: build-app.sh
   currently signs ad-hoc only — hardened runtime and an
   entitlements file are part of this item (audit §1.6).
7. [ ] **Trademark clearance + domain** (ROADMAP item 13) —
   proper clearance search before any branding spend; the
   Nov 24–25 check was explicitly not conclusive. Only
   silvernote.io looked available among domains checked.
8. [ ] **v1.0.0 production release**: the fix release (item 3)
   promoted — version bump, release notes, README + ROADMAP
   status refresh, App Roadmaps entry.

### C. Production polish (pre-1.0 if time, else 1.1)
9. [ ] VoiceOver audit (ROADMAP item 10).
10. [ ] Keyboard-navigation completion (item 7) and large-note
    performance (item 22).
11. [ ] Settings drawn toggle switches — open micro-decision
    from the v0.6.0 pass (native controls kept; the mockup
    draws switches). Femi's call.

### Explicitly NOT required for production 1.0
- CloudKit sync (V1.1 by decision — local-first is the product),
  iOS companion (V2), Markdown tables (V2), nested folders (V2),
  SQLite migration (the versioned JSON store is sound at this
  scale), tags (open question, item 20).
