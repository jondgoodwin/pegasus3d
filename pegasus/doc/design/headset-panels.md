# Headset panels

`[built]` (xrpanel.cone, xrscreens.cone; row W523 for the density and the mips)

The headset's screens (menu, sheet, portal, keyboard, the inspector's panels) are `KitSurface`s drawn as textures on flat
planes in the world, after the world and with no depth test. This note holds the two decisions about how they look.

## Size by angle

A panel is laid out in layout pixels, and each layout pixel is a fixed angle at the eye (`XR_DEG_PER_PX`, 0.095 degrees; the
sheet uses 0.105). A panel's size in metres is its distance times that angle, so body text is about 1.4 degrees high and a
button or key at least 4 degrees across wherever the panel is put. Every hit rectangle is in layout pixels
(`KitSurface.hitAt`) and does not change with anything below.

## Texture density follows the display

The texture is not drawn at one texture pixel to a layout pixel. At session start the renderer reads view 0's recommended
swapchain width and its horizontal field of view from OpenXR, and takes the display's pixels per degree
(`xrDisplayPxPerDeg`, for example 2064 px over 104 degrees is 19.85 px/deg). Each panel's KitSurface is drawn at scale

    s = displayPxPerDeg * XR_DEG_PER_PX, clamped to [1, 4]      (xrPanelScale)

so a layout pixel covers about `s` texture pixels, which is about one display pixel each, and text is sharp. Sizes by angle
and hit rectangles are unchanged: only the texture's pixel count rises (about `s` squared). The figure is read, never a
constant, and printed once as `xr: display N px/deg, panel scale S`. When the runtime gives no usable width or field, the
scale is 1. `PEGASUS_PANEL_SCALE_PCT` (190 is 1.9) sets the scale for `--panel-proof` only.

## Panel textures are mipmapped

Each panel texture has a full mip chain, rebuilt after every re-render of the panel (`Kit.makeMips`, surface.cone), and is
sampled with a trilinear sampler, anisotropic as far as the device allows (`panelSampler`). Text seen smaller or at an angle
is filtered from the right level instead of being sampled sparsely, so it does not flicker. A panel holds two textures: the one
the vector renderers draw into, and the chain (its copy with the levels below, a third more). Each panel prints one line once (`xrpanel: <name>
texture W x H at scale S, L levels, B bytes`).

Checks: `checkXrPanels` (the scale from a view configuration and the clamp's ends, body text's texture pixels against its
display pixels, the panels' levels, the sampler).

## Pictures in a panel (the toolkit, `surface.cone` and `picture.cone`)

`KitSurface.image(path, x, y, w, h, round)` puts a picture in a rectangle given in points, as the other shapes are placed. The
toolkit draws a picture; which picture to show belongs to the caller. `round` crops the picture's middle square to its inscribed
circle with an antialiased edge (the crop is made once, in the texels, with a full mip chain made on the CPU), so the picture is
sharp at the panel's density and smooth when shown smaller. Pictures are drawn after the shapes and Regular text and under the
SemiBold text of the same surface, by `Kit.render` onto the surface's texture.

- **Cached by path.** `PictureSources` decodes a file once (`imagedecode.decode`: PNG or JPEG, with alpha) and remembers one that
  could not be read or decoded, so it is not tried again. The `Kit` uploads one texture for each path and roundness, once. A
  re-render of a panel decodes and uploads nothing (`PictureSources.decodes`, `Kit.uploads` count them).
- **Absent means nothing.** `Kit.hasPicture(path)` is false for a file that is not there or does not decode; `image` then draws
  nothing, and the caller draws its fallback.
- **Two pictures are wired in.** `webIconPath()`: the web3d mark, `pegasus/data/web3dmark.png`. `personPicturePath()`: the person's
  own picture, `person-picture.png` in their `.pegasus` folder, read at run time from there and nowhere else. **A personal
  picture is never copied into the repository, a test fixture or a log**; the checks do not open it. The menu proof does, on a
  developer's machine, to show the picture; `PEGASUS_PERSON_PICTURE` (a developer's override, not a world word) names another file
  instead, and a path that is not there shows the fallback.

Checks: `checkPictures` (a 4 x 4 pattern with transparent pixels made in the check: square keeps its colours in place, round has
transparent corners and a smooth edge; the icon is decoded once for three asks; a missing file gives nothing). Proof:
`pegasus --panel-proof picture [--shot FILE]`, the icon square and round at 48 and 96 points; it prints the decodes and uploads
after a second recording of the panel.

## The menu's look (W525, `xrscreens.cone`)

The headset's menu is laid out like a desktop app's, on one grid. Its items, their order and ids are unchanged (`xsMenuCells`); only
how they look changed. The desktop's menu (`chrome.cone`, `overlay.cone`: a list) shares no layout code with it, so only the
headset's changed.

