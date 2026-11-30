# SilverNotes — Visual Audit Rubric (Variation A)

Grading rubric for a screenshot-based visual audit of the SilverNotes app
against its mockup. **Design baseline: Variation A** (the standard panel,
light + dark), decided Nov 26, 2026. Variation B (Compact) and C (Wide)
are density/width options, not rival designs — they are excluded here
except for a one-line note where a value is shared.

**Header supersession (Nov 29, 2026):** the mockup's floating header
pill was replaced in the app by a native toolbar in v0.7.6
(Nov 28, 2026, at Femi's direction — Variation B from the header
mockups page). Every pill-header passage below is marked SUPERSEDED
and kept for history; grade the header against §1.2A and §3.1A
instead. The rest of Variation A still stands as the baseline.

**Source:** `~/workspace/ts-spaces/silvernotes-mockup-designs-2/index.html`
(the mockup Space's single self-contained page: CSS in `<style>`, renders
in the body, token tables in the `#spec` section). Citations below use:

- **[CSS]** — the page's `<style>` block (component classes)
- **[Spec]** — the Spec section's token tables / scale prose
- **[Render]** — the Variation A hero / dark / states HTML markup
- **[Prose]** — captions and section text (no render)

**Units:** the mockup is CSS, so values are recorded in **px exactly as
written**. Assumption for grading: **1 px = 1 pt** at the panel's logical
size (the mockup's own Spec tables already state the same numbers in pt).
Where the Spec table and the CSS disagree, both are recorded and flagged
with ⚠ — grade against the CSS render value, and log the disagreement.

**Scene dressing (do not grade):** the macOS menu bar (26 px,
`rgba(246,246,248,0.72)`, blur 14 px) and the background app window in
each screen are environment, not SilverNotes UI.

---

## 1 · Design tokens — Variation A

### 1.1 Panel geometry & surface

| Token | Light | Dark | Source |
|---|---|---|---|
| Panel width | 34% of screen width, clamped 300 pt min / 560 pt max | same | [Prose] §var-a, [Spec] Geometry |
| Panel height | Menu bar → physical screen bottom (top offset 26 px in render) | same | [CSS] `.panel`, [Spec] |
| Panel position | Right edge, docked (`right: 0`) | same | [CSS] `.panel` |
| Panel background | `rgba(237,238,241,0.88)` = **#EDEEF1 @ 88%**, `backdrop-filter: blur(18px) saturate(1.3)` | `rgba(34,34,38,0.90)` = **#222226 @ 90%**, same blur | [CSS] `.panel` / `.screen.dark .panel`; [Spec] Colour |
| Panel left border | 1 px `rgba(60,60,70,0.18)` | 1 px `rgba(255,255,255,0.12)` | [CSS] `.panel` |
| Panel shadow | `-18px 0 44px rgba(15,20,35,0.22)` | `-18px 0 44px rgba(0,0,0,0.5)` | [CSS] `.panel` |
| Panel corner radius | 0 (square — panel runs to screen bottom, per build) | 0 | [CSS] `.panel` (no radius set) |

Shared with B/C: the 34% width, panel surface, blur and shadow are the
same tokens at every width step and density. [Spec]

### 1.2 Header pill & panel chrome

> **SUPERSEDED — Nov 28, 2026 (v0.7.6).** The floating pill below is
> the mockup's header and the app's header through v0.7.5; v0.7.6
> deleted it at Femi's direction in favour of a native toolbar. This
> table (including the panel-head padding row) is kept for history —
> do not grade the shipped header against it. The sync-line values
> carry over, but the line itself moved: it is now the toolbar's
> subline, inside the bar. Current spec: §1.2A; grading rows: §3.1A.

| Token | Light | Dark | Source |
|---|---|---|---|
| Panel head padding | 12 px sides/top, 8 px bottom | same | [CSS] `.panel-head` |
| Header pill radius | 999 px (full pill) | same | [CSS] `.header-pill`; [Spec] radii |
| Header pill background | `rgba(255,255,255,0.85)` | `rgba(58,58,64,0.9)` | [CSS] `.header-pill` |
| Header pill border | 1 px `rgba(60,60,70,0.10)` | 1 px `rgba(255,255,255,0.09)` | [CSS] `.header-pill` |
| Header pill shadow | `0 1px 4px rgba(20,22,30,0.07)` | (unchanged in CSS) | [CSS] `.header-pill` |
| Header pill padding | 6 px top/bottom, 12 px left, 8 px right; item gap 8 px | same | [CSS] `.header-pill` |
| Folder name text | 13 px, weight 700, primary text colour | same | [CSS] `.header-pill .fname` |
| Header icon buttons | 24 × 24 px, radius 50%, bg `rgba(120,120,135,0.14)`, icon 13 px | same | [CSS] `.header-pill .hbtn` |
| Sync/status line | 10.5 px, **#6E6E73**, padding 6 px top / 4 px sides; green dot 7 px **#34C759**, gap 5 px | 10.5 px, **#9A9AA3**, dot unchanged | [CSS] `.sync-dot` |
| Sync line text | "Local only — sync arrives in V1.1" | same | [Render] |

### 1.2A Header — native toolbar (current, v0.7.6)

The shipped header since v0.7.6 (Nov 28, 2026). There is no mockup
source for it — Femi picked Variation B from the header mockups page
(`silvernotes-header-variations`) over the design package's pill —
so values are cited **[App]** (`PanelContentController.swift`;
shipped log in ROADMAP.md, v0.7.5–v0.7.6). The bar is the v0.7.5 pill
view flattened: same controls, no pill.

| Token | Value | Source |
|---|---|---|
| Bar surface | The panel's own surface — flat, full-width; no fill, border or shadow of its own | [App] |
| Bar closure | 1 pt hairline (`SNTheme.hairline`) along the bar's bottom edge | [App] |
| Bar height | 54 pt in note views and at Folders home; 42 pt in Trash (no subline — the title drops to centre) | [App] |
| Title | View/folder name, 13 pt **semibold**, primary text | [App] |
| Subline — note views | The local-only caption, moved inside the bar under the title: 7 pt green dot (#34C759) + "Local only — sync arrives in V1.1", at the §1.2 sync-line values (10.5 pt, #6E6E73 / dark #9A9AA3) | [App]; §1.2 |
| Subline — Folders home | "N folders · flat list" (N = folder count); the bottom bar shows no count text in this view — the count lives in the subline | [App] |
| Subline — Trash | None | [App] |
| Icon buttons | Bare glyphs (SF Symbols, 13 pt semibold), **28 pt hit areas**; no background at rest | [App] |
| Button hover | Rounded-rect wash (radius 6, `SNTheme.hoverBackground`) under the glyph | [App] |
| Search open | The search button fills with the accent (#3F6EA5 / dark #7AA7D9) and a white glyph; title and subline hide and the search field flexes across the bar | [App] |
| Back-chevron slot | Always reserved (28 pt) — at Folders home the slot sits empty, so the title never shifts when the chevron appears or disappears | [App] |
| New-note glyph | Follows its job (`HeaderAction`): `folder.badge.plus` at Folders home · plus + a small menu chevron in note views · `trash` in Trash | [App] |

### 1.3 Note cards

| Token | Light | Dark | Source |
|---|---|---|---|
| Card background | **#FFFFFF** | **#2E2E33** | [CSS] `.note`; [Spec] Colour |
| Card radius | 12 px | 12 px | [CSS] `.note`; [Spec] radii (12 pt) |
| Card padding | CSS render: **11 px top, 13 px sides, 7 px bottom** ⚠ [Spec] table says "Card padding 12 pt" — grade against the CSS values | same | [CSS] `.note`; [Spec] Geometry |
| Card shadow | `0 1px 3px rgba(20,22,30,0.08), 0 4px 14px rgba(20,22,30,0.05)` | `0 1px 3px rgba(0,0,0,0.4)` | [CSS] `.note` |
| Card stack gap | 10 px between cards | same | [CSS] `.cards`; [Spec] (10 pt) |
| Cards container padding | 4 px top, 12 px sides, 12 px bottom | same | [CSS] `.cards` |
| Focused card ring | outline 2 px `rgba(63,110,165,0.55)`, offset 0 | same | [CSS] `.note.focused` |
| Note title (first line) | 13.5 px, line-height 1.3, margin-bottom 5 px. Weight: CSS **700** ⚠ [Spec] type table says "semibold" | same | [CSS] `.note h5`; [Spec] Type scale |
| Note body text | 12.5 px, line-height 1.5, **#333338**, margin-bottom 5 px | 12.5 px / 1.5, **#D7D7DD** | [CSS] `.note p` |
| Link colour (in body) | **#2C6FBB**, no underline | (no dark override in CSS) | [CSS] `.note a.lnk` |
| Text selection | bg `rgba(63,110,165,0.32)`, radius 2 px | same | [CSS] `.note .sel` |
| Inline code | ui-monospace 11 px, bg `rgba(120,120,135,0.16)`, padding 0 4 px, radius 4 px | same | [CSS] `.note code.ic` |

### 1.4 Highlight (marker), pinned, accent

| Token | Light | Dark | Source |
|---|---|---|---|
| Highlight (marker) band | `linear-gradient(transparent 55%, #FFE58A 55%, #FFE58A 96%, transparent 96%)` — i.e. colour covers the lower 55%→96% band of the line; padding 0 1 px; radius 2 px | same geometry, colour `rgba(255,204,0,0.5)` (**#FFCC00 @ 50%**) | [CSS] `.note .hl`; [Spec] Colour ("#FFE58A marker" / "#FFCC00 @ 50%") |
| Accent (steel) | **#3F6EA5** | **#7AA7D9** | [Spec] Colour; [CSS] `--accent` (page chrome) / component uses |
| Pinned (pin active) | **#B8860B** | (no dark override in CSS) | [CSS] `.note-foot .fbtn.on`; [Spec] Colour |
| Task done green | **#34C759** | same | [Spec] Colour; [CSS] `.task.done .box`, `.progress i` |

### 1.5 Text colour ramp (panel)

| Ramp step | Light | Dark | Used for | Source |
|---|---|---|---|---|
| Primary | **#1D1D1F** | **#F2F2F5** | Card titles, folder name, body headings | [Spec] Colour; [CSS] `.screen` color |
| Body | **#333338** | **#D7D7DD** | Card body text, checklist rows | [CSS] `.note p`, `.task` |
| Secondary | **#6E6E73** | **#9A9AA3** | Bottom-bar text, sync line, empty-state body | [Spec] Colour; [CSS] `.panel-bottom`, `.sync-dot`, `.emptybox span` |
| Tertiary / captions | **#8E8E96** (counts, progress label, file meta, menu shortcuts/labels) and **#7A7A83** (card footer) | **#8E8E96** (counts/labels — no dark override) and **#9D9DA7** (card footer) | See "Used for" | [CSS] `.fc2`, `.progress-label`, `.filemeta .fs`, `.gearmenu .sc/.mlabel`, `.note-foot` |

Note: the Spec's Colour tables name only primary + secondary. The
tertiary step is taken from component CSS as used above — there is no
single "tertiary" token in the mockup.

### 1.6 Card footer (per-note)

| Token | Value | Source |
|---|---|---|
| Footer top gap / divider | margin-top 7 px; border-top 1 px `rgba(120,120,135,0.16)` (dark `rgba(255,255,255,0.1)`); padding-top 5 px | [CSS] `.note-foot` |
| Footer text colour / size | **#7A7A83** (dark **#9D9DA7**), 10.5 px | [CSS] `.note-foot` |
| Footer order | Aa · pin · gear · timestamp (centred, flex) · share · trash | [Render] all cards |
| Footer buttons | 23 × 23 px, radius 6 px, icon 13.5 px, hover bg `rgba(120,120,135,0.15)`, inter-button gap 2 px | [CSS] `.note-foot .fbtn` |
| Aa button | Serif (ui-serif/Georgia), 11 px, weight 700, 23 px wide, centred | [CSS] `.note-foot .aa` |
| Timestamp | Centred, single line, format "Today · 9:12 AM" / "Yesterday · 6:47 PM" / "Mon · 2:15 PM" | [Render] |

### 1.7 Checklist block

| Token | Value | Source |
|---|---|---|
| Row | 12.5 px, colour #333338 (dark #D7D7DD), padding 2.5 px 0, gap 8 px, top-aligned | [CSS] `.task` |
| Tick box | 15 × 15 px, radius 50%, border 1.5 px **#B9B9C2**, margin-top 1 px | [CSS] `.task .box` |
| Tick box — done | bg + border **#34C759**, white ✓ glyph 9 px weight 800 | [CSS] `.task.done .box` |
| Done row text | **#8E8E96**, line-through | [CSS] `.task.done` |
| Progress bar | height 5 px, radius 3 px, track `rgba(120,120,135,0.2)`, fill **#34C759**, margin 7 px top / 3 px bottom | [CSS] `.progress` |
| Progress label | 10.5 px, **#8E8E96**, format "3 of 5 done" | [CSS] `.progress-label`; [Render] |

### 1.8 File preview card

| Token | Value | Source |
|---|---|---|
| Layout | Thumbnail left, meta right, gap 10 px | [CSS] `.fileprev` |
| Thumbnail | 74 px wide, min-height 62 px, radius 7 px, border 1 px `rgba(60,60,70,0.12)` | [CSS] `.filethumb`; [Spec] radii (7–8 pt) |
| File name | 12.5 px, weight 700, single line, ellipsis truncation | [CSS] `.filemeta .fn` |
| File meta line | 11 px, **#8E8E96**, margin-top 2 px ("JPEG image · 3.8 MB · dropped in from Finder") | [CSS] `.filemeta .fs`; [Render] |
| Quick Look link | 11 px, **#2C6FBB**, margin-top 5 px, text "Open in Quick Look" | [CSS] `.filemeta .flink` |
| Caption under card | Body text style, margin-top 7 px | [Render] |

### 1.9 Note colours (card backgrounds)

| Colour | Light | Dark | Source |
|---|---|---|---|
| Default | #FFFFFF | #2E2E33 | [Spec] Colour |
| Yellow | #FFE9A8 | **#3D3A28** | [Spec] Colour (dark yellow listed) |
| Red ("Pink" in app storage) | #FFC9C2 | — not specified — | [Spec] Colour |
| Green | #CDEAC0 | — not specified — | [Spec] Colour |
| Blue | #BCD7F5 | — not specified — | [Spec] Colour |
| Purple | #E3CDF5 | — not specified — | [Spec] Colour |

⚠ Render discrepancy: the hero's coloured card uses an inline background
of **#FFF7D6** (light), which matches none of the six swatch values —
log it; grade card colours against the swatch table above. The dark
hero's coloured card uses #3D3A28, matching the spec's dark yellow.

### 1.10 Colour swatches (gear menu & in-card row)

| Token | Value | Source |
|---|---|---|
| Swatch size | 22 × 22 px in-card; 19 × 19 px inside gear menu | [CSS] `.sw`, `.gearmenu .sw` |
| Swatch shape / border | radius 50%, border 1 px `rgba(60,60,70,0.15)` | [CSS] `.sw` |
| Swatch row | gap 6 px, wraps; in-card margin 4 px top / 2 px bottom; in-menu padding 2 px 8 px 6 px | [CSS] `.swrow`, `.gearmenu .swrow` |
| Selected ring | outline ring at inset −4 px, 2 px solid **#3F6EA5**, radius 50% | [CSS] `.sw.sel::after` |
| Palette (order) | #FFFFFF, #FFE9A8, #FFC9C2, #CDEAC0, #BCD7F5, #E3CDF5 (6 colours) | [Render] gear menu |

### 1.11 Gear menu

| Token | Light | Dark | Source |
|---|---|---|---|
| Menu width | 218 px | same | [CSS] `.gearmenu` |
| Menu radius | 10 px | same | [CSS] `.gearmenu`; [Spec] radii |
| Menu background | `rgba(250,250,252,0.96)`, blur 16 px | `rgba(44,44,50,0.97)` | [CSS] `.gearmenu` |
| Menu border | 1 px `rgba(60,60,70,0.14)` | 1 px `rgba(255,255,255,0.12)` | [CSS] `.gearmenu` |
| Menu shadow | `0 14px 40px rgba(15,20,35,0.28)` | (unchanged in CSS) | [CSS] `.gearmenu` |
| Menu padding | 5 px | same | [CSS] `.gearmenu` |
| Menu text | 12.5 px, **#26262B** | 12.5 px, **#EEEEF2** | [CSS] `.gearmenu` |
| Item row | padding 5 px 8 px, radius 6 px, gap 8 px; hover bg `rgba(63,110,165,0.14)` | same | [CSS] `.gearmenu .mi` |
| Shortcut text | right-aligned, 11.5 px, **#8E8E96** | same | [CSS] `.gearmenu .mi .sc` |
| Check mark slot | 14 px wide, **#3F6EA5**, weight 800 | same | [CSS] `.gearmenu .mi .chk` |
| Separator | 1 px `rgba(120,120,135,0.22)`, margin 5 px 8 px | same | [CSS] `.gearmenu .sep` |
| Section label | 10.5 px, weight 700, uppercase, letter-spacing 0.06em, **#8E8E96**, padding 4 px 8 px 2 px ("Colour", "Mode") | same | [CSS] `.gearmenu .mlabel` |
| Menu contents (order) | Pin (⌥⌘P) · Fold (⌥⌘⏎) · — · COLOUR swatches · — · MODE: Standard ✓ (⌥⌘1), Plain Text (⌥⌘2), Code (⌥⌘3) | same | [Render] hero |
| Menu position (hero) | Anchored to the card: top 64 px, right 10 px within the card | — | [Render] hero inline style |

### 1.12 Panel bottom bar

| Token | Light | Dark | Source |
|---|---|---|---|
| Bar padding | 7 px vertical, 14 px sides | same | [CSS] `.panel-bottom` |
| Bar top border | 1 px `rgba(120,120,135,0.2)` | 1 px `rgba(255,255,255,0.1)` | [CSS] `.panel-bottom` |
| Bar text | 11 px, **#6E6E73**; count left ("4 notes"), buttons right, gap 6 px | 11 px, **#9A9AA3** | [CSS] `.panel-bottom` |
| Bar buttons | 24 × 24 px, radius 6 px, icon 14 px (fold/unfold-all chevron, overflow dots) | same | [CSS] `.panel-bottom .bbtn` |
| Folder-home variant | Count text "5 folders · flat list"; single gear button at right | not rendered | [Render] folder list |

### 1.13 Folder rows (folder home, Standard width)

| Token | Value | Source |
|---|---|---|
| Row background / radius | #FFFFFF, radius 10 px | [CSS] `.frow` |
| Row padding / margins | padding 10 px 14 px; margin 0 10 px, 7 px bottom | [CSS] `.frow` |
| Row shadow | `0 1px 3px rgba(20,22,30,0.06)` | [CSS] `.frow` |
| Icon tile | 30 × 30 px, radius 8 px, bg `rgba(63,110,165,0.13)`, icon colour **#3F6EA5**, icon 16 px | [CSS] `.frow .fic2` |
| Row gap | 10 px between tile, name, count, chevron | [CSS] `.frow` |
| Folder name | weight 600, 12.5 px (frame base size) — [Spec] type table: 13 pt · medium ⚠ | [CSS] `.panelmock`, `.frow .fn2`; [Spec] |
| Count | 11 px, **#8E8E96**, right-aligned before chevron ("23", "2 · kept 30 days" for Trash) | [CSS] `.frow .fc2`; [Render] |
| Chevron | colour **#B9B9C2**, 14 px | [CSS] `.frow .chev`; [Render] |
| Row order | All Notes · Pinned · folders (flat) · Trash last | [Render] |
| Dark variant | — not rendered in the mockup — | gap |

### 1.14 Open Bar (collapsed sliver)

| Token | Light | Dark | Source |
|---|---|---|---|
| Size | 22 × 118 px, vertically centred on the right edge | same | [CSS] `.openbar`; [Spec] Geometry (22 × 118 pt) |
| Radius | 10 px on the left corners, 0 on the right (10px 0 0 10px) | same | [CSS] `.openbar` |
| Background | `rgba(240,240,244,0.75)`, blur 10 px | `rgba(40,40,46,0.8)` | [CSS] `.openbar` |
| Border | 1 px `rgba(60,60,70,0.2)`, no right border | 1 px `rgba(255,255,255,0.14)` | [CSS] `.openbar` |
| Shadow | `-6px 0 18px rgba(15,20,35,0.2)` | (unchanged) | [CSS] `.openbar` |
| Chevron colour / size | **#55565E**, 13 px, pointing left (open direction) | **#C9C9D1** | [CSS] `.openbar` |

### 1.15 Floating formatting toolbar

| Token | Value | Source |
|---|---|---|
| Bar background | `rgba(38,38,44,0.96)` — dark in both appearances | [CSS] `.fmtbar` |
| Bar radius / padding | 9 px; padding 4 px 6 px; item gap 1 px | [CSS] `.fmtbar`; [Spec] radii |
| Bar shadow | `0 10px 28px rgba(10,12,20,0.4)` | [CSS] `.fmtbar` |
| Bar text / icons | **#F2F2F5**, 12 px | [CSS] `.fmtbar` |
| Buttons | min-width 25 px, height 25 px, padding 0 4 px, radius 5 px, icon 13 px; hover bg `rgba(255,255,255,0.16)` | [CSS] `.fmtbar .fb` |
| Separator | 1 × 16 px, `rgba(255,255,255,0.22)`, margin 0 3 px | [CSS] `.fmtbar .fsep` |
| Contents (order) | B · I · U · S · │ · Highlight (H chip) · Link · Checklist | [Render] state 4 |
| Highlight chip | bg **#FFD60A**, text **#26262B**, radius 3 px, padding 0 3 px, weight 700, letter "H" | [Render] state 4 inline style |
| Position | Floats above the text selection (render: right 6%, top 31% of screen) | [Render] state 4 |

### 1.16 Empty state

| Token | Value | Source |
|---|---|---|
| Icon tile | 54 × 54 px, radius 16 px, bg `rgba(120,120,135,0.13)`, icon 26 px colour **#8E8E96**, margin-bottom 4 px | [CSS] `.emptybox .eic` |
| Headline | 14 px, bold, format "Nothing in Recipes yet" | [CSS] `.emptybox b`; [Render] |
| Body text | 12 px, **#6E6E73**, max-width 24ch, centred | [CSS] `.emptybox span` |
| Button | bg **#3F6EA5**, white text, 12.5 px weight 600, radius 8 px, padding 7 px 14 px, margin-top 8 px, label "New Note" | [CSS] `.emptybox .ebtn` |
| Layout | Centred column, gap 6 px, container padding 20 px | [CSS] `.emptybox` |
| Bottom bar (empty) | "0 notes" + overflow-dots button only (no fold-all) | [Render] |
| Dark variant | — not rendered in the mockup — | gap |

### 1.17 Settings window (General pane rendered)

| Token | Value | Source |
|---|---|---|
| Window | bg **#F5F5F7**, radius 12 px, border 1 px `rgba(60,60,70,0.16)`, shadow `0 10px 28px rgba(20,22,30,0.12)`, base font 12 px | [CSS] `.settingswin` |
| Sidebar | width 38%, bg **#ECECF1**, border-right 1 px **#DDDDE3**, padding 10 px 8 px | [CSS] `.settingswin .sside` |
| Traffic lights | 10 px circles (#FF5F57 / #FEBC2E / #28C840), gap 5 px, margin-bottom 12 px | [CSS] `.settingswin .stb`, `.tl` |
| Sidebar rows | padding 5 px 7 px, radius 6 px, weight 500, gap 7 px, icon 13 px; order: General, Appearance, Editor, Backups, Shortcuts | [CSS] `.srow`; [Render] |
| Sidebar row — selected | bg **#3F6EA5**, white text | [CSS] `.srow.sel` |
| Content pane | padding 14 px; pane title 14 px, margin-bottom 10 px | [CSS] `.settingswin .smain` |
| Setting rows | padding 7 px 0, border-bottom 1 px **#E4E4EA** (last row none); label flexes, control right | [CSS] `.setline` |
| Setting sub-label | 10.5 px, **#8E8E96**, block under label | [CSS] `.setline .sl small` |
| Toggle | 34 × 20 px, radius 999 px, off bg **#D4D4DA**; knob 16 px white at 2 px, shadow `0 1px 3px rgba(0,0,0,0.25)`; on bg **#34C759**, knob at left 16 px | [CSS] `.toggle` |
| Segmented control | bg **#E4E4EA**, radius 7 px, padding 2 px; segment padding 3 px 9 px, radius 5 px, 11 px weight 600; selected bg #FFFFFF, shadow `0 1px 3px rgba(0,0,0,0.18)` | [CSS] `.seg` |
| Dark variant | — not rendered in the mockup — | gap |

### 1.18 Type scale (summary, from [Spec] Type scale + CSS)

| Role | Size | Weight | Line height | Colour (light / dark) |
|---|---|---|---|---|
| Note title (first line) | 13.5 pt | semibold [Spec] / 700 [CSS] ⚠ | 1.3 | #1D1D1F / #F2F2F5 |
| Note body | 12.5–13 pt | regular | 1.5 | #333338 / #D7D7DD |
| Header pill folder name — SUPERSEDED Nov 28, 2026 (v0.7.6); the toolbar title is 13 pt semibold, §1.2A | 13 pt | bold (700) | — | primary |
| Folder rows | 13 pt | medium [Spec] / 600 [CSS] ⚠ | — | primary; count #8E8E96 |
| Card footer + timestamps | 10.5–11 pt | regular (Aa: 700 serif) | — | #7A7A83 / #9D9DA7 |
| Bottom bar | 11 pt | regular | — | #6E6E73 / #9A9AA3 |
| Sync line | 10.5 pt | regular | — | #6E6E73 / #9A9AA3 |
| Gear menu items | 12.5 pt | regular | — | #26262B / #EEEEF2 |
| Menu section labels | 10.5 pt | 700, uppercase, +0.06em | — | #8E8E96 |
| Checklist rows | 12.5 pt | regular | — | #333338 / #D7D7DD |
| Progress label | 10.5 pt | regular | — | #8E8E96 |
| File name / meta | 12.5 pt / 11 pt | 700 / regular | — | primary / #8E8E96 |
| Code (Code mode) | 12 pt SF Mono | regular | — | — |
| Font family (UI + notes) | -apple-system / SF Pro Text | — | — | — |

### 1.19 Spacing scale (summary)

- Base grid 4 pt. Scale: 4 · 8 · 12 · 16 · 20 · 24 · 32. [Spec]
- In-card rhythm: 12 pt padding, 8 pt between blocks, 4 pt within a
  block. [Spec] (CSS card padding is 11/13/7 px — see §1.3 ⚠.)
- Panel side padding 12 pt; card stack gap 10 pt. [Spec]
- Radii: card 12 · header pill 999 (SUPERSEDED Nov 28, 2026 — v0.7.6;
  the shipped toolbar has no pill, §1.2A) · Open Bar pill 999 (Open Bar renders
  10 px on its free corners) · gear menu 10 · formatting toolbar 9 ·
  file thumbnail / folder rows 7–8 (folder rows render at 10) ·
  footer buttons 6 · swatches 50%. [Spec] + [CSS]

### 1.20 Motion (for reference — not screenshot-gradeable)

Panel slide 280 ms `cubic-bezier(0.32, 0.72, 0, 1)`; fold/unfold 200 ms
ease-in-out; gear menu/popovers 140 ms scale 0.97→1 + fade; formatting
toolbar 120 ms fade + 2 pt rise; Reduce Motion → 120 ms crossfades.
[Spec] Motion.


---

## 2 · Per-state inventory — Variation A

States are listed in audit order. "Rendered" = the mockup draws it;
"prose only" = described in text but not drawn; "not in mockup" = no
render and no spec (see §4 gaps). Mini states (A3–A7) are drawn at
reduced scale in the mockup — grade their full-size equivalents against
the §1 tokens, not against the mini pixel sizes.

### A1 · Notes list — light (hero) [Rendered]

Full-screen scene; panel open at right. Elements top → bottom:

1. Header pill — SUPERSEDED Nov 28, 2026 (v0.7.6; the shipped app
   shows the native toolbar here, §1.2A): back chevron button
   (24 px circle) · folder name "Personal" (13 px/700) · search
   button · new-note (+) button.
2. Sync line under the pill — SUPERSEDED in placement Nov 28, 2026
   (the caption is now the toolbar's subline, inside the bar,
   §1.2A): green dot + "Local only — sync arrives in V1.1"
   (10.5 px, #6E6E73).
3. Card stack (gap 10 px, side padding 12 px) with four card types:
   - **Text card (focused, gear menu open):** title 13.5 px/700; body
     12.5 px/1.5 #333338 with bold span, marker highlight band
     (#FFE58A, lower band), and inline text; focus ring 2 px
     rgba(63,110,165,0.55); footer (Aa · pin-active #B8860B · gear ·
     "Today · 9:12 AM" · share · trash); gear menu open over the card
     (see A11).
   - **Checklist card:** title; 5 task rows (3 done: green filled round
     tick, struck grey text; 2 open: empty 1.5 px #B9B9C2 circle);
     progress bar 60% + "3 of 5 done"; footer ("Today · 8:03 AM").
   - **File card:** 74 px thumbnail + name/meta/Quick Look link;
     caption line under; footer ("Yesterday · 6:47 PM").
   - **Coloured card:** yellow-tinted card (inline #FFF7D6 ⚠ vs swatch
     #FFE9A8 — §1.9); title; body; in-card swatch row (6 swatches,
     22 px, third selected with accent ring); footer ("Mon · 2:15 PM").
4. Bottom bar: "4 notes" left; fold/unfold-all (chevron-up) and
   overflow (dots) buttons right.

### A2 · Notes list — dark [Rendered]

Same structure as A1 with dark tokens: panel #222226 @ 90%, cards
#2E2E33, primary text #F2F2F5, body #D7D7DD, highlight band
rgba(255,204,0,0.5), header pill rgba(58,58,64,0.9) (superseded in the
app Nov 28, 2026 — v0.7.6 native toolbar, §1.2A), footer #9D9DA7 with
divider rgba(255,255,255,0.1), bottom bar #9A9AA3. Three cards: focused
text card (with inline code chip + highlight), checklist card (2 of 4,
50% bar), coloured card in dark yellow #3D3A28. Bottom bar "3 notes".
Folder shown: "Dev Log". No gear menu open in this render (menu dark
tokens are in §1.11 from CSS).

### A3 · Collapsed sliver / Open Bar [Rendered — mini]

Panel closed. Only the Open Bar at the right edge: 22 × 118 px,
mid-height, radius 10 px left corners, rgba(240,240,244,0.75) + blur,
left-pointing chevron 13 px #55565E. Prose adds: a 1–2 pt Hot Side strip
behind it with ~200 ms dwell (not visible — not gradeable from a
screenshot).

### A4 · Slide-in, mid-animation [Rendered — mini]

Panel caught at translateX(46%) (≈55% per prose) sliding left into its
resting frame; dashed ghost outline (2 px dashed rgba(38,38,44,0.4),
panel-tinted rgba(237,238,241,0.25) fill) marks the resting frame.
Content fully laid out during the move (header pill — in the shipped
app, the v0.7.6 toolbar, §1.2A — + 2 cards visible,
no shadow mid-flight in the render). Timing: 280 ms
cubic-bezier(0.32, 0.72, 0, 1) [Spec]. Gradeable from video, not a still.

### A5 · Folded note [Rendered — mini]

Folded card shows title line + footer only — body hidden, footer never
disappears. In the render the folded card's footer drops its top divider
(margin-top 2 px, border-top none) and its right side shows an unfold
chevron (chevron-down) in place of share/trash. An unfolded card below
it shows the normal footer. Fold affordances (gear menu, ⌥⌘⏎,
footer-strip double-click) are prose.

### A6 · Selection + formatting toolbar [Rendered — mini]

A focused card with a text selection (bg rgba(63,110,165,0.32)); the
floating toolbar floats above the selection: dark bar
rgba(38,38,44,0.96), radius 9 px, buttons B I U S, separator, Highlight
chip (H on #FFD60A), Link, Checklist. Card footer present below.

### A7 · Drag-in auto-reveal [Rendered — mini]

Finder window at left with a file being dragged (drag chip
"trail-map.pdf": white 0.95 bg, border #B9C8DC, radius 8 px, padding
5 px 9 px, 10 px/600 text, rotated −2°, shadow
0 10px 22px rgba(15,20,35,0.35) — the chip is the drag image, scene
dressing); panel part-revealed at translateX(58%) with a drop-target
card: 2 px dashed border rgba(63,110,165,0.55), bg
rgba(255,255,255,0.6), centred text "Drop to add as a file card"
(#3F6EA5, weight 600). Prose: ~12 pt edge zone, ~250 ms dwell.

### A8 · Folder home (folder list) [Rendered — light only]

Panel-width frame (not full screen). Elements:

1. Header pill — SUPERSEDED Nov 28, 2026 (v0.7.6; the shipped app
   shows the toolbar titled "Folders" with the "N folders · flat
   list" subline and the back slot reserved but empty, §1.2A):
   folder name "Folders" (no back chevron — this is home), search
   button, new-note button.
2. Folder rows (white, radius 10 px, margin 0 10 px / 7 px bottom):
   All Notes (grid icon, 23) · Pinned (pin icon, 3) · Personal (4) ·
   Dev Log (3) · Writing (6) · Home (5) · Trash (trash icon,
   "2 · kept 30 days"). Each: 30 px icon tile (accent tint), name
   (600), count (11 px #8E8E96), chevron #B9B9C2.
3. Bottom bar: "5 folders · flat list" + gear button (opens Settings).

No dark render of this state exists in the mockup.

### A9 · Empty folder [Rendered — light only]

Header pill (SUPERSEDED Nov 28, 2026 — v0.7.6 native toolbar, §1.2A)
with back chevron, folder name "Recipes", new-note button (no search
button in this render). Centred empty state: 54 px folder
icon tile, headline "Nothing in Recipes yet" (14 px bold), body "Drop a
file here, drag text in from any app, or start typing — the first note
is one keystroke away." (12 px #6E6E73, ≤24ch), accent "New Note"
button. Bottom bar: "0 notes" + overflow dots only. No dark render.

### A10 · First-run welcome state [Prose only]

"The same component serves the first-run state, with the folder name
swapped for a welcome line." [Prose, §folders] No render, no welcome
wording specified. Grade A9's layout; the headline text itself has no
mockup value.

### A11 · Gear menu (open) [Rendered — within A1; dark from CSS]

218 px menu over the first card (top 64 px, right 10 px of the card).
Order: Pin (⌥⌘P) · Fold (⌥⌘⏎) · separator · "COLOUR" label · swatch
row (6 × 19 px, first/white selected) · separator · "MODE" label ·
Standard ✓ (⌥⌘1) · Plain Text (⌥⌘2) · Code (⌥⌘3). Tokens in §1.11.
Dark menu values exist in CSS (§1.11) but no dark render shows it open.

### A12 · Settings — General pane [Rendered — light only]

Standalone settings window (not the panel): sidebar (General selected
in accent, Appearance, Editor, Backups, Shortcuts) + General pane:
"Launch at login" toggle on (+ sub-label) · "Hot Side trigger" toggle
on (+ sub-label) · "Panel side" segmented Right/Left (Right selected) ·
"Panel width" segmented Standard/Wide (Standard selected) · "Pin panel
open" toggle off (+ sub-label, last row, no divider). Tokens in §1.17.
The other four panes are **prose only** (named in the sidebar and the
component inventory; no renders, no control-level spec). No dark render.

### A13 · Aa popover [Not in mockup]

The Aa footer button exists in every card footer, but the mockup has
**no render and no spec** for the popover it opens. Nothing to grade
against — see §4.

### A14 · Search active [Not in mockup]

The header pill (the native toolbar in the shipped app since
v0.7.6, Nov 28, 2026 — §1.2A) has a search button, but there is no
render of an active/expanded search field, results list, or
highlight state in Variation A. (A keyboard-first Global Search window is listed as a
**V1.1** component in prose only.) Nothing to grade against — see §4.

### A15 · Trash view [Prose only]

Trash is a folder-home row (A8) with "2 · kept 30 days"; the register
decision adds restore + empty-manually and "permanent delete confirms"
[Prose, §decisions]. No render of the Trash note list or its card
actions exists in the mockup.


---

## 3 · Grading checklist

Fill in during the audit. **Mockup value** is the target from §1 (px =
pt, §0). **Measure** says where in the app screenshot to sample or pace
off. Record the sampled/measured actual in the last column whenever a
row fails — the fix pass works from those numbers.

### 3.1 Notes list — light (A1)

| ID | Property | Mockup value | Where / how to measure | ✓/✗ | Actual / notes |
|---|---|---|---|---|---|
| L-01 | Panel width | 34% of screen width (300–560 pt clamp) | Panel width ÷ full screenshot width | | |
| L-02 | Panel extent | Menu bar → screen bottom, flush right, no gap | Panel's right & bottom edges vs screenshot edges | | |
| L-03 | Panel surface | #EDEEF1 @ 88%, blurred content behind | Sample panel area between cards; check desktop shows through blurred | | |
| L-04 | Panel left border | 1 px rgba(60,60,70,0.18) | Zoom panel's left edge | | |
| L-05 | Panel shadow | −18 px / 44 px blur, rgba(15,20,35,0.22) | Shadow gradient left of panel over the app behind | | |
| L-06 | Header pill shape/bg — SUPERSEDED Nov 28, 2026 (v0.7.6); grade §3.1A instead | Full pill (999), rgba(255,255,255,0.85), 1 px border rgba(60,60,70,0.10) | Sample pill fill away from text; inspect corners | | |
| L-07 | Header pill contents — SUPERSEDED Nov 28, 2026 (v0.7.6); grade §3.1A instead | Back chevron · folder name · search · + , in that order | Pill, left → right | | |
| L-08 | Folder name style — SUPERSEDED Nov 28, 2026 (v0.7.6); grade §3.1A instead | 13 px, weight 700, #1D1D1F | Compare against body text weight/size in same shot | | |
| L-09 | Header buttons — SUPERSEDED Nov 28, 2026 (v0.7.6); grade §3.1A instead | 24 × 24 px circles, bg rgba(120,120,135,0.14), icons 13 px | Measure a button; sample its fill | | |
| L-10 | Sync line — SUPERSEDED in placement Nov 28, 2026 (v0.7.6; now the toolbar subline — grade TB-04 in §3.1A) | 7 px dot #34C759 + "Local only — sync arrives in V1.1", 10.5 px #6E6E73 | Directly under the pill | | |
| L-11 | Card stack spacing | 12 px side padding, 10 px between cards | Card edge → panel edge; card bottom → next card top | | |
| L-12 | Card surface | #FFFFFF, radius 12 px | Sample card fill; inspect a corner | | |
| L-13 | Card padding | 11 px top, 13 px sides, 7 px bottom ⚠ (Spec says 12) | Title → card top; body → card left; footer → card bottom | | |
| L-14 | Card shadow | 0 1/3 rgba(20,22,30,0.08) + 0 4/14 rgba(20,22,30,0.05) | Card edge over panel surface | | |
| L-15 | Card title | 13.5 px, weight 700, lh 1.3, #1D1D1F | First line of a text card | | |
| L-16 | Card body | 12.5 px, lh 1.5, #333338 | Body paragraph of a text card | | |
| L-17 | Focused card ring | 2 px outline rgba(63,110,165,0.55) | The card being edited | | |
| L-18 | Footer divider | 1 px rgba(120,120,135,0.16), 7 px above, 5 px below | Zoom a card footer | | |
| L-19 | Footer order | Aa · pin · gear · timestamp · share · trash | Any card footer, left → right | | |
| L-20 | Footer buttons | 23 × 23 px, radius 6 px, icons 13.5 px; Aa serif 11 px/700 | Measure the pin button; read the Aa glyph style | | |
| L-21 | Timestamp | Centred, 10.5 px, #7A7A83, "Today · 9:12 AM" format | Middle of a card footer | | |
| L-22 | Pinned colour | Pin icon #B8860B when pinned | Footer of a pinned note | | |
| L-23 | Highlight band | #FFE58A covering lower band (55%→96% of line), radius 2 px | A `::highlighted::` phrase in a card | | |
| L-24 | Link style | #2C6FBB, no underline | A link inside a card body | | |
| L-25 | Bottom bar | Top border 1 px rgba(120,120,135,0.2); "4 notes" 11 px #6E6E73 left; two 24 px buttons right | Panel's bottom strip | | |

### 3.1A Header — native toolbar (current, v0.7.6)

Added Nov 29, 2026. These rows grade the shipped header against
§1.2A and replace the superseded pill rows (L-06–L-10, D-06, D-12,
H-01, E-06). Values are the app's, from the v0.7.5/v0.7.6 shipped
log — there is no mockup render of the toolbar.

| ID | Property | Shipped value | Where / how to measure | ✓/✗ | Actual / notes |
|---|---|---|---|---|---|
| TB-01 | Bar surface | Panel surface itself — no fill, border or shadow; 1 pt hairline along the bottom edge | Sample the bar between title and buttons; zoom the bar's bottom edge | | |
| TB-02 | Bar height | 54 pt in note views and at Folders home; 42 pt in Trash | Measure the bar top → hairline in each view | | |
| TB-03 | Title | View/folder name, 13 pt semibold, primary text | Compare against body text weight/size in same shot | | |
| TB-04 | Subline — note views | Green dot + "Local only — sync arrives in V1.1" (10.5 pt, #6E6E73 / dark #9A9AA3), inside the bar under the title | Directly under the title | | |
| TB-05 | Subline — Folders home | "N folders · flat list" (N = folder count); bottom bar shows no count text in this view | Under the "Folders" title; check the bottom bar is count-free | | |
| TB-06 | Subline — Trash | None; the title sits centred in the slim (42 pt) bar | Trash view header | | |
| TB-07 | Buttons at rest | Bare glyphs, no visible background; 28 pt hit areas | Header buttons at rest; hover target extents | | |
| TB-08 | Button hover | Rounded-rect wash (radius 6) under the glyph | Hover each header button (shot pair) | | |
| TB-09 | Search open | Search button accent-filled with a white glyph; title + subline hidden; field flexes across the bar | Open search in a note view | | |
| TB-10 | Back slot | 28 pt slot reserved at Folders home (empty); title position identical with and without the chevron | Compare title x-position, Folders home vs a folder view | | |

### 3.2 Notes list — dark (A2)

| ID | Property | Mockup value | Where / how to measure | ✓/✗ | Actual / notes |
|---|---|---|---|---|---|
| D-01 | Panel surface | #222226 @ 90% + blur | Sample panel between cards (dark mode shot) | | |
| D-02 | Card surface | #2E2E33 | Sample a card fill | | |
| D-03 | Primary text | #F2F2F5 | Card title | | |
| D-04 | Body text | #D7D7DD | Card body paragraph | | |
| D-05 | Highlight band | rgba(255,204,0,0.5), same lower-band geometry | A highlighted phrase | | |
| D-06 | Header pill — SUPERSEDED Nov 28, 2026 (v0.7.6); grade §3.1A instead | rgba(58,58,64,0.9), border rgba(255,255,255,0.09) | Sample pill fill | | |
| D-07 | Card footer | Text #9D9DA7, divider rgba(255,255,255,0.1) | Zoom a card footer | | |
| D-08 | Bottom bar | Text #9A9AA3, border rgba(255,255,255,0.1) | Panel bottom strip | | |
| D-09 | Yellow note (dark) | Card bg #3D3A28 | A yellow-coloured note | | |
| D-10 | Inline code chip | bg rgba(120,120,135,0.16), radius 4 px, 11 px mono | Inline code in a card | | |
| D-11 | Panel edge | Border rgba(255,255,255,0.12); shadow rgba(0,0,0,0.5) | Panel's left edge | | |
| D-12 | Sync line — SUPERSEDED in placement Nov 28, 2026 (v0.7.6; now the toolbar subline — grade TB-04 in §3.1A) | #9A9AA3, dot still #34C759 | Under the pill | | |

### 3.3 Checklist card (within A1/A2)

| ID | Property | Mockup value | Where / how to measure | ✓/✗ | Actual / notes |
|---|---|---|---|---|---|
| C-01 | Tick box | 15 × 15 px circle, 1.5 px border #B9B9C2 | An unchecked task row | | |
| C-02 | Tick — done | Filled #34C759, white ✓ | A completed task row | | |
| C-03 | Done text | #8E8E96 + strikethrough | A completed task's text | | |
| C-04 | Row rhythm | Text 12.5 px, gap 8 px, row padding 2.5 px | Two adjacent task rows | | |
| C-05 | Progress bar | 5 px high, radius 3 px, track rgba(120,120,135,0.2), fill #34C759, fill width = done fraction | Under the task rows | | |
| C-06 | Progress label | "3 of 5 done", 10.5 px, #8E8E96 | Under the progress bar | | |

### 3.4 File card (within A1)

| ID | Property | Mockup value | Where / how to measure | ✓/✗ | Actual / notes |
|---|---|---|---|---|---|
| F-01 | Thumbnail | 74 px wide, ≥62 px high, radius 7 px, 1 px border rgba(60,60,70,0.12) | Left of a file card | | |
| F-02 | Thumb/meta gap | 10 px | Thumbnail right edge → file name | | |
| F-03 | File name | 12.5 px, weight 700, truncates with ellipsis | Top of the meta column | | |
| F-04 | Meta line | 11 px, #8E8E96 ("JPEG image · 3.8 MB · dropped in from Finder") | Under the file name | | |
| F-05 | Quick Look link | "Open in Quick Look", 11 px, #2C6FBB | Under the meta line | | |
| F-06 | Caption | Body style, 7 px below the preview row | Text under a file card's preview | | |

### 3.5 Coloured cards & swatches

| ID | Property | Mockup value | Where / how to measure | ✓/✗ | Actual / notes |
|---|---|---|---|---|---|
| S-01 | Card colour = swatch | Yellow card #FFE9A8 (light) — ⚠ hero render uses #FFF7D6; log which the app matches | Sample a yellow note's fill | | |
| S-02 | Swatch (in-card) | 22 × 22 px circle, border 1 px rgba(60,60,70,0.15) | Swatch row in a card / gear menu | | |
| S-03 | Selected ring | 2 px #3F6EA5 ring, 4 px outside the swatch | The selected swatch | | |
| S-04 | Palette | 6 colours, order: #FFFFFF #FFE9A8 #FFC9C2 #CDEAC0 #BCD7F5 #E3CDF5 | Sample each swatch left → right | | |
| S-05 | Swatch spacing | 6 px gaps | Between two swatches | | |

### 3.6 Gear menu (A11)

| ID | Property | Mockup value | Where / how to measure | ✓/✗ | Actual / notes |
|---|---|---|---|---|---|
| G-01 | Menu size/radius | 218 px wide, radius 10 px | Open menu, full width | | |
| G-02 | Menu surface (light) | rgba(250,250,252,0.96) + blur, border 1 px rgba(60,60,70,0.14), shadow 0 14/40 rgba(15,20,35,0.28) | Sample menu fill away from items | | |
| G-03 | Item order | Pin · Fold · sep · COLOUR · swatches · sep · MODE · Standard · Plain Text · Code | Read the open menu top → bottom | | |
| G-04 | Shortcuts | Right-aligned, 11.5 px #8E8E96: ⌥⌘P, ⌥⌘⏎, ⌥⌘1/2/3 | Right edge of menu rows | | |
| G-05 | Section labels | "COLOUR"/"MODE", 10.5 px, 700, uppercase, #8E8E96 | Above swatches and mode rows | | |
| G-06 | Menu swatches | 19 × 19 px, 6 px gaps | Swatch row inside the menu | | |
| G-07 | Mode check | ✓ in #3F6EA5 on the active mode (Standard), 14 px slot | Left of "Standard" | | |
| G-08 | Item rows | Padding 5 px 8 px, radius 6 px; hover bg rgba(63,110,165,0.14) | Hover one item (video/shot pair) | | |
| G-09 | Menu surface (dark) | rgba(44,44,50,0.97), text #EEEEF2, border rgba(255,255,255,0.12) | Open the menu in dark mode | | |

### 3.7 Folder home (A8)

| ID | Property | Mockup value | Where / how to measure | ✓/✗ | Actual / notes |
|---|---|---|---|---|---|
| H-01 | Header pill — SUPERSEDED Nov 28, 2026 (v0.7.6); grade TB-05/TB-10 in §3.1A instead | Name "Folders", NO back chevron; search + new-note present | Pill at folder home | | |
| H-02 | Row order | All Notes · Pinned · folders · Trash (last) | Read rows top → bottom | | |
| H-03 | Row surface | #FFFFFF, radius 10 px, padding 10/14 px, side margin 10 px, 7 px between rows | Sample a row; measure gaps | | |
| H-04 | Icon tile | 30 × 30 px, radius 8 px, bg rgba(63,110,165,0.13), icon 16 px #3F6EA5 | Left of a folder row | | |
| H-05 | Folder name | Weight 600, primary colour | A folder row's name | | |
| H-06 | Count | 11 px #8E8E96; Trash reads "2 · kept 30 days" | Right side of rows | | |
| H-07 | Chevron | 14 px, #B9B9C2 | Far right of a row | | |
| H-08 | Bottom bar | "5 folders · flat list" + single gear button | Panel bottom strip at folder home | | |

### 3.8 Open Bar / collapsed (A3)

| ID | Property | Mockup value | Where / how to measure | ✓/✗ | Actual / notes |
|---|---|---|---|---|---|
| O-01 | Size/position | 22 × 118 px, right edge, vertically centred | Panel closed; measure the pill | | |
| O-02 | Radius | 10 px on screen-facing corners, square at edge | Pill corners | | |
| O-03 | Surface (light) | rgba(240,240,244,0.75) + blur 10 px, border rgba(60,60,70,0.2) (none at edge) | Sample the pill fill | | |
| O-04 | Chevron | 13 px, #55565E, pointing toward screen centre | Centre of the pill | | |
| O-05 | Surface (dark) | rgba(40,40,46,0.8), chevron #C9C9D1, border rgba(255,255,255,0.14) | Dark mode, panel closed | | |
| O-06 | Shadow | −6 px / 18 px, rgba(15,20,35,0.2) | Left of the pill | | |

### 3.9 Folded card (A5)

| ID | Property | Mockup value | Where / how to measure | ✓/✗ | Actual / notes |
|---|---|---|---|---|---|
| FD-01 | Folded content | Title line + footer only; body fully hidden | A folded card | | |
| FD-02 | Footer survives | Footer present with pin + unfold affordance | Folded card's footer | | |
| FD-03 | Folded footer divider | No top divider in the render (margin-top 2 px) | Zoom the folded footer | | |

### 3.10 Selection + formatting toolbar (A6)

| ID | Property | Mockup value | Where / how to measure | ✓/✗ | Actual / notes |
|---|---|---|---|---|---|
| T-01 | Selection colour | rgba(63,110,165,0.32), radius 2 px | Selected text in a card | | |
| T-02 | Toolbar surface | rgba(38,38,44,0.96), radius 9 px, padding 4/6 px, shadow 0 10/28 rgba(10,12,20,0.4) | The floating bar over a selection | | |
| T-03 | Toolbar contents | B · I · U · S · sep · Highlight · Link · Checklist | Read the bar left → right | | |
| T-04 | Toolbar buttons | 25 px high, radius 5 px, icons 13 px, #F2F2F5 | A button in the bar | | |
| T-05 | Highlight chip | "H" on #FFD60A, text #26262B, radius 3 px | The H button in the bar | | |
| T-06 | Separator | 1 × 16 px rgba(255,255,255,0.22) | Between S and Highlight | | |
| T-07 | Placement | Floats directly above the selection | Bar vs selected text position | | |

### 3.11 Drag-in drop target (A7)

| ID | Property | Mockup value | Where / how to measure | ✓/✗ | Actual / notes |
|---|---|---|---|---|---|
| DR-01 | Drop card border | 2 px dashed rgba(63,110,165,0.55) | Drop-target card during a drag | | |
| DR-02 | Drop card fill | rgba(255,255,255,0.6) | Sample the drop card | | |
| DR-03 | Drop text | "Drop to add as a file card", #3F6EA5, weight 600, centred | Centre of the drop card | | |
| DR-04 | Reveal behaviour | Panel auto-reveals mid-drag before drop | Video of a Finder drag to the edge | | |

### 3.12 Empty folder (A9)

| ID | Property | Mockup value | Where / how to measure | ✓/✗ | Actual / notes |
|---|---|---|---|---|---|
| E-01 | Icon tile | 54 × 54 px, radius 16 px, bg rgba(120,120,135,0.13), icon 26 px #8E8E96 | Centre of an empty folder | | |
| E-02 | Headline | "Nothing in Recipes yet" pattern, 14 px bold | Under the tile | | |
| E-03 | Body | 12 px #6E6E73, centred, ≤24ch wide, teaches type/drag/drop | Under the headline | | |
| E-04 | Button | "New Note", bg #3F6EA5, white 12.5 px/600, radius 8 px, padding 7/14 px | Under the body text | | |
| E-05 | Bottom bar | "0 notes" + overflow button only (no fold-all) | Panel bottom strip | | |
| E-06 | Header pill — SUPERSEDED Nov 28, 2026 (v0.7.6); grade §3.1A instead | Back chevron + folder name + new-note (no search in render) | Pill in an empty folder | | |

### 3.13 Settings — General (A12)

| ID | Property | Mockup value | Where / how to measure | ✓/✗ | Actual / notes |
|---|---|---|---|---|---|
| ST-01 | Window surface | #F5F5F7, radius 12 px | Settings window fill | | |
| ST-02 | Sidebar | 38% width, #ECECF1, right border #DDDDE3 | Left pane of Settings | | |
| ST-03 | Sidebar order | General · Appearance · Editor · Backups · Shortcuts | Read the sidebar | | |
| ST-04 | Selected row | bg #3F6EA5, white text/icon | "General" row | | |
| ST-05 | Pane title | 14 px, 10 px below before first row | Top of the right pane | | |
| ST-06 | Setting rows | 7 px vertical padding, divider 1 px #E4E4EA (none on last) | Between two settings | | |
| ST-07 | Sub-labels | 10.5 px #8E8E96 under the label | "Launch at login" row | | |
| ST-08 | Toggle | 34 × 20 px pill; off #D4D4DA; on #34C759; knob 16 px | Hot Side / Pin panel open toggles | | |
| ST-09 | Segmented control | Track #E4E4EA radius 7 px; selected segment white + shadow | Panel side / Panel width rows | | |
| ST-10 | General defaults | Launch at login ON · Hot Side ON · Panel side Right · Panel width Standard · Pin panel open OFF | Read the General pane | | |

### 3.14 Motion (video only — not gradeable from stills)

| ID | Property | Mockup value | Where / how to measure | ✓/✗ | Actual / notes |
|---|---|---|---|---|---|
| M-01 | Slide-in | 280 ms, cubic-bezier(0.32, 0.72, 0, 1); content laid out during the move (no reflow at rest) | Screen recording of hotkey open | | |
| M-02 | Popover/menu entrance | Gear menu 140 ms scale 0.97→1 + fade; toolbar 120 ms fade + 2 px rise | Screen recording of gear click / selection | | |

**Checklist totals:** 119 rows (117 still-image rows + 2 video rows)
— the original 109 plus the 10 toolbar rows (§3.1A) added
Nov 29, 2026. The 9 superseded pill rows stay in the count for
history but are no longer graded.

---

## 4 · Gaps — no mockup value exists

These could not be extracted because the mockup doesn't specify them.
Each needs a design call (or a decision to accept the app's current
behaviour) before it can be graded:

1. **Aa popover** — no render, no spec (contents, size, styling all
   unspecified). Only the Aa footer button itself is specified (§1.6).
2. **Search active state** — no render of the expanded search field,
   results, or match highlighting in Variation A. The V1.1 global
   search window is prose only.
3. **Dark variants** of: folder home (A8), empty state (A9), Settings
   (A12) — rendered light only; no dark CSS overrides exist for
   `.frow`, `.panelmock`, `.emptybox`, `.settingswin`.
4. **Dark note colours** for Red, Green, Blue, Purple — only dark
   Yellow (#3D3A28) is specified.
5. **Pinned colour, link colour, folder-row colours in dark mode** —
   no dark overrides in the CSS; presumably carried over, but unstated.
6. **First-run welcome wording** — A10 is prose only; the welcome line's
   text is never written out.
7. **Trash view** — no render of the Trash list or its Restore /
   Delete Forever actions (decision prose only).
8. **Settings panes other than General** (Appearance, Editor, Backups,
   Shortcuts) — named only; no renders or control-level spec.
9. **Panel corner radius at the top** — the CSS sets no radius (the
   mockup's screens mask it under the menu bar); nothing specifies
   whether the app panel's top corner should be square or rounded.
10. **Scrollbar styling** — the mockup hides overflow; no scrollbar
    spec exists.
11. **Known internal disagreements** (not gaps, but unresolved):
    card padding — CSS 11/13/7 px vs Spec "12 pt"; note title weight —
    CSS 700 vs Spec "semibold"; folder-row name weight — CSS 600 vs
    Spec "medium"; hero coloured card — inline #FFF7D6 vs swatch-table
    yellow #FFE9A8. This rubric grades against the CSS/render values
    and flags each with ⚠ where it appears.

---

*Rubric built from `silvernotes-mockup-designs-2/index.html` on
Nov 26, 2026. Variation A only. Companion: the app-side confirmation
checklist lives in ROADMAP.md (checks 16–38).*
