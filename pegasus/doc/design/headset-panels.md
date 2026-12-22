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
- **Two pictures are wired in.** `webIconPath()`: the Web 3D icon, `pegasus/data/pegicon.png`. `personPicturePath()`: the person's
  own picture, `person-picture.png` in their `.pegasus` folder, read at run time from there and nowhere else. **A personal
  picture is never copied into the repository, a test fixture or a log**, and checks and proofs do not open it.

Checks: `checkPictures` (a 4 x 4 pattern with transparent pixels made in the check: square keeps its colours in place, round has
transparent corners and a smooth edge; the icon is decoded once for three asks; a missing file gives nothing). Proof:
`pegasus --panel-proof picture [--shot FILE]`, the icon square and round at 48 and 96 points; it prints the decodes and uploads
after a second recording of the panel.
