# Headset panels

`[built]` (xrpanel.cone, xrscreens.cone; row W523 for the density and the mips)

**The large pattern:** the headset's screens (menu, sheet, portal, keyboard, the inspector's panels) are
`KitSurface`s drawn as textures on flat planes in the world, after the world and with no depth test; each is sized by
angle, and its texture follows the display's density and is mipmapped. This note holds those two decisions about how
they look. (Checked in `xrpanel.cone` on `origin/master`, 1 Jan 2027, by reading.)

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

`KitSurface.image(path, x, y, w, h, corner)` puts a picture in a rectangle given in points, as the other shapes are placed. The
toolkit draws a picture; which picture to show belongs to the caller. The picture is cut to the largest middle part with the
rectangle's proportions, so it is never squashed, and its corners are rounded by `corner` points with an antialiased edge (a square
with a corner of half its side is a circle). The cut is made once, in the texels, with a full mip chain made on the CPU, so the
picture is sharp at the panel's density and smooth when shown smaller. Pictures are drawn after the shapes and Regular text and under
the SemiBold text of the same surface, by `Kit.render` onto the surface's texture.

- **Cached by path.** `PictureSources` decodes a file once (`imagedecode.decode`: PNG or JPEG, with alpha) and remembers one that
  could not be read or decoded, so it is not tried again. The `Kit` uploads one texture for each path and cut (proportions and corner,
  in thousandths), once. A
  re-render of a panel decodes and uploads nothing (`PictureSources.decodes`, `Kit.uploads` count them).
- **Absent means nothing.** `Kit.hasPicture(path)` is false for a file that is not there or does not decode; `image` then draws
  nothing, and the caller draws its fallback.
- **Where pictures come from.** `webIconPath()`: the web3d mark, `pegasus/data/web3dmark.png`; the worlds' pictures (below); and
  `personPicturePath()`: the person's
  own picture, `person-picture.png` in their `.pegasus` folder, read at run time from there and nowhere else. **A personal
  picture is never copied into the repository, a test fixture or a log**; the checks do not open it. The menu proof does, on a
  developer's machine, to show the picture; `PEGASUS_PERSON_PICTURE` (a developer's override, not a world word) names another file
  instead, and a path that is not there shows the fallback.

**World pictures.** The menu's Travel cards and the world strip in its header show the picture that the directory's optional fourth
column names (`title | address | line | picture`, a file beside the directory file). `Chrome.menuRow` is the one place that matches
a world to its picture. Under every picture lies a tile, the world's first letter on a disc of a colour its name chooses, so a
world without a picture, or a file that will not load, shows the tile; no code asks whether the picture exists. No picture is ever
fetched from a world's own server (that is the rule portal cards follow too).

Checks: `checkPictures` (a 4 x 4 pattern with transparent pixels made in the check: square keeps its colours in place, round has
transparent corners and a smooth edge; a wide picture cut for a card keeps the card's proportions, its middle and clear corners;
the icon is decoded once for three asks; a missing file gives nothing). Proof:
`pegasus --panel-proof picture [--shot FILE]`, the icon square and round at 48 and 96 points; it prints the decodes and uploads
after a second recording of the panel.

## The menu's look (W525, `xrscreens.cone`)

The headset's menu and the desktop's (Esc) are one menu with one layout (`menuscreens.cone`: `menuSheet`, `paintMenuSheet`); the
desktop places the same card in the window (`menuDeskSheet`).

- **The title bar** (W680) stays on every screen, with no back button, and says who, where and when. **Who:** the circle and
  the name; pressing it (`browser.who.toggle`) switches between the character in this world and the person, and shows that one's
  screen. The menu opens as the character, and the choice isn't kept when it shuts. As the character the circle is a lettered
  tile with the character's name, the `character = <name>` line of the person's file (with no such line, the profile's name; a
  world can't name one yet). As the person it shows their picture (`personPicturePath()`) when it can be read, else the first
  letter of their name (`nameInitial`) on a colour the name chooses (`nameColour`). **Where:** the world strip (the world's
  picture in a circle over its tile, the compass sign, its name and address) opens **Travel** as the person, and as the
  character the list of this world's places (headed "Waypoints", `PLACES_HEADING`: Player's `places()`, in the author's
  order; picking one calls `jumpTo`, and the menu shuts as the view fades; a world with a server lists none and says
  "Waypoints don't work yet in a world on a server."). A long name takes two lines and the address gives way. Beside it **Reload**
  (every world; the menu shuts, and the person stays where they stand, except in a shared world, where the server places a
  person who joins at the arrival). **When:** the time and under it the date; the world's own time where its sky keeps one (the
  starfield's hour, which Render reads), else the clock on the wall. A world's time has no date, so "in this world" stands under
  it. It opens the **When** screen, which names both ("In this world", "Your own clock"; "This world keeps no time"). Nothing
  there changes the time. The small web3d mark (`web3dmark.png`) is at the right end and is not pressed.
