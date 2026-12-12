# CopyQ Mac Design System

What CopyQ Mac's interface looks like, written for people and agents building
it: the surfaces, the numbers, the states and the words. Every figure comes from
one source, the new UI design set, and anything that set does not state is
marked **undefined** rather than guessed.

Language: English, like the rest of `docs/`.

This document owns the design. It does not own how the design is built: window
composition, view controllers, the store and the accent pipeline are
[Architecture](architecture.md)'s, the behaviour and its edge cases are
[Features](features.md)'s, and `app/DesignTokens.swift` holds the values these
rules resolve to in code.

## Source of record

The design set is not stored in this repository. It is one folder, `New UI`, and
every file in it is one of five kinds, each owning one layer:

| File | What it defines |
| --- | --- |
| `index.html` | The main window: layout, surfaces, row and column geometry, states and copy, plus its own override of the shared tokens |
| `settings.html` | The settings window: preference toolbar, grouped form, every control and row out of the four panes, the icon picker and the rename dialog |
| `tokens.css` | The token layer: colours, glass tints, metrics, spacing, radii, type, motion, and the twenty palettes with their derived accents and contrast ratios |
| `themes/01-…jpg` … `20-…jpg` | One card per palette: its number, name, texture, texture parameter, and its five stops with the exact hex of each |
| `review/*.png` | Five rendered reference states: main window light, main window dark, empty tab, Kyoto dusk in light appearance, settings window — each 900x620 except the settings window at 620x560 |

How to read them:

- **The CSS is the specification, and a screenshot is one state of it.** Both
  prototypes are self-contained: the markup is the structure, the `<style>` block
  is the numbers, and the script is only there to let a reviewer switch states.
  Where a screenshot and the CSS disagree, the CSS is what to build.
- **The prototype switch strip is not product UI.** The band above each window
  (Appearance, State, Increase Contrast, the 21 palette pills, Prev/Next) exists
  to let a reviewer see every state. It never ships, and neither do the
  prototype-only affordances in the stylesheets: the main window's horizontal
  resize handle and the settings window's narrow-screen breakpoint.