- **The header**, 64 pixels tall, above a 1-pixel divider: on the left the web3d mark (`web3dmark.png`, 32 square); beside it the
  world's name (title size, SemiBold) with its address under it (small, dim), the same two values the wrist panel shows
  (`XrPanels.info`, set by `setInfo`), cut with `xrFit` to 312 pixels; on the right the person in a circle of 32. With their picture
  (`personPicturePath()`, drawn round over the disc) when `Kit.hasPicture` says it can be read; else the first letter of their name
  (`personInitial`) on a disc whose colour the name chooses (`personColour`: FNV-1a of the name into eight dark colours, so the
  same name is always the same colour), as Chrome does; a guest gets a plain neutral disc with "Sign in" beside it, the two one
  control (144 by 48, over 4 degrees). A signed-in person's circle is shown, not pressed (cell 0, id 0).
- **One spacing unit, 8 pixels** (`XS_UNIT`): every margin, gap and cell edge is a multiple of it. The card is 544 by 440; margin 16;
  header 64; the grid starts at 80, three columns of 160 by 104 with gaps of 16; in a cell the icon is 32 square at (64, 16) and its
  label's middle is 72 from the top. `xsMenuSpacings` lists them, and `checkXrScreens` holds each to a multiple of 8 (mutant
  `menu-gap-7`: the gap across is 15).
- **Radii:** the card 16 (`KitSurface.cardRadius`; `card` is still 14 for every other panel), buttons 10.
- **Three text sizes** (`PT_TITLE`, `PT_BODY`, `PT_SMALL`) and two weights (Regular, SemiBold).
- **Palette:** one surface colour, the card's navy, with its gold edge; a cell is only a thin line on it (the person's disc is the
  line's colour); the cell under the beam is the
  one accent, gold, with navy ink and icon; ink and dim ink for text. An "on" toggle shows only in its words (Build: On, Bookmarked,
  Stop flying), no extra mark.
- **Icons** (`menuicons.cone`, generated by `tools/gen-menu-icons.py` from the guide browser's credited set): Lucide, ISC licence,
  which allows this use with its notice kept (`pegasus/ICONS-CREDIT.txt`). Globe (Go to a world), pin (Bookmark), rotate-cw
  (History), pencil (Build), send (Fly), stroked 2 of 24 round-capped by `KitSurface.strokePath`. Home and Profiles have none (the guide
  browser's `paletteicons.cone` has no house or users drawing; Lucide itself does): the slot is left blank so the labels line up.

Checks (`checkXrScreens`): every hit rectangle of the menu, as a guest and signed in, at home and away, lies inside the card with at
least one unit to its edge, none overlaps another, each is at least 4 degrees across; every margin and gap is a multiple of 8; the
initial of a name, the same name giving the same colour and different names not all one colour; with no picture file the menu draws no
picture, with one it draws it once, round. Proof: `pegasus --panel-proof menu --shot FILE` (the sample world "Pegasus Hub").

## A panel on a part's surface (W526)

A panel's picture can be the texture of any part's surface, and a beam at that surface finds the panel's control, so a panel can
stand in the world and be pointed at (`panelworld.cone`; `--panel-proof surface` shows one on a flat part and one on a cylinder's side).
A window or the desktop can be that texture too: `pegasus --panel-proof capture` (`panelcapture.cone`; env `PEGASUS_CAPTURE` = a window's title text or `desktop`, `PEGASUS_CAPTURE_SIZE` = WxH) captures it through the `screencapture` package, whose README carries the capture design.

- **The picture is the panel's own texture, not a copy.** `KitSurface.sampledTexture()` names the texture the panel is sampled from
  (its mip chain when it has one), and `WorldPanel.sync` registers it with the render package (`Renderer.addGpuTexture`: a borrowed
  name, no copy, ended with `removeTexture`). A Kit panel draws its own chain at every record, so the picture and its mips are current
  the frame after the panel re-renders (a hover); a texture that draws only its first level calls `Renderer.regenerateMips` after it
  changes. The panel is registered again when the Kit remakes the texture at another size.
- **Unlit by default:** a screen glows. `panel.slang` shows the texel times a brightness (1: as drawn) and does not use the exposure,
  which scales scene lux and would turn a picture black. `PEGASUS_PANEL_LIT=1` puts the picture on `Material.textured` instead (lit,
  shadowed).
- **UV (0, 0) is the picture's top-left and v runs down**, as the picture's rows do, so the part's mesh must give its UVs that way
  (`panelQuad`, `panelCylinderSide`).
- **Pointing:** `meshRayUv` intersects a ray with the part's triangles (in the part's own space) and gives the hit's UV from the
  triangle's vertex UVs; `panelPixel` turns it into the panel's pixel, and `KitSurface.hitAt` gives the control, from the same
  rectangles the panel drew.

Checks: `checkPanelWorld` (a beam at each control's middle lands on it, flat and curved; a beam past the part hits nothing; mutant
`panel-uv-flip`).