- **The beam** ends on whatever screen it meets (the menu, the portal list, a sheet, the keyboard), with a dot about 12 mm
  across at the menu's distance, drawn over the panel; a screen counts even when a part of the world is nearer. The point is
  the one a press uses (`panelHit`). Since the panels are painted over the world without depth, the beam is drawn a second
  time over them: a flat strip 8 mm wide from 10 cm ahead of the hand to the dot, turned to face the eye
  (`beamStripPlace`), tone mapped (`xrStripColour`: the headset eye's tone mapping worked on the CPU) from the same exposed
  value as the beam drawn with the world.
- **The pointer's glows** (1 Jan 2027) are exposed values, what each shows after the exposure (1 is about a sunlit white
  surface), so they are the same at every exposure, noon or night: the beam 1, its dot 2, the marker's and Building's
  bodies 0.15, the hands' bodies and joints 0.04, a handle's band 0.3 and its line-yellow nub 0.33. They are kept in one place
  (the head of `xrhands.cone`'s pointer code). A material's nits are the value over the exposure from before a jump's fade, and
  are written again only when the exposure has moved more than 2%. The beam and dot have no surface colour of their own.
- **The line in the world** (1 Jan 2027, W773) ends on the surface seen, however far: render's pick pass draws what the ray
  could meet on one pixel and says which part is first and how far off (`beampick.cone`), so it passes through a doorway, a
  leaf's hole and the gaps of a mesh, and meets glass, water and a moving body where they are drawn. Meeting nothing, it
  runs to the far plane (4 km). The answer is a frame or two old. An open screen stops it; a portal card stops it at any
  distance. Its width grows with distance, so that it stays visible far off: at the far end it is the larger of 4 mm and
  0.15 % of the length each side of the ray, and the dot's diameter is the larger of 2 cm and 0.3 % of the length.
  It has a dot only where a press or grab would act at that distance: a part that answers a click, itself or through a
  holder (`SimRules.clickable`, the rule `clickBy` runs), within its `usableWithin:`, or within 10 m where it writes none;
  a part that can be grabbed, within 10 m and its `usableWithin:`; or a card within 1.5 m. A press acts on the part the
  line ends on; where it ends on nothing, no press is sent. There is no dot on the world while a menu, portal or sheet is
  up, nor on parts for the right hand with the marker on. A joined computer fetches the world's state file
  too and asks it the same question; if it cannot, or its copy differs from the server's, every part has the dot there. **While a part is held** (`grabbed`) the right line runs
  to the point it was gripped by, with the dot, wherever the hand points; the right trigger tells the part (`useBegan`,
  `useEnded`) and neither trigger clicks or draws; the right stick's up and down pushes the part away or pulls it in (1 m a
  second within 2 m, faster in proportion beyond) and neither scrolls nor climbs. `pegasus/worlds/grab.ddd` is a world to try
  it in; open it with `--world worlds/grab.ddd`.
- **As the character:** "What you can do here" and the activities as tiles: today **Explore**, lit unless building. Choosing it
  shuts the menu. The world's own choices have no row yet, because a world can't declare them.
- **As the person:** **Build this world** (only where they may: a world loaded from a local file), lit while building; while
  building, **Fly** and **Done building** (back to Explore). Choosing Build or Done shuts the menu. Under them, You's tabs.
- **Travel:** the world strip carries a small compass, for "this takes you places". Back, forward, the address field and the
  Favorite star; tabs **Showcase** (the one it opens on: the worlds under `[Showcase]` in the directory, all of them when it has
  no such line), **Favorites** (the home world, then the favorites, newest first), **History** (one card a world, newest first)
  and **Builder** (the worlds that are files on this computer, from History and the directory; the tab is there only when there
  is one);
  cards in two rows of four that the right stick (the right hand's line on the screen) or the wheel scrolls. A card travels there. Its world's picture fills it inside its edge,
  with the name and one line at the bottom over a darkening; without a picture the tile shows.
- **You:** tabs Me, Buttons and keys, and Walking (W678: how the headset's sticks walk and turn), plus Settings (Full view, Quit) on the desktop only.
- **One spacing unit, 8 pixels:** every margin, gap and control edge is a multiple of it; the card is 656 wide and at most 592
  high. `checkMenuScreens` (`menucheck.cone`) holds it, with mutant `menu-gap-7`.
- **Every choice is a named action** (actions-and-triggers.md).
- **Radii:** the card 16 (`KitSurface.cardRadius`; `card` is still 14 for every other panel), buttons 10.
- **Three text sizes** (`PT_TITLE`, `PT_BODY`, `PT_SMALL`) and two weights (Regular, SemiBold).
- **Palette:** navy glass with a gold top edge; gold marks the chosen entry, tab or card and an "on" toggle; ink and dim ink for text.
- **Icons:** Build and Fly come from `menuicons.cone` (Lucide, ISC licence, `pegasus/ICONS-CREDIT.txt`); the rest are strokes drawn
  in `menuscreens.cone`.

Checks (`checkMenuScreens`): every hit rectangle of every screen lies inside the card, none overlaps another, each is at least 4
degrees across; margins and gaps are multiples of 8; what each screen offers; each choice raises its action; pictures change no hit
rectangle; the cards carry the directory's pictures. `checkXrScreens` keeps
the initial, colour and picture checks. Proof: `pegasus --panel-proof menu|menu-desk here|travel|you|building|when --shot FILE`.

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