- **The two HTML files restate the token layer** rather than linking
  `tokens.css`, and their restatements differ in a few places. Where they do,
  this document records both values and lists the item under
  [Open questions](#open-questions-in-the-design-set).
- **Points.** A CSS pixel in these files is one point in the app, so every
  figure below is in pt. Blur radii and saturation are CSS filter values that
  the platform reproduces with its own material parameters; they are stated as
  the intent, not as tunable values.

### Not defined by this design

The design covers two windows and their states. It states nothing about the
following, and nothing here should be invented to fill the gap:

- The window's real title bar and the system's traffic lights. The design draws
  its own 12 pt dots inside the sidebar header and inside the settings title
  row; where the system's real controls go, and what the window does at full
  screen, is undefined.
- Menus: the app menu, the context menu on a row, a tab, or empty list space.
- Dialogues other than Rename Tab: creating a tab, deleting, export/import,
  permission prompts, the accessibility request itself.
- Notices: backup progress, backup failure, sync errors, and every other
  long-running or failing operation. The only feedback surface the design shows
  is a transient toast, and only for a pin toggle and an activation.
- Multi-selection, copy-as, drag images, the reorder gap indicator, the drop
  animation and what a drop looks like mid-flight.
- Window sizes above 900x620 or below the stated minimums, and how the columns
  trade width there beyond the clamps stated here.
- Localisation. Every string is English, and the only Chinese in the set is the
  language row's own option label.
- Icons beyond the ones drawn: the design shows the tab-icon library, the
  toolbar glyphs, the pin, and a handful of decorative glyphs, at the sizes
  listed. Anything else has no design.
- What a palette's texture is used for beyond identifying it. The cards and the
  token file name each texture and its parameter; the interface itself draws no
  texture anywhere.
- Empty-history, first-run, migration, and any state with no items and no tabs.
- The interface while its window is inactive. The token layer declares an
  `selection-fill-inactive` at accent 7% light and 10% dark, but no rule in
  either prototype uses it, so what an unfocused window's selection, ring or
  text looks like is undefined.

## Token layers

The token layer is `tokens.css`, restated with the main window's and the
settings window's own overrides. A token is one value the interface draws; a new
surface that needs a value the layer does not have adds a token instead of
inlining a literal.

| Group | Prefix | Members |
| --- | --- | --- |
| Semantic colours | `--cqm-color-*` | `label`, `window-background` (and its `-light`/`-dark` pair), `accent`, `accent-effective`, `selection`, `selection-fill`, `selection-fill-inactive`, `selection-border-alpha`, `destructive`, `notice`, `success`, `hover`, `hover-pressed`, `secondary-label`, `tertiary-label`, `increase-contrast-blend` |
| Surfaces | `--cqm-surface-*` | `content-background`, `card-background`, `separator`, `badge-background`, `divider-opacity`, `sidebar-background`, `sidebar-border`, `sidebar-shadow`, `inspector-background`, `inspector-note-bg` |
| Glass | `--cqm-glass-*` | `window-bg`, `toolbar-bg`, `canvas-bg`, `group-bg`, `control-bg`, `popover-bg`, `specular`, `row-specular`, `border` |
| Metrics | `--cqm-metric-*`, `--cqm-sidebar-*`, `--cqm-inspector-*`, `--cqm-entry-*` | hit targets, toolbar control 28, icon-large 30, border 1; sidebar slot/band/width; inspector width; pin slot and symbol; scrollbar gutter |
| Spacing | `--cqm-space-*` | `hairline` 1, `xx-small` 2, `x-small` 4, `compact` 5, `small` 6, `medium` 8, `card` 10, `large` 12, `bar` 14, `x-large` 16, `xx-large` 20 |
| Radii | `--cqm-radius-*` | `top-level` 12, `card` 10, `panel` 8, `media` 6, `tag` 5 |
| Typography | `--cqm-type-*`, `--cqm-font-family-*` | title3, headline, subheadline, body, callout, caption, caption2; system and mono families |
| Motion | `--cqm-motion-*` | `hover-duration` 0.12, `press-duration` 0.08, `panel-toggle-duration` 0.18, `press-scale` 0.97, `easing` |
| Palettes | `--cqm-palette-<name>-*` | five stops, a light accent and a dark accent per palette; three list-gradient stops per appearance |

Rules:

- **System semantic colours first.** `label`, `content-background` (`Field`),
  `card-background` (`Canvas`) and the palette's `System` option
  (`AccentColor`) are the platform's own colours, so light, dark and Increase
  Contrast work without a second palette. Never hard-code their values: the
  hexes in this document are what the prototypes render, not what to write down.
- **One colour, one meaning.** `destructive`, `notice` and `success` never
  follow the palette. The palette's accent never stands in for an error, a
  warning or a success.
- **The accent layer is themeable; the base surfaces are not.** The palette
  changes the accent, the list canvas, the selection fills, the sidebar and
  inspector tints, the focus rings, tinted icons and the pin. The window, the
  toolbar, the control and popover glass, and the text colours stay as stated
  here whatever palette is chosen.
- **Alpha is always over the surface below.** The design mixes a tint *over* the
  window background or over a glass tint, never over the desktop: the glass
  layers are the only place the desktop shows through.
- **Tokens are shared, not copied.** The settings window restates the same token
  names with the few settings-specific values listed under
  [Settings window](#settings-window). A value that differs between the two
  windows is stated per window.

## Appearance

Three appearance policies, chosen in Settings ▸ General: **System** (follow
macOS, the default), **Light** and **Dark**. Everything below is stated for both
appearances; a value with one figure holds in both.

| Token | Light | Dark |
| --- | --- | --- |
| `window-background` | `#FFFFFF` | `#1E1E1E` |
| `destructive` | `#FF3B30` | `#FF453A` |
| `notice` | `#FF9500` | `#FF9F0A` |
| `success` | `#34C759` | `#30D158` |
| `hover` | label 7% | label 10% |
| `hover-pressed` | label 12% | label 16% |
| `selection-fill` | accent 14% | accent 20% |
| `selection-fill-inactive` | accent 7% (declared, not used) | accent 10% (declared, not used) |
| `separator` | label 15% (main window), 14% (settings window) | same |

- **Secondary and tertiary labels** are mixes of the label colour:
  `secondary-label` is label 62% in the main window and 64% in the settings
  window, `tertiary-label` is label 38% and 48%. See
  [Open questions](#open-questions-in-the-design-set).
- **Increase Contrast** blends the accent 20% toward the label colour into
  `accent-effective`, raises `separator` to label 28%, and makes the glass more
  opaque: the main window's window tint 92%, toolbar 88%, popover 94%; the
  settings window's window tint 92%, group plate 92%, popover 96%. Every accent
  drawn from then on - selection, focus rings, tinted icons, the pin, the
  toolbar's pressed state - uses `accent-effective`, never the raw accent.
- **Reduce Transparency** removes the backdrop blur from every glass surface and
  leaves the tints in place.
- **Reduce Motion** turns every transition below into an instant cut.

## Theme colours

The **appearance policy** and the **accent palette** are two settings. The policy
(System, Light, Dark, above) decides light or dark; the palette decides the
accent inside that appearance, and each palette has one accent per appearance
(Appendix A).

- **The picker offers 21 entries.** "Follow System", which is the default and
  follows the user's macOS accent colour, and the twenty named palettes from
  "01 Indigo hour" through "20 Red horizon". Settings shows the chosen entry's
  ramp in a 44x18 pt swatch beside the select.
- **A named palette is a five-stop ramp plus a texture.** The five stops are the
  palette's own; the texture and its parameter are what identifies the palette on
  its theme card. The interface never draws the texture, and it never draws the
  whole ramp: it samples the stops as flat colours, three of them for the list
  canvas, the hover tint and the selection ends (Appendix A lists which three for
  each appearance), and one as the accent.
- **One accent per appearance.** The light accent is a stop chosen to read
  against the light window background, the dark accent one chosen to read against
  the dark background, so a palette stays legible in both appearances and the
  accent follows the system appearance when the policy is System.
- **Where the accent reaches.** Selection fills and rings in the tab list and the
  item list; the icon of an unselected sidebar row; focus rings; the pressed
  state of a toolbar button; the pin; the inspector's kind tag; the note editor's
  focus border and halo; the popover checkmarks and the chosen icon tile; the
  switch when on; the primary button's fill; the sidebar drop border.
- **Where it never reaches.** `destructive`, `notice` and `success` are fixed
  system colours. The window, toolbar, control and popover glass and every text
  colour are fixed by this document, not by the palette. A selected sidebar row
  draws its icon in the label colour rather than the accent, and a selected item
  card keeps the label colour for its text and its number.
- **Increase Contrast** draws every one of those sites from `accent-effective`,
  the accent blended 20% toward the label colour, never from the raw accent.

The system accent is `#007AFF` in light appearance and `#0A84FF` in dark as the
prototypes render it. The named accents, their contrast against `#FFFFFF` and
`#1E1E1E`, and the stops each appearance samples are in
[Appendix A](#appendix-a-the-twenty-palettes).

## Glass and surfaces

Every window is frosted glass over the desktop, with three translucent layers
stacked inside it: the window surface, the column's canvas, then the plates on
the canvas. Text sits on the topmost of those three at every point, and text
colours do not change with the layer, so contrast does not change either.

| Surface | Tint | Blur / saturation |
| --- | --- | --- |
| Main window body | window background 72% (dark 66%) | 36 px / 1.55 |
| Sidebar card | its own gradient, below | 28 px / 1.5 |
| Main toolbar | window background 58% (dark 52%) | 22 px / 1.4 |
| Inspector column | its own gradient, below | 24 px / 1.4 |
| Item card | its own fill, below | 12 px / 1.25 |
| Popover, tooltip, toast | window background 78% (dark 74%) | 24 px / 1.5 |
| Search field and controls | window background 56% (dark: label 7% over window 52%) | 16 px / 1.3 |
| Note editor | window background 56% (dark: label 5.5% over window 42%) | 12 px / 1.2 |
| Settings window body | window background 74% (dark 68%) | 36 px / 1.55 |
| Settings toolbar | theme gradient, below | 22 px / 1.4 |
| Settings group plate | window background 66% (dark: label 6% over window 42%) | 14 px / 1.3 |
| Settings control | window background 62% (dark: label 8% over window 50%) | none |
| Settings popover, dialog | window background 84% (dark 80%) | 24-28 px / 1.45 |

- **Specular lines.** A 1 pt inset highlight along a plate's top edge, pure white
  at 55%, is what makes a plate read as glass; on rows it is white at 42%. In
  dark appearance both drop to 14% and 10%.
- **Borders.** A 1 pt border is white 42% mixed over `separator` in light
  appearance and white 16% over it in dark.
- **Shadows.** The main window casts `0 24 56` label 16% plus `0 4 16` label 9%
  plus its specular. The settings window casts `0 24 60` label 22% plus
  `0 4 16` label 10%. The sidebar card casts `0 8 24` label 10% plus `0 1 3`
  label 6%, and in dark appearance `0 8 24` black 45% plus `0 1 4` black 28%.
  A popover casts
  `0 12 32` label 22% (the settings icon picker) or the sidebar's own shadow (the
  search scope menu); a toast and a tooltip use the sidebar's shadow.

## Main window

The window is one canvas with three columns: a floating sidebar card at the
leading edge, the list column beside it, and the inspector at the trailing
edge.

- **Frame.** 900x620 pt at first open; the window never shrinks below
  640x490 pt. Corner radius 12 pt. The body is glass (see above); the desktop
  reaches the interface only through it.
- **Columns.** The sidebar card, then the 8 pt resize strip, then the list
  column, then the inspector at the trailing edge. The detail column never
  narrows below 320 pt, and the list column within it never below 280 pt;
  whatever the two side columns leave goes to the list column.
- **Which column owns the toolbar.** The detail column owns the only toolbar: it
  spans the list column and the inspector, and the sidebar card sits beside it
  starting 8 pt below the window's top edge. The inspector starts below the
  toolbar band, at its 48 pt lower edge, so the toolbar's trailing inspector
  button sits 12 pt from the window's right edge above it.

### Window chrome

- **The sidebar is a floating card**, inset 8 pt from the window's top, leading
  and bottom edges, with a 10 pt corner radius. Its trailing edge meets the
  detail column across the resize strip; it has no trailing inset of its own.
- **The sidebar card's header is 40 pt tall** - the toolbar's 48 pt minus the
  card's 8 pt top inset - so its controls sit on the same band as the toolbar's.
  It pads 0 pt top, 10 pt trailing and 12 pt leading.
- **Collapsing the sidebar** hands the full width to the detail column. The
  toolbar then shows the window's traffic lights at its leading edge and a Show
  Sidebar button in place of them; the list column, its toolbar and the
  inspector are otherwise unchanged. Both controls share the collapsed centre
  line: 26 pt below the window top, the card header's 28 pt line lifted by the
  design's 2 pt, so the lights and the button read on one line.
- **The inspector collapses** the same way: the toolbar's inspector toggle turns
  plain, and the list column's trailing edge becomes the window's.
- **Title changes re-place the lights in the same turn.** Switching tabs rewrites
  the window title, and AppKit's own titlebar layout runs inside that assignment
  and restores its own button placement. The shipped positioner re-places the
  buttons synchronously in that same turn, inside a transaction with implicit
  animations disabled, so no displayed frame ever holds the restored position.
  A deferred (next-main-loop) repair left one frame on the restored place,
  which read as the lights flashing back on every tab switch.
- **The detail column is transparent.** It draws no surface of its own: the
  window's glass shows through behind the toolbar, and the list's canvas and the
  inspector's gradient are the two surfaces inside it.

### Sidebar

- **Geometry.** 210 pt wide at first open, clamped to 160-300 pt, and the chosen
  width persists. The card draws a border, a shadow and its own gradient.
- **Card gradient.** A vertical gradient behind the content, over the card's
  glass, drawn with the palette's own list stops (`index.html`,
  `--cqm-surface-sidebar-background`). The System palette runs from
  the accent at 5% over window 70% to the accent at 4% over window 66% in light
  appearance, and from the accent at 14% over (label 6% over window 62%) to the
  accent at 10% over (label 5% over window 58%) in dark appearance. A named
  palette draws `start` 6.5% over window 68%, `mid` 6% over window 64% at 50%
  and `end` 10% over window 64% in light appearance, and `start` 38% over
  window 58%, `mid` 20% over window 54% at 55% and `end` 9% over window 54% in
  dark.
- **Structure.** One flat list of tabs: no groups, no section headers, no
  disclosure triangles. The card header and the footer are the only things above
  and below it.
- **Header.** Traffic lights drawn as three 12 pt dots, 8 pt apart, at the
  leading edge; then, at the trailing edge, a New Tab button and a collapse
  button, each 28x28 pt with a 15 pt glyph, 4 pt apart, at the tag radius. Both
  buttons are flat at rest, with the glyph in the secondary label colour; hover
  takes the hover fill and returns the glyph to the label colour, and a
  mouse-down takes the pressed fill and the 0.97 scale. The collapse button stays
  pressed while the card is shown: hover fill, accent glyph. Focus draws a 2 pt
  accent outline at 1 pt offset.
- **List.** 4 pt above, 8 pt at the sides, 8 pt below, with 2 pt between rows, so
  each row occupies a 34 pt band: a 32 pt pill and the 2 pt of air between
  neighbours.
- **Row.** The pill is the row. 32 pt tall, 8 pt corner radius, and it pads
  4 pt vertically and 10 pt horizontally inside a 2 pt transparent border, which
  is the slot the drop outline draws into. Contents, leading to trailing: a
  16x16 pt icon slot holding a 16 pt glyph in the accent colour; 8 pt; the name
  at 13 pt, weight 400, line height 1.3, letter spacing -0.008 em, single line
  truncated at the tail with the full name in a tooltip; then the count at
  11 pt with tabular digits in the secondary label colour, weight 500 (400 when
  the count is 0), right aligned in a 16 pt minimum slot so a two-digit count
  never squeezes.
- **Selection.** The pill fills with a 135-degree two-stop gradient and the name
  goes semibold; the icon switches to the label colour and the count to the
  label colour at semibold.

  | State | Light | Dark |
  | --- | --- | --- |
  | System palette | accent 20% over white 24% → `#5AC8FA` 16% over white 18% | `#0A84FF` 30% → `#64D2FF` 22% |
  | Named palette | `start` 18% over white 22% → `end` 15% over white 16% | `start` 28% → `end` 24% |

- **Hover** (an unselected row): the palette's middle stop at 9% over the hover
  fill in light appearance and 12% over the hover fill in dark. For the System
  entry that middle stop is the accent itself.
- **Drop target.** While an entry can be dropped on the row, its 2 pt border is
  the accent. Static, no animation, and the pill's silhouette does not change.
- **Focus.** While the sidebar owns the keyboard, the selected row draws a 2 pt
  accent ring on the pill's own edge: `.sidebar-row:focus-visible` states
  `outline: 2px` with `outline-offset: -2px`, and the offset is where the ring
  starts rather than an inner margin, so the ring covers the pill's outermost
  2 pt - the same band the drop outline uses, in place of the 2 pt transparent
  border the row reserves for it. It is not hover feedback and it does not
  change the pill's silhouette.
- **Transition.** Only the background eases, over 0.12 s.
- **Footer.** 8 pt above and below, 10 pt at the sides: the global summon
  shortcut label at 10 pt, weight 500, tabular digits, letter spacing 0.02 em
  (0.2 pt at that size), in the secondary label colour; and, at the trailing
  edge, an 8 pt status dot on a
  20x20 pt circular hit target. The dot is `notice` while the Accessibility
  grant is missing and `success` once it is granted, each with a 2 pt ring of the
  same colour at 22%. A tooltip above it reads "Accessibility: Granted" or
  "Accessibility: Not granted", 10 pt in the popover glass at 5 pt radius, and
  it also carries the same words as the button's accessibility label.
- **Resize handle.** An 8 pt strip between the card and the list column, with an
  8 pt vertical margin above and below. It is invisible at rest so the card keeps
  floating; while hovered or dragged it draws a 2 pt accent bar, 48 pt tall, 5 pt
  radius, on the strip's centre line (3 pt from its leading edge). Dragging
  clamps the width to 160-300 pt. The strip is part of the sidebar's footprint,
  so the detail column begins after it.

### Toolbar

48 pt tall, padding 0 12 pt, the toolbar glass tint, and a 1 pt bottom hairline
at `separator` 75%.

- **Title block.** Two lines at the leading edge, 1 pt apart: the current tab's
  name at 15 pt semibold, line height 1.15, and the visible item count at 11 pt
  with tabular digits in the secondary label colour, line height 1.2, reading
  "1 item" or "4 items". Both truncate at the tail. While a search spans all
  tabs the title reads "All Tabs".
- **Search field.** 28 pt tall, 228 pt wide, never narrower than 176 pt, and it
  gives up width before the buttons do. Pill radius, the control glass tint, the
  glass border and a top specular, padding 0 4 pt 0 10 pt. Leading: a 12 pt
  magnifier in the secondary label colour. Then the input at 13 pt with its
  placeholder in the secondary label colour. Then, once there is text, a 16 pt
  clear button: a filled circle in the tertiary label colour with a 9 pt cross in
  the window background colour. Then the scope button.
- **Scope button.** 20 pt tall, pill radius, 11 pt weight 500 in the secondary
  label colour on the badge background, padding 0 8 pt, a 2 pt gap, and a 10 pt
  chevron in the tertiary label colour. It reads "Current" or "All tabs". While
  all tabs are searched it takes the selection fill, an accent 35% border, the
  label colour and an accent chevron. Focus draws the standard focus ring, and
  the field with focus inside it takes a 2 pt accent outline inset 1 pt plus an
  accent border.
- **Scope menu.** Right-aligned under the scope button, 4 pt below the button's
  bottom edge, minimum 148 pt wide, 4 pt padding, 8 pt radius, the popover glass
  and the sidebar shadow, with 2 pt between items.
  Each item is 24 pt tall, 5 pt radius, 12 pt text, padding 0 8 pt, a 6 pt gap,
  and an 11 pt accent checkmark that is visible only on the checked item, which
  is also weight 500. Hover and keyboard focus both take the selection fill.
  The popup point is computed from the scope button's own frame in flipped
  coordinates, so the menu lands directly beneath the search field rather than
  at the window's top-right.
- **Inspector toggle.** 28x28 pt at the trailing edge, 15 pt glyph, flat at rest,
  hover fill on hover, and its pressed state is the hover fill with the accent
  glyph. It shows the inspector's outline with a trailing rail, and the sidebar
  buttons mirror it with a leading rail.
- **Hover and press.** A 28 pt icon button takes the hover fill over 0.12 s and
  the pressed fill plus a 0.97 scale over 0.08 s.

### The item card

The list column's canvas is a vertical gradient over the window's glass; the
cards are plates on it, and the gaps and margins are canvas.

| | System palette | Named palette |
| --- | --- | --- |
| Canvas, light (180°) | accent 5% over window 52% → accent 4% over window 48% | `start` 7% over 54%, `mid` 7.5% over 50% at 50%, `end` 13% over 50% |
| Canvas, dark (180°) | accent 12% over 48% → accent 9% over 44% | `start` 40% over 46%, `mid` 18% over 44% at 55%, `end` 11% over 44% |
| Card fill, light | window 66% | window 64% |
| Card fill, dark | label 6% over window 38% | label 6% over window 38% |
| Hover, light | accent 10% over window 78% | `mid` 13% over window 78% |
| Hover, dark | `end` 13% over (label 6% over window 46%) | `end` 13% over (label 6% over window 46%) |
| Selected, light (135°) | `#007AFF` 22% over 86% → `#5AC8FA` 20% over 84% | `start` 26% over 80% → `end` 36% over 78% |
| Selected, dark (135°) | `#0A84FF` 38% over 64% → `#64D2FF` 26% over 60% | `start` 52% over 62% → `end` 30% over 58% |
| Selection ring | `#007AFF` 62% light, `#0A84FF` 70% dark | accent 58%, both appearances |
| Selection shadow | `0 2 10` accent 18% light, `0 4 14` black 34% dark | `0 2 8` accent 16% light, `0 4 12` black 32% dark |

- **Canvas.** 8 pt above and below, 10 pt at the sides, 6 pt between cards.
- **Plate.** 10 pt corner radius, no border, the fill above, and a 1 pt white 42%
  top specular (10% in dark). It pads 8 pt above and below, 10 pt at the leading
  edge and 16 pt at the trailing edge. A selected plate adds the 1 pt inner ring
  and the shadow above, plus, on the System palette in light appearance, a 1 pt
  inset white 55% top line.
- **Content is top aligned** with 10 pt between the thumbnail and the text.
- **Thumbnail.** A 28x28 pt tile, 5 pt radius, on the badge background with a 1 pt
  border at `separator` 55% and a 14 pt glyph in the secondary label colour, 1 pt
  below the row's top edge. An image entry replaces it with a 34x34 pt thumbnail,
  6 pt radius, cropped to fill.
- **Text.** 13 pt, line height 1.38, ordinary breaks at word boundaries, clamped
  to three lines. A monospaced entry switches to the mono family at 12 pt. Rich
  text keeps its emphasis: bold at weight 600, and code on the badge background
  with 3 pt horizontal padding and a 3 pt radius.
- **Metadata.** Below the text, 2 pt away: one line at 10 pt in the secondary
  label colour with 6 pt gaps, reading time, kind, and - while a search spans all
  tabs - the tab's name. An entry with a note adds a document glyph at 10 pt and
  the word "note".
- **Trailing block.** At the top-right corner, 2 pt below the row's top edge: the
  pin slot, 4 pt, then the entry number.
- **Pin.** A 16x16 pt button in the accent colour, its 11 pt pin glyph, whose
  opacity is the whole of its state: invisible at rest, 0.45 while the row is
  hovered or selected, 1 while the entry is pinned or while the button itself is
  hovered or focused. It draws a focus ring around its 5 pt radius shape and
  consumes its own clicks, so pressing it never selects or activates the row.
- **Number.** 11 pt tabular digits in the tertiary label colour, right aligned in
  an 18 pt minimum slot, 1-based within the visible list. On a selected row it
  becomes the label colour at weight 600.
- **Selected text** stays the label colour: the fill is a tint, so the text never
  needs to flip to white.
- **A click selects; a double-click or Return activates.** The design shows
  activation as a toast and nothing else (see
  [Empty and transient states](#empty-and-transient-states)).
- **Inline editing.** When a row is edited in place its text is replaced by a
  field filling the row's width: 13 pt, line height 1.38, a window-background
  fill, a 1 pt accent border, 5 pt radius and 2 pt 6 pt padding, sized to the
  entry's line count between 2 and 4 rows.

### The scrollbar gutter

The overlay scroller floats over the list's trailing edge. The gutter is 17 pt
(`NSScroller.scrollerWidth(for: .regular, scrollerStyle: .overlay)`, as the token
records it). The card's trailing padding is 16 pt and the number's slot is 18 pt
wide, so the number ends 34 pt before the viewport's trailing edge and the pin a
slot and a gap before that: the drawn knob never covers the number or the pin,
and there is clear canvas to their right. The gutter stays live for clicks and
scrolling and keeps the arrow cursor; the inspector's resize strip never covers
it.

## Inspector

The trailing column of the main window: the selected entry's metadata block at
the top, a scrollable preview, and the note editor below it.

- **Geometry.** 260 pt wide at first open, clamped to 240-560 pt, and it gives
  width back to the list column first. It has no leading inset.
- **Leading edge.** The resize handle's 1 pt slot draws the boundary: a 1 pt
  `separator` line at rest, 2 pt in the accent while hovered or dragged, and a
  column-resize cursor. The handle's hot zone starts at the hairline.
  There is no gap slot between the list's trailing edge and the column: the
  two surfaces meet at the hairline, and the handle overlays the inspector
  side of the seam.
- **Background.** A vertical gradient over the window's glass.

  | | Light (180°) | Dark (180°) |
  | --- | --- | --- |
  | System palette | accent 4% over window 66% → accent 3.5% over 62% | accent 10% over 56% → accent 7% over 52% |
  | Named palette | `start` 5% over 64%, `mid` 5.5% over 60% at 50%, `end` 10% over 60% | `start` 32% over 54%, `mid` 15% over 50% at 55%, `end` 9% over 50% |

- **Metadata block.** 8 pt above and below, 10 pt at the sides, 6 pt between its
  parts, closed by a 1 pt bottom hairline at `separator` 65% that is drawn only
  while an entry is selected. Top row, 6 pt apart: the kind tag, and a pinned
  entry's 11 pt accent pin carrying the help text "Pinned item". Below, 4 pt
  apart, the facts at 10 pt in the secondary label colour, each row 6 pt apart
  with a 10 pt glyph: bytes and line count on one row separated by a bullet
  ("45 bytes • 1 line"), then the age ("37 s ago").
- **Kind tag.** The entry's kind at 10 pt weight 500 in the accent colour, on the
  accent at 12%, padding 2 pt 5 pt, 5 pt radius.
- **Preview.** Takes 62% of the space below the metadata block and no less than
  90 pt; it scrolls its own content with 10 pt of padding. Text is 12 pt at line
  height 1.5, preserving whitespace and breaking long words; a monospaced entry
  uses the mono family.
- **Preview empty state.** Centred: a 26 pt glyph in the tertiary label colour and
  "Select an item to preview it" at 13 pt semibold in the secondary label colour,
  6 pt below it.
- **Split divider.** 7 pt of draggable band between the panes, with a 22x2 pt grip
  centred in it at 1 pt radius in `separator`, which turns into the secondary
  label colour while hovered. Dragging moves the split; double-clicking restores
  62% / 38%. It is a horizontal splitter with the label and tooltip "Drag to
  resize; double-click to reset".
- **Note pane.** Takes 38% and no less than 84 pt, padding 6 pt above, 10 pt at
  the sides and 10 pt below, 4 pt between its parts. The label is a 10 pt
  document glyph and the word "Note" in the secondary label colour. The editor
  fills the rest: 6 pt of padding, the note glass tint, the glass border, a top
  specular, 8 pt radius, 12 pt text at line height 1.45, and the empty
  placeholder "Add a note… (⌘E)" in the secondary label colour.
- **Note focus.** The editor takes an accent border and a 2 pt accent halo at 40%
  inset 1 pt. With no selection it draws at half opacity and refuses editing.

## Empty and transient states

- **Empty tab.** When the selected tab has no entries: the canvas is replaced by
  the content background, and the column centres a 36 pt glyph in the tertiary
  label colour, the title "No items in this tab yet" at 15 pt semibold, the line
  "Press ⌘N to create an item" at 12 pt in the secondary label colour, and a push
  button "Create Item" 8 pt below. The block pads 20 pt and takes the full height
  of the list column.
- **No matches.** When a filter matches nothing, the same block with a 36 pt
  magnifier, "No matching items", the line `No items match “<query>”.` and a push
  button "Clear Filter".
- **Push button.** 28 pt tall, padding 0 12 pt, 6 pt radius, a 1 pt `separator`
  border, the window background fill, 13 pt weight 500, and a `0 1 1` label 6%
  shadow. Hover takes the hover fill, press takes the pressed fill and a 0.97
  scale, and focus draws the standard ring.
- **Toast.** A transient capsule at the bottom centre of the list column, 8 pt
  above its edge: padding 4 pt 10 pt, pill radius, the popover glass and the
  sidebar shadow, 10 pt text in the secondary label colour on one line, and no
  pointer interaction. It is announced politely rather than as an alert. The
  design shows three messages: "Pinned item", "Unpinned item", and
  "Activated & copied <kind> item". The prototype hides it after 2.4 s; anything
  longer, anything about a failure, and anything about a backup or a sync is
  undefined (see [Not defined](#not-defined-by-this-design)).

## Settings window

600x520 pt at first open, never below 560x420 pt, 12 pt radius, the settings
glass and its own shadow stack.

- **Preference toolbar.** A 1 pt bottom hairline and a top specular over the
  toolbar glass, padding 8 pt 12 pt. Two rows:
  - The title row is a three-column grid, 6 pt after it: the traffic dots at the
    leading edge (three 12 pt dots, 8 pt apart), the pane's name centred at 13 pt
    semibold, and an empty trailing column of the same width so the title stays
    centred. The title is the selected pane's name.
  - The tab row: four buttons, 4 pt apart, each a stack of an 18 pt glyph and an
    11 pt weight 500 label with 3 pt between them, at least 82 pt wide, padding
    5 pt 12 pt, 8 pt radius. At rest the label is the secondary label colour;
    hover takes the hover fill; the selected tab takes the selection fill, an
    accent 26% border, the label colour at weight 600, a top specular and the
    accent glyph. Pressing scales to 0.97.
- **Body.** Scrolls, with 16 pt above, 20 pt at the sides and 20 pt below, over
  the settings canvas gradient.

  | | Light (180°) | Dark (180°) |
  | --- | --- | --- |
  | System palette | accent 4% over window 52% → accent 3.5% over window 48% | accent 34% over 48%, accent 16% over 44% at 55%, accent 10% over 44% |
  | Named palette | `start` 7% over 54%, `mid` 7% over 50% at 55%, `end` 12% over 50% | as the main window's dark named gradient |

- **Sections.** 16 pt apart. Each is a header - 11 pt semibold in the secondary
  label colour, padding 0 8 pt, letter spacing 0.01 em - and one plate, 6 pt
  below it: 10 pt radius, the group glass, the glass border, a shadow of
  `0 2 8` label 5% plus the row specular.
- **Rows** are 10 pt above and below with 14 pt horizontal padding, the label
  block leading and the control trailing, 12 pt apart. Consecutive rows share a
  1 pt top hairline inset 14 pt on each side at `separator` 65%. The label block
  stacks 3 pt apart: the label at 13 pt, and the detail line at 12 pt in the
  secondary label colour, line height 1.4.
- **Copy is part of the design.** Each row's words are listed below; a detail
  line is written only where the row has one.
- **Options that rarely change belong here.** Anything about one task belongs in
  that task's own surface.

### Controls

| Control | Geometry and states |
| --- | --- |
| Segmented control | A 2 pt padded track on the badge background, 1 pt `separator` border, 6 pt radius, 2 pt between segments. A segment is 12 pt weight 500 with 3 pt 10 pt padding and a 5 pt radius; hover takes the hover fill; the chosen segment takes the card background, a `0 1 2` label 14% shadow and weight 600 |
| Select | 26 pt tall, 6 pt radius, the control glass, a 1 pt `separator` border, 12 pt text, padding 4 pt 24 pt 4 pt 8 pt, and the chevron drawn at the trailing edge |
| Swatch | 44x18 pt, 5 pt radius, a 1 pt border at label 18%, a white 30% inner top line, and the palette's own ramp as its fill |
| Text and number field | 26 pt tall, 6 pt radius, the control glass, 12 pt text, padding 4 pt 8 pt. A number reads in the mono family, tabular, right aligned. Focus draws an accent border and a 2.5 pt accent ring at 25% |
| Stepper | 26 pt tall, two 24 pt-wide buttons inside a 1 pt `separator` border, 6 pt radius, the control glass, divided by a 1 pt line. Hover takes the hover fill, press the pressed fill |
| Switch | 34x20 pt track, pill radius, a 1 pt border at label 16% and the same fill when off; on, the track is `accent-effective` with no border, and a 14 pt white knob with a `0 1 3` black 28% shadow sits 2 pt in and slides 14 pt over 0.14 s |
| Radio | A 14 pt system radio tinted with `accent-effective`, on a row that pads 7 pt 14 pt with 8 pt between the control and its label |
| Push button | 24 pt tall, padding 0 10 pt, 6 pt radius, 1 pt `separator` border, the control glass, 12 pt weight 500. Press scales to 0.97; disabled is 42% opacity. The primary variant fills with `accent-effective` and sets its label in white |
| Hover button | 24 pt tall, at least 24 pt wide, padding 0 7 pt, 5 pt radius, no border, 12 pt weight 500 in the secondary label colour. Hover takes the hover fill and the label colour. The destructive variant tints its fill with `destructive` at 12% and its label with `destructive`; disabled is 35% opacity |
| Hot-key recorder | 200x26 pt, 6 pt radius, 1 pt `separator` border, the control glass, 12 pt weight 500 centred. Recording fills with the accent at 15%, takes a 2 pt accent border and reads "Press shortcut…" |
| Inline error | 12 pt weight 500 in `destructive`, 2 pt below the line it belongs to |
| Focus ring | 2 pt `accent-effective` outline with 1 pt offset on every focusable control |

### General

| Section | Row | Control |
| --- | --- | --- |
| Appearance | Theme — "Follows macOS appearance or locks to light or dark." | Segmented: System, Light, Dark |
| Appearance | Accent Palette — "Tints selection, focus rings, pins, and sidebar icons." | Select of 21 entries: "Follow System" then "01 Indigo hour" … "20 Red horizon", plus the 44x18 swatch |
| Language | Interface Language — "Applies immediately to menus, sidebar, and settings." | Segmented: English, 简体中文 |
| Fonts | Item List Font — "Used for clipboard rows in the central list." | Select (SF Pro, SF Mono, Menlo, Helvetica Neue), a 54 pt read-only size field, a stepper |
| Fonts | Editor & Preview Font — "Used in the inspector preview and note editor." | Select (SF Mono, Menlo, SF Pro, JetBrains Mono), a 54 pt read-only size field, a stepper |
| History & Search | Maximum items per tab — "Older unpinned items are trimmed automatically (1–100,000)." | Number field, default 500, plus a stepper stepping 50 |
| History & Search | Search all tabs by default — "Start filtering across every tab instead of only the current tab." | Switch, off |
| Activation | Single-click activates item — "Activate immediately on click instead of requiring Return or double-click." | Switch, off |
| Activation | Paste after activating — "Sends ⌘V after copying the item back to the system pasteboard." | Switch, on |
| Activation | Focus previous app before pasting — "Restores focus to the frontmost app before sending ⌘V." | Switch, on |
| Activation | Close window after activating — "Hides the CopyQmac window once an item is activated." | Switch, on |
| Activation | Move activated item to top — "Promotes the activated item to index 1 unless it is pinned." | Switch, on |
| Startup & Storage | Launch at login — "Start CopyQmac in the background when you log in to macOS." | Switch, on |
| Startup & Storage | Stored items (no detail) | A mono, tabular readout, "42 items" |

Font sizes step between 10 and 20 pt.

### Tabs

| Section | Content |
| --- | --- |
| Capture Tab | A radio group of every tab's name, one chosen; no detail line |
| Folder Sync | A note card: "Assign a local folder to any tab to sync items as individual files across machines via iCloud Drive or Syncthing." Then the row "Pause folder sync" — "Temporarily stop reading and writing sync folders across all tabs." with a switch, off |
| Tabs | One block per tab, and an Add Tab row |

- **Note card.** A full-width row at 12 pt in the secondary label colour, line
  height 1.45, padding 10 pt 14 pt.
- **A tab block** pads 10 pt 14 pt with 6 pt between its three lines and shares
  the same inset hairline. Its top line: a 22x22 pt icon trigger (5 pt radius, the
  accent glyph, hover fill and `separator` border), the tab's name at weight 500,
  a "Capture" badge on the capture tab, then Rename and a destructive remove
  button at the trailing edge. The badge is 10 pt weight 600, padding 1 pt 7 pt,
  5 pt radius, the selection fill, the label colour and an accent 30% border. The
  remove button is disabled while one tab remains. The second line is indented
  30 pt: "Sync folder" at 12 pt in the secondary label colour, then a mono 11 pt
  field filling the row. The third line is indented 30 pt as well: 11 pt in the
  secondary label colour reading "Local only — stored in CopyQmac history
  database." when the folder is empty, and "Syncing items with local folder."
  once it is not.
- **Add Tab row.** A push button with a 12 pt plus glyph and "Add Tab", and beside
  it "Reorder tabs from the main window sidebar."
- **Tab icon picker.** A popover, 204 pt wide, 12 pt padding, 8 pt radius, the
  popover glass and the `0 12 32` label 22% shadow, opening 6 pt below the
  trigger. Title "Tab Icon" at 13 pt semibold. A 6x4 grid of 24 pt tiles, 6 pt
  apart, each 6 pt radius with a 13 pt glyph; hover takes the hover fill, and the
  chosen tile takes the accent at 18% with the accent glyph. Below a 1 pt divider,
  a full-width "Default" row with a 12 pt accent checkmark shown only when the tab
  uses the default icon.
- **The 24 icons**, in grid order: clipboard, code, link, note, folder, star,
  bookmark, terminal, image, document, tag, bolt, globe, lock, key, mail, music,
  archive, pin, heart, layers, clock, flag, sparkle.

### Ignored Apps

| Section | Content |
| --- | --- |
| (no header) | A note card: "CopyQmac ignores clipboard changes from excluded apps and password managers so sensitive secrets stay out of your history." |
| Privacy | API-Key Guard — "Automatically skip entries matching common API keys, bearer tokens, or private keys." with a switch, on |
| Capture Exclusions | One row per ignored app, or "No applications are currently ignored." |
| Add Application | A push button with a plus glyph, "Add Last Active App", and the line "Last observed source app: Terminal (com.apple.Terminal)" |

An exclusion row leads with its switch and its accessibility label "Ignore
<app>", then the app's name at 13 pt with its bundle identifier below in mono
11 pt in the secondary label colour, then a destructive remove button named
"Remove <app>" at the trailing edge. The add button is disabled while the last
observed app is already excluded.

### Shortcuts

Each section's header carries the current binding in parentheses, and every
section is one row.

| Section | Content |
| --- | --- |
| Paste as Plain Text (⇧⌘V) | "Record shortcut" — "Strips rich-text formatting when pasting the selected item." with a recorder reading ⇧⌘V |
| Summon CopyQmac (⌥⌘C) | A "Preset" select — ⌥⌘C, ⌃⌥Space, ⇧⌘Space, ⌥⌘Space, Custom — then "Record shortcut" — "Click to record a global shortcut, or press Esc to cancel." with a recorder reading ⌥⌘C |

- A recorded combination is written in the order ⌃ ⌥ ⇧ ⌘ then the key; a space
  reads "Space" and a letter is upper-cased. Esc cancels recording.
- **Shortcut conflict.** While the two bindings are equal, the plain-text row
  shows, under its detail line, "Conflicts with Summon CopyQmac shortcut. Choose a
  different key combination." in 12 pt weight 500 `destructive`.

### Rename Tab dialog

280 pt wide, 12 pt radius, the popover glass at 28 pt blur and a
`0 20 48` label 28% shadow, padding 16 pt, over a backdrop of black 28%. Title
"Rename Tab" at weight 600, 6 pt above the line "Enter a new name for this
clipboard tab.", then a full-width text field, then 12 pt down, right-aligned,
8 pt apart: "Cancel" and a primary "Rename".

## Tab icons

- Each tab draws an icon from the 24-icon library above; a tab with no choice
  draws the default. The default is the clipboard icon on the capture tab and the
  folder icon on every other tab.
- The trigger is the 22x22 pt button in front of the tab's name in Settings ▸
  Tabs, and the picker is the popover described there.
- Capture state never rests on the icon alone: Settings marks the capture tab
  with the "Capture" badge and the Capture Tab radio group, and the sidebar row's
  accessibility label appends ", capture tab". The sidebar row's own accessibility
  label reads "<name>, <n> item(s)", with "1 item" singular.
- Whether an icon travels with a sync folder is a product fact, not a design one;
  see [Features](features.md).

## Icons

The design's icons are drawn, not symbol-font references: a 16-unit view box,
`currentColor`, stroke width 1.3-1.5, round caps and joins for outlines, and a
filled path only for the pin. Each sits in a slot whose size the layout fixes and
draws at the size listed here.

| Where | Size |
| --- | --- |
| Toolbar icon button | 15 pt in a 28 pt button |
| Sidebar row icon | 16 pt in a 16 pt slot |
| Sidebar header buttons | 15 pt in a 28 pt button |
| Tab-switch and settings tabs | 18 pt |
| Item thumbnail | 14 pt in a 28 pt tile |
| Pin | 11 pt in a 16 pt slot |
| Inspector fact glyphs | 10 pt |
| Metadata note glyph | 10 pt |
| Inspector note label glyph | 11 pt |
| Search magnifier | 12 pt; the clear cross 9 pt; the scope chevron 10 pt; the scope checkmark 11 pt |
| Empty-state glyph | 36 pt; the preview's empty glyph 26 pt |
| Icon picker tile | 13 pt in a 24 pt tile |
| Settings tab glyph | 18 pt |
| Plus glyphs on buttons | 12 pt |

A glyph that stands beside text and carries no meaning of its own - the search
magnifier, the fact glyphs, the separator bullet - is hidden from assistive
technology instead of being announced.

## Typography

| Token | Size / weight | Used for |
| --- | --- | --- |
| title3 | 15 / 600 | Toolbar title, empty-state title |
| headline | 13 / 600 | Selected sidebar name, preview empty title, window title, popover titles, selected tab label |
| body | 13 / 400 | Item text, sidebar name, settings labels, search input, push buttons |
| callout | 12 / 400 | Inspector preview and note, settings detail lines, selects, segmented labels, scope menu items |
| subheadline | 11 / 400 | Toolbar subtitle, sidebar counts, section headers, tab labels, sync detail lines |
| caption | 10 / 400 | Item metadata, inspector facts and kind tag, hot-key label, note label, toast, tooltip |
| caption2 | 10 / 400 | Settings badges and bundle identifiers |
| mono | system mono family | Monospaced item text at 12 pt, editor and preview for monospaced entries, numeric fields, sync-folder fields, bundle identifiers |

Counts, numbers, sizes and times use tabular digits wherever they can change
width. Text that can be long truncates at the tail with the full string in a
tooltip; text that is data wraps.

## Motion

- **Timing.** Hover 0.12 s ease-out; press 0.08 s with a 0.97 scale; the sidebar
  width animates over one 0.18 s ease-out whenever a control collapses or opens
  it - the card header's collapse button, the View menu's toggle command and the
  inspector's toggle all state the same figure - and instantly when the keyboard
  shortcut collapses it, because a key press has no drag-like continuity to
  follow; the settings switch slides over 0.14 s.
- **What moves.** Backgrounds and box shadows ease on hover; press scales a
  button; the sidebar width eases; the switch knob slides; a tooltip fades 2 pt
  upward into place; the search clear button and the scope menu appear and
  disappear without a transition of their own.
- **What does not move.** Selection, the pin appearing, row height changes, tab
  switching and every layout change are instant. The drop outline is static:
  never pulsing, never scaling.
- **Reduce Motion** turns all of it into an instant cut. Every transition the app
  animates itself resolves through one place, `DesignTokens.Motion`, which
  returns no animation at all when the system asks for reduced motion.
- Tooltips keep the system's timing; the app adds no delay of its own.

## Accessibility

- **State is never carried by colour alone.** The pin is a glyph, the capture tab
  has a badge and a radio choice and an accessibility label, selection is a shape
  as well as a tint, the accessibility dot has a label and a tooltip, and the
  shortcut conflict is a sentence.
- **Every icon-only control has an accessibility label and a tooltip**, and both
  carry the same words: "New Tab", "Toggle Sidebar (⌃⌘S)", "Show Sidebar (⌃⌘S)",
  "Toggle Inspector (⌥⌘I)", "Filter items (⌘F)", "Clear filter",
  "Search scope: Current tab" / "Search scope: All tabs", "Pin item (⌘P)" /
  "Unpin item (⌘P)", "Accessibility permission granted" / "not granted",
  "Resize Sidebar", "Resize Inspector", "Resize Preview and Note panes
  (double-click to reset)", "Choose icon for <tab>", "Remove <tab>",
  "Ignore <app>", "Remove <app>", "Decrease/Increase <font> font size",
  "Decrease/Increase maximum items", "Record Paste as Plain Text shortcut",
  "Record Summon CopyQmac shortcut".
- **The labels are interface-language strings, never the glyph's name.**
- **Focus is always visible**: a 2 pt `accent-effective` outline with 1 pt
  offset, inset 1 pt where the control sits on a filled surface.
- **Lists and pickers are announced as what they are**: the tab list and the item
  list are list boxes with named options, the capture choice is a radio group,
  the settings tabs are tabs, the segmentation is a radio group, each switch is a
  switch, the splitters are separators with their orientation.

## Copy

Every string the design shows, with the surface it belongs to. Text in angle
brackets is a value the interface fills in.

| Surface | String |
| --- | --- |
| Toolbar title | The tab's name; "All Tabs" while searching every tab |
| Toolbar subtitle | "<n> item" / "<n> items" |
| Search | Placeholder "Filter items", or "Filter all tabs"; scope "Current" / "All tabs"; menu items "Current tab", "All tabs" |
| Item metadata | "<time>  <kind>", plus the tab's name while searching all tabs, plus "note" |
| Inspector | "<n> bytes • <n> line(s)", "<time>", "Pinned item", placeholder "Add a note… (⌘E)", empty "Select an item to preview it" |
| Empty tab | "No items in this tab yet", "Press ⌘N to create an item", "Create Item" |
| No matches | "No matching items", "No items match “<query>”.", "Clear Filter" |
| Toast | "Pinned item", "Unpinned item", "Activated & copied <kind> item" |
| Sidebar footer | Shortcut label "⌥⌘C"; tooltip "Accessibility: Granted" / "Accessibility: Not granted" |
| Settings | The four pane names "General", "Tabs", "Ignored Apps", "Shortcuts"; the section headers, labels, detail lines, buttons and notes listed under [Settings window](#settings-window) |
| Icon picker | "Tab Icon", "Default" |
| Rename dialog | "Rename Tab", "Enter a new name for this clipboard tab.", "Cancel", "Rename" |
| Shortcuts | The conflict sentence under [Shortcuts](#shortcuts) |

The design is English only. A second interface language is undefined, except
that its option label is "简体中文".

## Open questions in the design set

The two prototypes restate the token layer with small differences. These are the
ones a reader will hit; none of them is settled by the source, so neither value
is invented away here.

1. **Secondary and tertiary label opacity.** `index.html` uses label 62% and 38%;
   `settings.html` uses 64% and 48%. The settings file's tertiary label is
   noticeably stronger, which changes every fact line and disabled glyph there.
2. **Separator opacity.** `index.html` mixes label 15%, `settings.html` 14%.
3. **Sidebar symbol size.** `tokens.css` and both files declare
   `--cqm-sidebar-symbol-size: 12px`, but the sidebar row draws
   `--cqm-sidebar-icon-slot` (16 px) as the glyph size, so a 16 pt glyph sits in
   the 16 pt slot in the rendered reference images.
4. **The System palette's gradient stops.** `index.html` sets the System canvas
   stops to the system accent; `settings.html` sets them to `#007AFF`,
   `#32ADE6` and `#5AC8FA`. The main window's rendered reference uses the accent;
   the settings canvas therefore differs between the two files.
5. **The selection ring on a named palette in dark appearance.**
   `index.html`'s dark named-palette block does not override
   `--cqm-list-row-selected-ring`, so it stays at the light value of 58%.
6. **The traffic lights.** The design draws its own dots inside the sidebar
   header and the settings title row, at insets a real title bar does not have.
   Whether the shipped window draws them itself or keeps the system's is
   undefined.
7. **A tint-only accent used as text.** The inspector's kind tag, the sidebar
   icon and the focus rings all draw the accent, and the kind tag draws text in
   it. Three light accents and one dark accent measure under 4.5:1 (Appendix A),
   and the design states neither a fallback colour for that text nor a floor the
   accent must clear. The design's own ratios are the only evidence that a floor
   was intended.

## Differences from the app today

Recorded, not fixed: this document describes the design, and the app's own
changes are separate work. Each row is a place where `app/` and `core/` do
something the design does not say, or say something the design states
differently.

| # | Design | App today |
| --- | --- | --- |
| 1 | Sidebar 210 pt at first open | `SidebarLayout.defaultWidth` is 210 pt (the 160-300 clamp matches) |
| 2 | Sidebar row glyph 16 pt in a 16 pt slot | 16 pt in the same 16 pt slot (`SidebarTabRowMetrics.symbolSize`) |
| 3 | 6 pt between two item cards | 4 pt (`EntryRowMetrics.cardMarginY` 2 pt at each card's edge) |
| 4 | The entry number sits in an 18 pt minimum slot | `numberSlotWidth` is 28 pt, sized for grouped digits |
| 5 | A pin button exists on every row, invisible until hovered or selected | The pin is drawn and is a button only on a pinned row |
| 6 | Inspector 260 pt at first open | `InspectorColumnLayout.defaultWidth` is 280 pt (the 240-560 clamp matches) |
| 7 | The list column never narrows below 280 pt | `InspectorColumnLayout.minItemListWidth` is 320 pt |
| 8 | The only feedback surface is a transient toast | A `NoticeBannerView` capsule sits at the bottom of the list column for backup progress and the last failure, with its own dismiss control |
| 9 | No backup, sync or failure surface at all | Those states have copy and controls that the design set does not define |
| 10 | Settings ▸ General has no per-item line limit | Preferences carry `itemListMaxLines` (1-20, default 3), and the design's General pane has no row for it |
| 11 | The item text clamps to three lines | The clamp follows that preference rather than a fixed three lines |
| 12 | Selection ring on a named palette is 58% in both appearances | `selectionRingColor` in `app/ItemListView.swift` uses 0.68 for a named palette in dark appearance, 0.58 in light, 0.62 for the System palette, and 0.38 while the window is inactive |
| 13 | The kind tag and the sidebar icon draw the accent itself, as text and as a glyph | The app draws the tag's text in `ThemeAccent.textColor`, a separate text-safe accent, so a palette whose accent is a tint still keeps readable text |
| 14 | Tokens the design does not define | `DesignTokens` also carries `iconLarge` 30, `minHitHeight` 24, `previewLineSpacing` 3, `dividerOpacity` 0.35 and `dividerStrongOpacity` 0.65 |
| 15 | Sidebar count right aligns in a 16 pt minimum slot | 16 pt minimum slot (`SidebarTabRowMetrics.countMinimumSlot`), right aligned |
| 16 | Every focusable control draws a 2 pt accent focus ring | The sidebar row draws the design's inset ring; the card header's buttons, the resize handles and the toolbar buttons keep AppKit's own focus ring |

## Appendix A: the twenty palettes

The palette record: each of the twenty is a five-stop ramp plus one texture and
that texture's parameter, drawn on its own theme card as
`themes/<number>-<name>.jpg`. Stops are sRGB at 0/25/50/75/100%, taken from
`tokens.css` and each card. `L` and `D` are the accent for light and dark
appearance as the token file states them, with the WCAG contrast the file prints
against `#FFFFFF` and `#1E1E1E`. "List stops" are the three stops the interface
samples for that appearance: the canvas gradient, the hover tint and the
selection ends.

The parameter column is the texture's own value: a pixel period where the texture
is periodic, a lightness for the grain and band textures, and the character ramp
for the ASCII one.

| # | Name | Texture | Parameter | 0% | 25% | 50% | 75% | 100% | L | L ratio | D | D ratio | List stops L | List stops D |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 01 | Indigo hour | hatching | 11 px | `#23284F` | `#403D6E` | `#826897` | `#DBA29E` | `#F4C99E` | `#826897` | 4.80 | `#DBA29E` | 7.68 | 25/50/75 | 0/25/75 |
| 02 | Cedar smoke | flow lines | 12 px | `#1E1A17` | `#3A312A` | `#685B50` | `#A09487` | `#CFC6BA` | `#685B50` | 6.56 | `#A09487` | 5.62 | 25/50/75 | 0/25/75 |
| 03 | Moon haze | film grain | 5% lightness | `#3A404E` | `#A19D98` | `#E2D8C7` | `#747883` | `#232836` | `#747883` | 4.41 | `#A19D98` | 6.19 | 0/25/50 | 100/0/25 |
| 04 | Kyoto dusk | digits | 16 px | `#0A1633` | `#1E3D6E` | `#8294A8` | `#EBAE7E` | `#E66C27` | `#0A1633` | 17.87 | `#EBAE7E` | 8.64 | 25/50/75 | 0/25/75 |
| 05 | Harbor dawn | ring halftone | 13 px | `#0F1A30` | `#263953` | `#62687C` | `#B28887` | `#D9AB9E` | `#62687C` | 5.54 | `#D9AB9E` | 8.15 | 25/50/75 | 0/25/75 |
| 06 | Moss light | engraving | 3 layers at 9 px | `#DFE3D3` | `#A6B79C` | `#5D765D` | `#223225` | `#090D0A` | `#5D765D` | 4.98 | `#A6B79C` | 7.84 | 0/25/50 | 75/50/25 |
| 07 | Yuzu grove | triangle dots | 18 px | `#F3EFD2` | `#E9DEA1` | `#CFC770` | `#99A454` | `#5B6E3B` | `#5B6E3B` | 5.62 | `#99A454` | 6.19 | 25/50/75 | 100/75/50 |
| 08 | Aurora field | LED matrix | 13 px | `#8AAEDB` | `#9BC79F` | `#487F48` | `#0F271A` | `#050807` | `#487F48` | 4.77 | `#9BC79F` | 8.78 | 0/25/50 | 75/50/0 |
| 09 | Sage horizon | hex dots | 13 px | `#0E1A31` | `#2B4872` | `#7C9FC4` | `#9DBB87` | `#6F9658` | `#2B4872` | 9.24 | `#9DBB87` | 7.85 | 25/50/75 | 0/25/75 |
| 10 | Kelp forest | fluted glass | 14 px | `#08130F` | `#15332F` | `#51664D` | `#A5A36E` | `#E3D7A4` | `#51664D` | 6.25 | `#A5A36E` | 6.40 | 25/50/75 | 0/25/75 |
| 11 | Low tide | wave lines | 14 px | `#C8D5C7` | `#86B1AC` | `#3E767E` | `#173C4A` | `#0A1A24` | `#3E767E` | 5.13 | `#86B1AC` | 7.06 | 0/25/50 | 75/50/25 |
| 12 | Fuji morning | contour bands | 5.5% lightness | `#F4EAE2` | `#ECC8B8` | `#C0B7BE` | `#7989A7` | `#3E5079` | `#3E5079` | 7.99 | `#C0B7BE` | 8.54 | 25/50/75 | 100/75/25 |
| 13 | Snow country | ascii | ramp `.:-=+*#%@` | `#D6DADF` | `#C7CDD4` | `#9BA2AC` | `#59606B` | `#252A32` | `#59606B` | 6.34 | `#9BA2AC` | 6.48 | 0/50/75 | 100/75/25 |
| 14 | Lantern dusk | braille | 7 px | `#28344F` | `#65637A` | `#C1AC9A` | `#BDA6A3` | `#8E939E` | `#65637A` | 5.80 | `#C1AC9A` | 7.65 | 25/50/75 | 0/25/50 |
| 15 | Tottori dunes | mezzotint | 4 px | `#1A2B4A` | `#476285` | `#B2B4AF` | `#CCA371` | `#A9733F` | `#476285` | 6.26 | `#B2B4AF` | 7.97 | 25/50/75 | 0/25/75 |
| 16 | Autumn ridge | diamond dots | 13 px | `#24160F` | `#5D2E1C` | `#A45631` | `#D38D5C` | `#EAC08C` | `#A45631` | 5.31 | `#D38D5C` | 6.14 | 25/50/75 | 0/25/75 |
| 17 | Persimmon haze | Bayer dither | 8x8 at 5 px | `#C4CCD3` | `#D3BEB8` | `#E0A68F` | `#E28058` | `#D45530` | `#D45530` | 4.08 | `#E0A68F` | 7.95 | 0/50/75 | 100/75/25 |
| 18 | Plum ember | pixel dither | 10 px | `#2A0E16` | `#8F302B` | `#BB866C` | `#8CBBC4` | `#D8D3DC` | `#8F302B` | 8.00 | `#8CBBC4` | 7.95 | 25/50/75 | 0/25/75 |
| 19 | Shrine gate | CRT scanlines | 18 px | `#10121E` | `#2D1827` | `#7C2D32` | `#C57B71` | `#E2D3CE` | `#7C2D32` | 9.22 | `#C57B71` | 5.12 | 25/50/75 | 0/25/75 |
| 20 | Red horizon | halftone | 14 px at 45° | `#0C0B0C` | `#7A2621` | `#D7585E` | `#EEB0BD` | `#C2C6CD` | `#D7585E` | 3.86 | `#D7585E` | 4.32 | 25/50/75 | 0/25/75 |

The picker offers 21 entries: "Follow System" and these twenty. The System entry
is the macOS accent itself (`#007AFF` light, `#0A84FF` dark as the prototypes
render it).

Three light accents and one dark accent fall below 4.5:1 - 03 at 4.41, 17 at
4.08 and 20 at 3.86 in light, and 20 at 4.32 in dark - and are therefore tints
rather than text colours. The design states the ratios; it does not state the
rule that chose the stops, nor what a tint-only accent does for text drawn in it.
See [Not defined](#not-defined-by-this-design).
