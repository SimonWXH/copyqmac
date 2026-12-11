# CopyQ Mac Design System

The design decisions behind CopyQ Mac's interface, written for people and
agents working on it: which tokens exist, when a surface uses a system colour
and when it uses the theme accent, and the numbers the settled design fixes.
It describes the rules the interface follows; `app/DesignTokens.swift` holds the
values those rules resolve to, and `docs/architecture.md` holds the
implementation facts around them.

Language: English, like the rest of `docs/`.

## Status of planned work

Not all of this is in the app yet. A section that describes behaviour still to
be built carries one `Status: planned` line naming its batch, and everything
else describes the code as it is.

One PR does one thing. Two pairs stay together because the captain settled
them that way: PR2 carries the first-page rename with the layout removal, since
both edit the same settings window, and PR3 carries per-tab icons with the
sidebar rebuild, since the icon slot is part of the rebuilt row. The number of
workers stays low by running several one-thing PRs in sequence on the same
worker:

- PR2, batch 2: one arrangement, the top-tabs layout and its picker removed,
  `windowLayout` read-only compatibility, `windowLayoutChoice` dropped, the
  first settings page renamed General, both READMEs updated.
- PR3, batch 3: the sidebar rebuild and per-tab icons.
- PR4, batch 4: the theme palettes and the accent they resolve to.
- PR5, batch 4: the pin redesign with its scrollbar gutter, drawn in the
  theme accent.
- PR6, batch 5: Capture pause.
- PR7, batch 5: `⌃⇥` cycling.
- PR8, batch 6: Remove Item Style.

Four workers, each running their PRs in sequence: W1 takes PR8, W2 takes
PR2 then PR3, W3 takes PR4 then PR5, and W4 takes PR6 then PR7.

`README.md` and `README_CN.md` describe the one shipped arrangement, the
sidebar with its inspector; the top-tabs layout they named before PR2 is gone.

## Token layers

`app/DesignTokens.swift` lives in `app/`, not `core/`, because resolving a
colour or a font needs AppKit. It is not an inventory of candidates: one entry
per value the interface draws, removed when nothing uses it.

| Group | Members | Use |
| --- | --- | --- |
| `Colors` | `label`, `windowBackground`, `destructive`, `notice`, `hover`, `hoverPressed` (`hoverNSColor`, `hoverPressedNSColor`, `selectionNSColor`, and `accentColor(for:colorScheme:increaseContrast:)` for call sites that resolve a colour themselves) | Foreground and emphasis colours |
| `Surface` | `contentBackground`, `cardBackground`, `separator`, `badgeBackground`, `dividerOpacity`, `dividerStrongOpacity` | Backgrounds and hairlines |
| `ControlMetrics` | `minHitTarget`, `minHitWidth`, `minHitHeight`, `compactHitTarget`, `toolbarControlSize` (28), `sidebarHeaderHeight` (32), `iconLarge` (30), `borderWidth` (1) | Hit regions and control sizes |
| `Spacing` | `hairline` 1, `xxSmall` 2, `xSmall` 4, `compact` 5, `small` 6, `medium` 8, `card` 10, `large` 12, `xLarge` 16, `xxLarge` 20 | The spacing scale |
| `Radius` | `topLevel` 12, `card` 10, `panel` 8, `media` 6, `tag` 5 | Corner radii |
| `Typography` | `title3`, `headline`, `subheadline`, `body`, `callout`, `caption`, `caption2`, `monospaced`, `previewLineSpacing` (3), plus `defaultBodyFont`, `resolveItemListFont(preference:)`, `resolveEditorFont(preference:)` | Text styles only; window chrome stays on system fonts |
| `Motion` | `hoverDuration` 0.12, `pressDuration` 0.08, `panelToggleDuration` 0.18, `pressScale` 0.97 | Interaction timing |

Rules:

- **System semantic colours first.** `label`, `windowBackground`,
  `contentBackground`, `cardBackground`, `separator`, `hover`, and `hoverPressed`
  resolve from AppKit's dynamic colours, so light, dark, and Increase Contrast
  work without a second palette. Never hard-code their values.
- **One colour, one meaning.** `destructive` is red and `notice` is orange and
  neither follows the theme; the theme accent never stands in for an error or a
  warning.
- **The accent layer is themeable; the base surfaces are not.** Theme colours
  change selection, focus, tinted icons, the pin, drag outlines, and the
  translucent tint the card list paints behind its cards. Window and content
  backgrounds stay on system colours; that tint is alpha over them, never a
  replacement.
- **New values are added, not inlined.** A surface that needs a colour, spacing,
  radius, or text style that the tokens do not have adds one member (with a
  comment naming the reason); it does not write a literal that the next surface
  will copy.

## Theme colours

Status: shipped in batch 4 (PR4); Settings exposes the palette picker and
`Colors.accentColor(for:colorScheme:increaseContrast:)` resolves to the active
palette's derived accent (or `Color.accentColor` while following the system).

