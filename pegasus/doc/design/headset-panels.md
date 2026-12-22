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

## A panel on a part's surface (W526)

A panel's picture can be the texture of any part's surface, and a beam at that surface finds the panel's control, so a panel can
stand in the world and be pointed at (`panelworld.cone`; `--panel-proof surface` shows one on a flat part and one on a cylinder's side).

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
