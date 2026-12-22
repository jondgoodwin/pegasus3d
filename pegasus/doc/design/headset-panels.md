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
the vector renderers draw into, and the chain (its copy with the levels below, a third more); the sizes are are printed once per panel (`xrpanel: <name>
texture W x H at scale S, L levels, B bytes`).

Checks: `checkXrPanels` (the scale from a view configuration and the clamp's ends, body text's texture pixels against its
display pixels, the panels' levels, the sampler).