`Preferences.theme` (the appearance policy: system, light, dark) and the theme
palette are different settings. The palette chooses the **accent** colour inside
the app; the system appearance still decides light or dark.

- **Default: follow the system accent.** The palette setting starts as the
  system accent (`Color.accentColor`, the user's System Settings choice). HIG
  expects sidebar icons and selection to follow that choice, so the app must not
  override it until the user picks a palette.
- **All twenty palettes are selectable**, alongside following the system
  accent: the twenty transcribed from the reference set, *Indigo hour* through
  *Red horizon*. They cover a dark-to-light ramp, a mid-tone accent, and a
  light-to-dark ramp, so the derivation rules below are exercised in both
  directions.
- **A palette is a 5-stop textured gradient; the interface uses flat colours.**
  Each palette carries its 0/25/50/75/100% sRGB stops, one texture, and that
  texture's parameter (Appendix A): a pixel period where the texture is
  periodic, a lightness where it is a grain or band texture, and a character
  ramp for the ASCII one. Outside the settings swatch, which is the only place
  the whole ramp is drawn, the interface samples the stops as flat colours - the
  derived accent pair and the three stops "The item card" names for the card
  list's canvas, hover, and selection gradients. The texture appears **only in
  the settings swatch** that identifies the palette; it never enters the
  interface, because a 4-18 pt period reads as noise at 1 pt stroke and 11 pt
  icon sizes, and it would make one colour mean different things on different
  surfaces.
- **Derivation, per palette, for both appearances.** The light accent is the stop
  with the highest contrast against the light window background the app draws
  (`#FFFFFF`, `NSColor.windowBackgroundColor` on macOS 26) that falls inside
  [4.5:1, 9:1]; the dark accent is the stop with the highest contrast against the
  dark background (`#1E1E1E`) inside the same band. 4.5:1
  is WCAG AA for normal text, and 9:1 is the ceiling that keeps an accent a
  colour rather than near-black or near-white. When no stop lands in the band,
  the fallback takes the stop whose contrast is closest to the band and prints
  that stop's measured ratio, which then sits outside the band; two stops
  equally close resolve to the higher-contrast one. Worked examples from three
  of them:

  | Palette | Light accent | Contrast | Dark accent | Contrast |
  | --- | --- | --- | --- | --- |
  | Indigo hour | `#826897` | 4.80:1 | `#DBA29E` | 7.68:1 |
  | Kyoto dusk | `#0A1633` | 17.87:1 | `#EBAE7E` | 8.64:1 |
  | Moss light | `#5D765D` | 4.98:1 | `#A6B79C` | 7.84:1 |

  Kyoto dusk is the one collision case: its closest stop against white, the warm
  `#E66C27` at 3.21:1, would read as `Colors.notice`, so its light accent is
  `#0A1633`, the highest-contrast stop in that palette that does not collide
  with a semantic colour.

  An accent below 4.5:1 is a tint only (3:1 is the floor for non-text UI); text
  drawn in an accent colour uses the palette's darkest stop instead, or `label`
  when even that stop is under 4.5:1.
- **Selection fill and ring.** The list selection is the two-tone translucent
  gradient and the 1 pt inner accent ring described in "The item card", with
  half its accent weight in a non-key window. Text stays `label`, so selection
  never trades away text contrast.
- **Increase Contrast.** Resolve the accent towards `label` by 20% while the
  system's Increase Contrast setting is on.

Tokens that exist today keep their meaning:

| Token | Value |
| --- | --- |
| `Colors.accentColor(for:colorScheme:increaseContrast:)` | the resolved theme accent, or `Color.accentColor` while the palette follows the system |
| `Colors.textAccentColor(for:colorScheme:increaseContrast:)` | the accent when it clears 4.5:1, else the palette's darkest stop, else `label`; published as `ThemeAccent.textColor` for text drawn in the accent |
| `Colors.notice` | unchanged orange |
| `Colors.destructive` | unchanged red |
| `Surface.*`, `Typography.*`, `Spacing.*`, `Radius.*` | unchanged |

The item list's selection is not a token: the row view resolves the
two-tone gradient and the 1 pt inner ring that "The item card" specifies
straight from the canvas colour and the palette.

Where the accent has to reach: the window roots publish a resolved `ThemeAccent`
through `.themeAccent(paletteID:colorScheme:increaseContrast:)`, which also sets
the tint, and every SwiftUI surface that draws the accent reads it from the
environment (`@Environment(\.themeAccent)`) - the sidebar row's icon and drop
outline, the inspector's tag and pin, the editor toolbar, the settings rows, and
the tab-icon picker. Surfaces that draw text in the accent read
`ThemeAccent.textColor` instead - the inspector's content-kind tag and the
banner's action title - so a tint-only accent never carries text. Reading it
from the environment is what makes a palette change repaint a surface that is
already on screen. Resolving the accent from a mutable global could not: the
value was always right, but nothing invalidated the views that had already
drawn with it. The item list draws its own row selection (an `NSTableRowView`
subclass), because a themed fill is not expressible through
`selectionHighlightStyle`, and hands its AppKit-hosted cells the same
`ThemeAccent`; the sidebar takes its `List` selection from the same tint.
The hot-key recorder's recording state cannot take a `.tint`, so it reads
`Colors.selectionNSColor`, which resolves the same accent per appearance that
the row view draws with.
The notice banner is an AppKit host as well, so its informational symbol tint
takes the accent and its action title takes the text-safe accent the
item list hands it, and permission and warning notices keep `notice`. The menu
bar item stays monochrome and template.

The full twenty-palette table is Appendix A. Everything else in this document
uses Indigo hour's accents as the example.

## Window chrome

The window is one canvas: a floating sidebar card at the leading edge, the list
column beside it, and the inspector as a column of its own at the trailing
edge.

- **Window surface.** The main window body is frosted glass over the desktop:
  an `NSVisualEffectView` (`.windowBackground` material, behind-window
  blending, emphasized, always active) under a tint of the window background
  — 72% in light appearance, 66% in dark
  (`Colors.resolvedGlassWindowBackgroundNSColor`) — approximating the
  prototype's `blur(36px) saturate(1.55)` over a 72%/66% window surface; the
  blur amount and saturation are the system's, not parameters. The window
  keeps the standard macOS window shape and corner; top-level plates inside
  it use `Radius.topLevel` (12 pt). The body is the darkest of the three
  translucent layers — window surface, then the list canvas gradient over
  it, then the item-card plates over the canvas — in both appearances, and
  the desktop shows through only as this blurred surface. In the current
  8 pt-inset geometry the exposed window strip beside the sidebar card sits
  inside the card's shadow, so the layer test can only verify canvas below
  card there. With the system's
  Reduce Transparency on, the effect view hides, the tint is opaque, and
  the window itself is opaque; the layer order is unchanged. Text colours
  do not move, so text keeps the contrast it had against the same surfaces.
- **The sidebar is a floating card.** It keeps an 8 pt leading and bottom
  inset and a 10 pt corner radius, so it reads as a plate inside the window
  rather than a column cut out of it. Its trailing edge meets the detail
  column flush, with no trailing inset. The header row starts at the
  window's top edge and is 32 pt tall, so its 28x28 New Tab and collapse
  buttons centre on the traffic lights' real centre, 16 pt below the top. While the card is shown, the
  collapse button carries its pressed state (accent icon over the hover
  fill); collapsed, the same button in the toolbar is plain. Collapsing the
  card hands the whole width to the detail column.
- **The sidebar resize handle.** The card's trailing edge meets the detail
  column flush: `SidebarResizeHandle` holds no separator slot and draws no line
  at rest. Its 8 pt transparent hot zone (`Spacing.medium`) is the detail
  column's own leading 8 pt and runs that column's full height, so it sits
  beside the card without covering the tab list's trailing scrollbar gutter;
  the sidebar's occupied width stays the card plus its leading inset. A 2 pt accent indicator (`Radius.tag`, 48 pt tall) appears in
  the strip's leading edge only while hovered or dragged. Dragging renders
  each frame clamped to 160–300 pt, and the settled width is written to
  `preferences.sidebarWidth`, which the card and the inspector's available
  width follow.
- **The toolbar lays out over the list column only.** The window's content
  runs behind the title bar (`.fullSizeContentView`), and the list column's
  own 48 pt toolbar holds its two-line title block, the capsule filter field
  with the scope picker, and the inspector toggle at its trailing edge. Nothing
  of the toolbar crosses the sidebar card or the inspector.
- **The inspector is a full-height column.** It starts at the window's top
  edge, so its metadata block needs no toolbar above it, and an
  `InspectorResizeHandle` draws the permanent 1 pt separator between it and the
  list column, 2 pt in the accent while hovered or dragged. Its surface and
  hot zone are in [Inspector](#inspector).
- **The list column owns the notice strip.** A translucent capsule floats at
  the bottom centre of the list column: the backup export's progress while a
  backup runs, or the last failure with its dismiss control until the user
  dismisses it. When both are present the failure wins.
- **The old chrome is gone.** There is no continuous full-height sidebar
  column, no sidebar boundary hairline, and no bottom status bar.

## Sidebar

The style reference for this rebuild is NetNewsWire's sidebar (intent item 3).
The design of record departs from that reference's most visible trait on
purpose: it is one flat list of tabs, with no groups and no section headers,
because the only meaningful partition would be sync state and reordering must
not change sync settings.

- **Structure.** A SwiftUI `List(selection:)` with `.listStyle(.sidebar)`: the
  system draws keyboard navigation, scrolling, and the reorder gap indicator.
  Rows are custom `Label`-style content inside that list, not a custom list.
- **Row metrics.** Each row's band is 34 pt: a 32 pt pill with the design's
  2 pt of air between two neighbouring pills, and the pill sits 8 pt from the
  card's edge on both sides. The row content is the pill itself, and it pads
  10 pt at both sides: 16x16 pt icon slot holding a 12 pt regular symbol in the
  accent colour, switching to the label colour while its row is selected; 8 pt
  between icon and name; name at 13 pt in regular weight; trailing count at
  11 pt with `.monospacedDigit()` in `.secondary`, no capsule or badge
  background.
- **How the list gets those figures.** The row sets `.frame(height: 32)` and the
  list carries the rest through `listRowInsets`: 1 pt above and below, which is
  the 2 pt gap split between neighbours, and −8 pt at both sides because
  `.sidebar` insets every row 16 pt on its own and the design puts the pill 8 pt
  from the card. The row therefore paints into the list's own row inset, past
  the cell the table allocates it: the cell frame stays 16 pt in and the pill's
  edges only appear in rendered pixels, which is what the row layout suite
  measures.
- **Selection.** The row paints its own accent pill (32 pt tall, 8 pt radius,
  the same `pillShape` the hover fill and the drop outline draw) as a two-stop
  gradient. For `.system` both appearances use the resolved macOS
  accent: the accent itself to the accent lightened 30% toward white, at 28% to
  24% in dark mode and 20% to 16% mixed over white in light mode. A named
  palette uses its `grad-start` to `grad-end` stops at 28% to 24% in dark mode
  and 18% to 15% over white in light mode. The list's native selection band is
  turned off (`selectionHighlightStyle == .none`), so the pill is the only
  selection fill. The selected row bolds its name and switches its icon to the
  label colour.
- **Long names.** `.lineLimit(1)` with `.truncationMode(.tail)` plus
  `.help(tab.name)` for the full name; the count keeps its trailing position
  (`.fixedSize()` on the count, layout priority on the name).
- **Reorder.** `.onMove` reports the move; tabs keep their model order, and a
  completed drag must leave every row filling the column width.
- **Dropping entries.** A row accepts the internal entry drag and shows a static
  2 pt accent outline in the pill's own shape (8 pt radius, 32 pt tall) only
  while `canMoveSelection` is true. No animation.
- **Capture state.** The capture tab's default icon is
  `arrow.down.to.line`; because a tab can replace its icon, capture state is also
  shown by the row's context menu checkmark on "Use as Capture Tab" and by the
  row's accessibility label ("capture tab"), never by colour alone.

## The item card

The item list is a column of cards. Each `NSTableRowView` still spans its full
row - that is what AppKit lays out and what the row-height policy measures - and
the card is the plate the row view draws inside those bounds.

- **Plate.** The row's bounds inset by 10 pt at the sides (`Spacing.card`) and
  2 pt above and below (`Spacing.xxSmall`); the 2 pt at each edge is the 4 pt gap
  between two cards. Corner radius 10 pt (`Radius.card`), no border, and a 1 pt
  specular line along the top edge (white at 42% light / 10% dark, or 55% on
  a selected `.system` light card). The fill is translucent: in light mode,
  the window surface at 66% for `.system` and 64% for named palettes; in dark
  mode, `CanvasText` at 6%. Both fills only lighten the list canvas, which is
  what keeps the plate the brightest of the window, canvas and card layers over
  the glass. The dark fill used to premix `CanvasText` 6% over the window
  surface at 38%; over the frosted-glass canvas that premix measured darker
  than the canvas it covers, so the card stopped reading as a plate.
- **Canvas.** The scroll view paints the surface the cards sit on so the
  window's glass still shows through. For `.system`, it draws a 180-degree
  two-stop gradient - accent 5% to 4% over window surface 52% to 48% in light
  mode, and accent 12% to 9% over window surface 48% to 44% in dark mode. For
  the twenty named palettes, it draws a 180-degree three-stop gradient from the
  palette's `grad-start` / `grad-mid` / `grad-end` stops: 7% / 7.5% / 13%
  over window surface 54% / 50% / 50% at 0% / 50% / 100% in light mode, and
  40% / 18% / 11% over window surface 46% / 44% / 44% at 0% / 55% / 100% in
  dark mode. The table's own background, grid, and alternating row colours are
  all off, so the margins and the gaps show that tint.
- **Palette stops.** A named palette's `grad-start` / `grad-mid` / `grad-end`
  are three of its five Appendix A stops, chosen per palette and appearance.
  In light mode, Moon haze, Moss light, Aurora field, and Low tide use stops
  0 / 1 / 2; Snow country and Persimmon haze use 0 / 2 / 3; every other palette
  uses 1 / 2 / 3. In dark mode, Moon haze uses 4 / 0 / 1; Moss light and Low
  tide use 3 / 2 / 1; Yuzu grove uses 4 / 3 / 2; Aurora field uses 3 / 2 / 0;
  Fuji morning, Snow country, and Persimmon haze use 4 / 3 / 1; Lantern dusk
  uses 0 / 1 / 2; every other palette uses 0 / 1 / 3.
- **Spacing.** `intercellSpacing` stays zero: AppKit puts intercell spacing
  *inside* a row view, around the cell, which makes the measured content height
  disagree with the row height. The gap is part of the plate's own inset, and
  the row content adds the same 2 pt to its vertical padding so
  `preferredHeight` still equals `rect(ofRow:).height`.
- **Content.** Top aligned: the type thumbnail leading, the preview and metadata
  in the centre, and the pin with the item's number in the top-right corner. The
  text column leaves the corner block's width (16 pt slot, 4 pt gap, 28 pt
  number slot) free, so a narrow list truncates the metadata instead of
  squeezing the preview into one word per line. On a selected card the number
  uses the primary label colour at semibold weight.
- **Selection.** A 135-degree two-tone translucent gradient: for `.system`,
  the resolved system accent 22% to that accent lightened 30% toward white at
  20% over window surface 86% to 84%, so the plate follows the macOS accent
  colour; for the twenty named palettes, `grad-start` 26% to `grad-end` 36%
  over window surface 80% to 78% in light mode, and `grad-start` 52% to
  `grad-end` 30% over window surface 62% to 58% in dark mode (with half accent
  weight when inactive).
  The fill clips below the 1 pt top specular line, and is framed by a 1 pt inner
  accent ring (62% `.system`, 58% named light, 68% named dark; 38% when
  inactive). Because the row view bounds clip at the 2 pt bottom margin, the
  prototype's drop shadow (`0 2px 8px` accent 16% light / `0 4px 12px` black
  32% dark) is clamped to `0 1px 1px` so it survives the row seam without
  clipping. The cell keeps the normal label colours
  (`interiorBackgroundStyle == .normal`): the fill is a tint, not a solid
  highlight, so white text would not read.
- **Hover.** An `NSTrackingArea` over the plate (rebuilt only when `cardRect`
  changes) draws the accent at 10% (light) or 15% (dark) for `.system`, and
  `grad-mid` 13% (light) or `grad-end` 13% (dark) for named palettes; the
  margin around the card does not light it up, and a recycled row resets to no
  hover.
- **Pointer.** Only the plate is the row. A click in the margin, in a gap,
  outside a rounded corner, or in the scroll view's 17 pt scroller gutter
  (outside the table and not on the scroller itself) is a canvas click: it
  clears the selection and takes the window's focus, never selects the row the
  pointer is beside, and never starts a drag session. A right click in the row's
  margin or gap offers the empty-area menu and leaves the selection alone.
- **Pin.** SF Symbol `pin.fill`, 11 pt semibold, in the theme accent, in a fixed
  16 pt slot to the left of the item's number. On a pinned row it is a button
  that toggles the pin, with a 24 pt click region centered on the slot that covers
  the gap and ends at the number's leading edge; the button consumes the click,
  so pressing it neither selects nor activates the row.
- **Drag.** The drag image is the whole plate with the cell's content in it,
  rendered from the row view's card rect, not just the text and icon.

## Inspector

The trailing column of the main window: the selected entry's metadata block at
the top, a scrollable preview, and the note editor below it. The column's
width clamps, the split ratio's bounds and persistence, and the divider's drag
mapping are implementation facts, so
[Architecture](architecture.md#ui-composition) owns them; this section owns
the numbers a reader sees.

- **Leading edge.** `InspectorResizeHandle` lays out in the separator's own
  1 pt slot and draws the boundary hairline there: 1 pt in
  `Surface.separator` at rest, 2 pt in the accent while hovered or dragged.
  Its 8 pt hot zone (`Spacing.medium`) starts at that hairline and is biased
  wholly into the inspector: the layout reclaims the 7 pt overhang with a
  negative trailing padding, so the handle still occupies the 1 pt slot while
  its gesture, hover area, and `resizeLeftRight` cursor sit on the inspector's
  side. Nothing of the hot zone may cross into the list column: the item
  list's trailing 17 pt overlay scroller gutter
  ([the scrollbar gutter](#the-scrollbar-gutter)) stays live for clicks and
  scrolling and keeps the arrow cursor. `WindowLayoutTests` observes the same
  boundary independently, asserting that the item list's scroll view ends one
  1 pt separator slot before the inspector column. The price of biasing the
  hot zone this way is accepted: it sits above the inspector's content, so the
  leading 7 pt of the horizontal split divider's band resize the column
  instead of the split.
- **Background.** The column paints `.ultraThinMaterial` over a low-saturation
  vertical gradient, so it reads as part of the window's glass rather than a
  grey panel. The desktop reaches it only through the window's blurred
  surface (see **Window chrome**): its gradient sits over that translucent
  window surface, never over the raw desktop, and with Reduce Transparency
  on the surface behind it is opaque again. A named palette uses its three
  list stops (the ones in
  **The item card**): light mode `grad-start` 5%, `grad-mid` 5.5%, `grad-end`
  10% over the window background at 64% / 60% / 60% at 0 / 0.5 / 1; dark mode
  the same stops at 32% / 15% / 9% over it at 54% / 50% / 50% at 0 / 0.55 / 1.
  `Follow system` (the palette picker's default) uses the resolved accent to
  the end stop of the system selection gradient instead: light 4% and 3.5%
  over the background at 66% and 62%, dark 10% and 7% over it at 56% and 52%.
  Saturation stays low because the column is chrome around content, not a
  second canvas.
- **Metadata block.** 8 pt vertical and 10 pt horizontal padding
  (`Spacing.medium` and `Spacing.card`). The type tag is a 5 pt-radius
  (`Radius.tag`) fill of the accent at 12% with its text in
  `ThemeAccent.textColor`; a pinned entry adds the item row's pin marker in the
  accent, carrying a localized "Pinned item" help and accessibility label. A
  hairline divider separates the block from the split column below it, drawn
  only while an entry is selected, and at the stronger
  `Surface.dividerStrongOpacity` (0.65), because the 0.35 section-divider value
  vanishes over the tinted column.
- **Preview.** The pane fills the share above the split divider and scrolls its
  own content, inset 10 pt (`Spacing.card`): text gets 3 pt extra leading
  between wrapped lines (`Typography.previewLineSpacing`), a file list 4 pt
  between rows, and an image is centred in the same inset.
- **Split divider.** Its geometry, drag mapping, and pane minima are
  [Architecture](architecture.md#ui-composition)'s; the design facts on top of
  them are the grip's colour - `separatorColor` at 60% at rest,
  `secondaryLabelColor` while hovered or dragged - and the affordances that
  make the reset discoverable: the view is an accessibility splitter whose
  label and tooltip read "Drag to resize; double-click to reset" in the
  interface language.
- **Note pane.** A glass plate on `Radius.panel` (8 pt): `.ultraThinMaterial`
  plus a translucent tint (light: the window background at 56%; dark: the
  label colour 5.5% over that background at 42%), a 1 pt border mixed toward
  white over `separatorColor` (42% light, 16% dark), and, while the editor has
  focus and an entry is selected, an accent border with a 2 pt accent halo at
  40% outside it. With no selection the pane draws at half opacity and the
  editor is disabled; an empty note shows a tertiary "Add a note… (⌘E)"
  placeholder at the editor's font, offset by its first-line headroom and by
  `Spacing.compact` (5 pt), the editor's default line fragment padding, so it
  starts on the first glyph's edge, and the placeholder never takes a click.

## The scrollbar gutter

The overlay scrollbar floats over the list's trailing edge. The list's scroll
view adds a right content inset equal to
`NSScroller.scrollerWidth(for: .regular, scrollerStyle: .overlay)` (17 pt on
macOS 26) **only while `scrollerStyle == .overlay`**; the legacy style already
reserves that column, so adding both would double the gap. The card's number
and pin sit inboard of that inset: the number's slot ends at `trailingPadding`
(the 10 pt canvas margin plus the plate's 10 pt interior padding), and the pin
ends a slot and a gap before it, so the pin clears the viewport's trailing edge
by 20 + 28 + 4 + 17 = **69 pt**, leaving at least 16 pt of visual room beyond the
drawn scroller knob. The inspector's resize hot zone stops at the boundary and
never covers this column ([Inspector](#inspector)).

## Tab icons

- Each tab stores an optional SF Symbol name on the tab; `nil` means the
  default: `arrow.down.to.line` for the capture tab, `tray` for every other tab.
- The picker offers a curated whitelist of 24 SF Symbols in a 6x4 grid plus a
  "Default" entry, opened from a 20 pt icon button in front of the tab name in
  Settings ▸ Tabs. An unknown or unavailable symbol falls back to `tray`.
- Icons are **local only**: a CopyQ sync folder has no tab metadata (one folder
  is one tab, item files only), so an icon never leaves the machine and two
  machines may show different icons for the same synced tab.
- The capture tab may change its icon. See the capture-state rule in the sidebar
  section for how the state stays legible.
- A planned extension for a later version, not part of this schema: fall back to
  CopyQ's own icon library for a tab whose SF Symbol choice has no Apple
  equivalent.

## Settings window

The four panes, their order, and their symbols ship today, with the first pane
named General (`gearshape`); the theme colour and accent palette controls in
General ship in batch 4 (PR4).

- **Glass surface.** The settings body is frosted glass over the desktop like the
  main window's: the shared `GlassWindowBackground` puts an `NSVisualEffectView`
  (`.windowBackground` material, behind-window blending, emphasized) under a
  tint of the window background at 74% in light appearance and 68% in dark
  (`Colors.resolvedGlassWindowBackgroundNSColor`; the prototype's
  `.settings-window` states those two percentages, two points above the main
  window's). The pane's canvas sits on the glass - the prototype's `.prefs-body`
  gradient, theme stops at 4% and 3.5% over the window background at 52% and 48%
  in light appearance, and 34% / 16% / 10% over 48% / 44% / 44% in dark - and the
  grouped form's plates sit on the canvas. The plates are the system's
  grouped-form material rather than a stated opacity: they read above the canvas
  in dark appearance and a hair below it in light appearance, as macOS grouped
  forms do; the controls stay above the plates, and every layer composites over
  the glass. With the system's Reduce Transparency on, the effect
  view hides, the tint and the window turn opaque, and no text sits over the
  desktop.
- Four panes in a preference-style toolbar: **General** (`gearshape`),
  **Tabs** (`square.on.square`), **Ignored Apps** (`hand.raised`), **Shortcuts**
  (`keyboard`). The window title and every toolbar label follow the selected
  pane.
- The first pane is General, not History: it holds appearance, theme colour,
  language, fonts, the item limit and per-item line limit, cross-tab search,
  activation behaviour, and launch at login. The API-key guard stays in Ignored
  Apps, where it ships, and both shortcuts stay in Shortcuts.
- Groups use the grouped form style: a section header, one rounded card per
  group, a short sentence-case detail line under each control that needs one.
- Options that rarely change belong here; options that affect one task belong in
  that task's surface.

## Motion

- No animation for the state changes people repeat dozens of times a day: the
  sidebar selection, the pin appearing, row height changes, and tab switching are
  instant. The system's own highlight is the feedback.
- Hover keeps `Motion.hoverDuration` 0.12: a pointer crossing a row is a soft
  state change rather than an action the user is committing to, so it may ease
  in instead of snapping.
- Pressed buttons use `Motion.pressScale` 0.97 and `pressDuration` 0.08.
- Drag targets use static outlines, never pulsing or scaling.
- Tooltips keep the system's timing; the app does not invent a delay.

## Accessibility

- State is never carried by colour alone: the pin has a symbol and a help label,
  capture state has a checkmark and an accessibility label, selection is a shape
  as well as a tint.
- Text contrast stays at or above 4.5:1; non-text UI at or above 3:1. The
  palette accents in this document are checked against the two window
  backgrounds for exactly that reason.
- Increase Contrast resolves the accent towards the label colour; Reduce
  Transparency makes each window's surface opaque (the frosted-glass bodies of
  **Window chrome** and the **Settings window** hide their effect view), leaves
  selection fills opaque, and keeps the main window's window/canvas/card and the
  settings window's window/canvas/plate layer order.
- Every icon-only control has an accessibility label and a tooltip. The label
  is a localized interface-language string, never the SF Symbol's name, and a
  header or toolbar button that also has a help tooltip passes the same string
  to both. A decorative glyph beside text - the search field's magnifier, the
  metadata row's disk, count, and clock icons, its separator dot - is hidden
  from accessibility rather than announced.

## Appendix A: the twenty palettes

The named ramps and their stop values were transcribed from Damir Sokolovsky's
(@heydamir) published set, https://x.com/heydamir/status/2127852614994075657, on
the captain's instruction, for design consistency. The accents and their ratios
are computed from those stops by the derivation rule above, with sRGB relative
luminance and the WCAG contrast formula; this appendix claims no original work.

Stops are sRGB at 0/25/50/75/100%. `L` and `D` are the derived light and dark
accents with their WCAG contrast against `#FFFFFF` and `#1E1E1E`.

The parameter column is the texture's own value: a pixel period where the
texture is periodic, a lightness for the grain and band textures, and the ASCII
ramp for the ASCII one. The batch-4 palette record stores exactly these values
for 03, 12, and 13, with no period invented for them.

| # | Name | Texture | Parameter | 0% | 25% | 50% | 75% | 100% | L | L ratio | D | D ratio |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 01 | Indigo hour | hatching | 11 px | `#23284F` | `#403D6E` | `#826897` | `#DBA29E` | `#F4C99E` | `#826897` | 4.80 | `#DBA29E` | 7.68 |
| 02 | Cedar smoke | flow lines | 12 px | `#1E1A17` | `#3A312A` | `#685B50` | `#A09487` | `#CFC6BA` | `#685B50` | 6.56 | `#A09487` | 5.62 |
| 03 | Moon haze | film grain | 5% lightness | `#3A404E` | `#A19D98` | `#E2D8C7` | `#747883` | `#232836` | `#747883` | 4.41 | `#A19D98` | 6.19 |
| 04 | Kyoto dusk | digits | 16 px | `#0A1633` | `#1E3D6E` | `#8294A8` | `#EBAE7E` | `#E66C27` | `#0A1633` | 17.87 | `#EBAE7E` | 8.64 |
| 05 | Harbor dawn | ring halftone | 13 px | `#0F1A30` | `#263953` | `#62687C` | `#B28887` | `#D9AB9E` | `#62687C` | 5.54 | `#D9AB9E` | 8.15 |
| 06 | Moss light | engraving | 3 layers at 9 px | `#DFE3D3` | `#A6B79C` | `#5D765D` | `#223225` | `#090D0A` | `#5D765D` | 4.98 | `#A6B79C` | 7.84 |
| 07 | Yuzu grove | triangle dots | 18 px | `#F3EFD2` | `#E9DEA1` | `#CFC770` | `#99A454` | `#5B6E3B` | `#5B6E3B` | 5.62 | `#99A454` | 6.19 |
| 08 | Aurora field | LED matrix | 13 px | `#8AAEDB` | `#9BC79F` | `#487F48` | `#0F271A` | `#050807` | `#487F48` | 4.77 | `#9BC79F` | 8.78 |
| 09 | Sage horizon | hex dots | 13 px | `#0E1A31` | `#2B4872` | `#7C9FC4` | `#9DBB87` | `#6F9658` | `#2B4872` | 9.24 | `#9DBB87` | 7.85 |
| 10 | Kelp forest | fluted glass | 14 px | `#08130F` | `#15332F` | `#51664D` | `#A5A36E` | `#E3D7A4` | `#51664D` | 6.25 | `#A5A36E` | 6.40 |
| 11 | Low tide | wave lines | 14 px | `#C8D5C7` | `#86B1AC` | `#3E767E` | `#173C4A` | `#0A1A24` | `#3E767E` | 5.13 | `#86B1AC` | 7.06 |
| 12 | Fuji morning | contour bands | 5.5% lightness | `#F4EAE2` | `#ECC8B8` | `#C0B7BE` | `#7989A7` | `#3E5079` | `#3E5079` | 7.99 | `#C0B7BE` | 8.54 |
| 13 | Snow country | ascii | ramp `.:-=+*#%@` | `#D6DADF` | `#C7CDD4` | `#9BA2AC` | `#59606B` | `#252A32` | `#59606B` | 6.34 | `#9BA2AC` | 6.48 |
| 14 | Lantern dusk | braille | 7 px | `#28344F` | `#65637A` | `#C1AC9A` | `#BDA6A3` | `#8E939E` | `#65637A` | 5.80 | `#C1AC9A` | 7.65 |
| 15 | Tottori dunes | mezzotint | 4 px | `#1A2B4A` | `#476285` | `#B2B4AF` | `#CCA371` | `#A9733F` | `#476285` | 6.26 | `#B2B4AF` | 7.97 |
| 16 | Autumn ridge | diamond dots | 13 px | `#24160F` | `#5D2E1C` | `#A45631` | `#D38D5C` | `#EAC08C` | `#A45631` | 5.31 | `#D38D5C` | 6.14 |
| 17 | Persimmon haze | Bayer dither | 8x8 at 5 px | `#C4CCD3` | `#D3BEB8` | `#E0A68F` | `#E28058` | `#D45530` | `#D45530` | 4.08 | `#E0A68F` | 7.95 |
| 18 | Plum ember | pixel dither | 10 px | `#2A0E16` | `#8F302B` | `#BB866C` | `#8CBBC4` | `#D8D3DC` | `#8F302B` | 8.00 | `#8CBBC4` | 7.95 |
| 19 | Shrine gate | CRT scanlines | 18 px | `#10121E` | `#2D1827` | `#7C2D32` | `#C57B71` | `#E2D3CE` | `#7C2D32` | 9.22 | `#C57B71` | 5.12 |
| 20 | Red horizon | halftone | 14 px at 45° | `#0C0B0C` | `#7A2621` | `#D7585E` | `#EEB0BD` | `#C2C6CD` | `#D7585E` | 3.86 | `#D7585E` | 4.32 |

Where the fallback applied (03, 09, 17, 19, 20 in light, 20 in dark) the printed
ratio is the measured contrast of the chosen stop, so it can sit outside the
band: Sage horizon's light `#2B4872` measures 9.24, the nearest stop above it,
and Persimmon haze's light `#D45530` measures 4.08, the nearest below it. Kyoto
dusk's light accent is the collision replacement above, not a fallback.

Accents below 4.5:1 (03 and 17 in light at 4.41 and 4.08, 20 in light at 3.86
and in dark at 4.32) are tints only. Text in a tint-only palette uses the
palette's darkest stop when that stop clears 4.5:1; where it does not (17's
darkest stop measures 4.08:1), text uses `label`, the same rule the selection
fill already follows.
