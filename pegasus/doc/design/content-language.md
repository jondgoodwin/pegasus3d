# The content language

`[planned]`

This note is the seam between the browser and the ConeScript manual. It takes the position that the manual is the detailed specification of what a world's author writes and what it means, that these notes rule over it, that the specification is public, and that the language itself, not a separate sandbox, protects the engine. Today the studio interprets a subset of the language and the island uses none.

## Principles

**The specification of world content is public, as HTML is.** It forbids a private or browser-specific format.

**ConeScript is resilient: a world's code runs as well as it can regardless of mistakes. Whatever fails is isolated (a failing part, tool step or handler is dropped or skipped), the rest runs, and the browser produces very few error messages.** It forbids a mistake that stops a world loading or running, and stopping at the first error as Cone does.

Inherits: [Strangers' worlds](strangers-worlds.md) (within a world the language protects the engine, as with JavaScript), [Local and connected](local-and-connected.md), [Actions and triggers](actions-and-triggers.md).

## The design

### Design choices

- **Content states requirements, never mechanisms, as a working hypothesis.** A world says what it needs (this is solid, this is heard, this responds when touched), and the browser decides how. It forbids a world naming a thread, a socket, a file or a GPU feature. `[design choice]`

### The manual and the notes

- The manual is the detailed specification: exactly what a world's author writes and what it means. These notes say what the browser must do and why. The notes rule over the manual, and where a decided design changes what a page says, the page changes with it.
- The pages this note rules over are the conventions, the introduction and the open questions; the index maps every other page to its note.
- A world arrives as a program with embedded data ([Arrival](arrival.md)); the language that expresses both is the content description language.
- New capability reaches content as new names in the browser's vocabulary, never as new syntax, as a new HTML tag can appear while a style sheet still applies. The vocabulary has no name for a thread, a socket, a file or memory, so a world cannot ask for them. This too is a working hypothesis.

### The island's land and sea, supplied by the browser for now

Until the content language has terrain and water of its own (the manual's appendix on the land is the aim), a world may use the island's land and sea as two shapes in the browser's vocabulary. They are stopgaps, retired when terrain and water can be written. `[design choice]`

- **How a world asks: as parts, not as a declaration on the root.** `part land: islandLand()` and `part sea: islandSea()`, each a part like any other: placed (at the origin, where the island's numbers put it), with a look, solid where it is ground, in the snapshot, costing nothing at rest. A declaration on the root is for what belongs to the whole world and to no part (its avatars, its state); the land and the sea are things in the world. Neither takes arguments for now: the island's constants, its wading depth among them, are fixed. This spelling is chosen, for the reasons under the names below.
- **The names.** Narrowly, `islandLand` is the island's own land, baked from its fixed numbers, and `islandSea` the island's sea around it; neither is terrain or water in general. Engines call these terrain (or landscape) and water. The words "terrain" and "water" are kept free for the language's general features, and each name carries "island" to say which land and which sea. No name in the vocabulary, the partbuild shims or the manual collides with either.
- **Who owns what.**
  - The Loader bakes the island's height grid once, deterministically, under a content key (the shape, its version), as it builds any shape. It sends Render the grid as a height texture with the land's mesh, and the sea's mesh, with two materials whose descriptions name the island's terrain and water shading. It sends Sim the same grid as the land's collision shape: a heightfield whose height query is exact against the drawn triangles, as the island's `groundHeight` is.
  - Sim's walking and physics read the land through that collision shape, as through any collision shape; no Sim code calls the island's code by name. The wading edge (a walker stops where the ground is more than 0.6 m under the sea) is a property of the land's collision shape for now.
  - Render draws the land with the island's terrain shader and the sea with its water shader, the sea's depth read from the height texture. The sea's waves are drawn, not simulated: they are rendering, not state. The island's ground cover (`groundrig.cone`) is Render's too and comes after the land and sea.
- **Which side of the cut.** Both parts sit in the rendering file, which the server also reads. The land's height is what physics depends on, but no rule changes it, so it is declared once in the rendering file, and the server and the client each bake it from the same numbers. They agree only if the bake gives the same grid on every machine; the platform's `sinf` already differs on Linux, so the bake's sum is checked at joining with the rendering's, and the deterministic trig question covers it.
- **How the island's code moves.** It is not copied. The bake and the height query (`island\island.cone`, `ground.cone`) move into a package of their own that the island browser and `pegasuscore` both import, with no GPU code in it, so the server imports it without Render. Its drawing (`terrain.slang`, `water.slang` and their upload) goes to a package Render imports, shared the same way. The island keeps working on the moved code. Not checked: `island.cone` imports `render`'s `Image`, so cutting the bake from the GPU may take more than a move.

### A patch from its edges, and points inside it

`edgePatch` is a curved sheet fixed by its three or four sides, each a list of points. Its sides alone cannot say what the inside does, so a world may also name points inside it, `through:`, that the surface goes through, such as a ring near the rim for a dish with a flat floor and steep walls. The sides' vertices do not move, so patches that share a side still meet, and the shape between the points depends on the sides and points alone, not on the grid step or the level of detail. A point on or beside a side, or beyond the outline, is refused: the sides already fix the surface there. How the surface runs between points, and what it does badly, is at the top of `partbuild/src/edgepatch.cone`. `[design choice]`

### A shape's level of detail, as its recipe sees it

The manual already holds the frame: a part states the detail it needs (`detailBySize`, `visibleUpTo`), the engine chooses which build to draw and may do better, never worse, and the builds are the shape's own, a shape function reading the level it is built for, 0 the finest. What follows makes that concrete. `[design choice]`

- **The level is the engine's, handed to the recipe.** A recipe-visible level is consistent with the manual: the content says where coarser builds may take over, the engine says which build it wants now, and the recipe says what a build at that level is. The recipe never chooses its own level.
- **The spelling: `detailLevel`, a read-only integer in scope inside a shape function, as `self` is.** It is not a parameter, because the part that calls the shape does not know the level; the build does. The manual's word `detail` is not used for it: the vocabulary already has `detail:` as an argument of two other things (`mapleFoliage`'s points round a leaf, `multires`'s stored displacement), so a name in scope would collide with them inside those functions and say three things at once. `detailLevel` pairs with `detailBySize`, whose entries it counts. No local may take its name, as no local shares a field's name. A shape function that reads it is evaluated once for each level it is built at, and the level is in that mesh's key. The manual's sentence changes with it.
- **0 is the finest, and the levels count down in triangles.** A part with `detailBySize: [a, b]` has three levels: 0 while it is `a` pixels or more across, 1 down to `b`, 2 below. A part with no `detailBySize` has one level, 0. A knob is a formula of `detailLevel`, as procgen-tools proposes (rings = base / 2^`detailLevel`, rounded up, never below a floor the recipe states); the numbers the shape stores do not change with the level.
- **A level not asked for.** The engine asks a recipe only for the levels its part states. Coarser forms beyond the last level (decimation, an impostor) are the engine's own, made from a built mesh, never by asking the recipe for a higher number. A recipe that does not distinguish a level simply evaluates its formulas at it; nothing errs.
- **Measuring is a build at a level the tool names.** The hash match and any measurement ask for level 0 explicitly, so the measured build is the same build a close view draws. For the knight that means its 427k build is level 0, and its display builds are levels 1 and 2 behind a `detailBySize` whose first entry is large enough that level 0 is drawn only when the knight fills the view. procgen-tools' interim "detail 2 is measure" maps to level 0.
- **How the build is chosen.** Render chooses, per part, from the part's apparent size measured once per head pose (not per eye: both eyes draw the same build, or the eyes disagree), with hysteresis: a part goes coarser when it falls 10% under a threshold and finer when it is back over it, so a part on a boundary does not flip each frame. Render asks the Loader for a build it lacks and keeps drawing the resident one until the new one lands, as with materials. The Loader's key already holds the level; its `Recipe.lod` is the level as above (done in part a of W190: the builder is told it with `setDetailLevel`, a shape function reads it as `detailLevel`, and the mock cube's own levels flipped to match, level 0 finest).
- **Rulings (ruled by 3D Web 3 Dec), filling gaps in the above:** (i) the snapshot carries the levels: `PartDecl` gains the part's `detailBySize` thresholds and one mesh key per stated level; level 0's key is today's key, so no key moves, and a part with no `detailBySize` costs nothing extra; Render never derives keys or sees recipes (part b). (ii) the ask is the Render to Loader event row that `messages.cone` plans for "K dropped": want(part, level) and dropped(key); Sim never relays. (iii) apparent size is the part's bounding sphere's projected diameter, so a `detailBySize` entry is a **length in pixels** written with the unit `px` (`detailBySize: [240 px, 80 px]`; each over 0, each under the one before, no upper limit), measured in the drawn image's pixels: the backbuffer on the desktop, the eye swapchain image (the larger eye) in `--xr`; once per head pose. The unit and the name are tentative and go to Jon's naming review with `detailBySize`. (Reversed from a fraction of the screen's height, 3 Dec, after the island's working code.) (iv) at load the Loader builds only the coarsest stated level (the one Sim uses) and pushes it; finer levels are built when Render asks, and until one lands Render draws the nearest resident level. Mesh-file levels are not in W190.
- **As built in part a.** `detailBySize` is a Shape part option (a list of pixel lengths such as `[240 px, 80 px]`, not required, nothing on the wire; the kept values are the plain pixel numbers); the thresholds must be written out, not computed. ConeScript gains the unit `px` for this (W190a2). `detailLevel` is a number in a shape function (0, 1, 2), refused as a local's name and refused in a function a stepper starts. A part without `detailBySize` builds as before.
- **Sim's shapes come from one fixed level.** A part's collision and pick shapes are built from its coarsest stated level, on the server and every client alike, so they agree and the server never builds a fine mesh. A level change in Render never changes what Sim holds.

### A part whose shape is a mesh file

A world may give a part a mesh made elsewhere, beside the shapes it describes as recipes, where a mesh is the best or fastest way to say the shape. The manual's rule that recipes are the default and files the escape hatch stands: a mesh file is the escape hatch for shape.

- **The format is glTF 2.0** (`.glb`, or `.gltf` with its files beside it), an open, public specification as the content's must be. STL is read only by test tools and is not world content; the debug comparison of a build against a reference STL stays a private flag of the browser and is not this. `[design choice]`
- **The file is a file the part holds,** named by a literal text address (never a computed one, so the check sees it and the Loader finds it among the declarations before anything runs), resolved against the world file's address as `worldState(file:)` and `portal(to:)` resolve theirs. The checker refuses an absolute URL and a path that climbs out of the world's folder. The file is listed in the world's manifest with its size and hash, and fetched, checked and cached as every file is ([Arrival](arrival.md)). The glTF's own `.bin` and images must be files listed beside it; a uri to anywhere else (another site, an absolute path, a path out of the world's folder) is refused. `[design choice]`
- **The mesh is a shape like any other,** so it goes through the same Loader, content keys and cache as a recipe's. Its mesh key hashes the file's content hash, the vocabulary version and the level; the file's meshes are joined under their node transforms into the part's one shape. Each of the file's materials becomes a material description (metallic-roughness, normal, occlusion, emissive, its images by content hash), keyed by its hash as any material is, one per look slot; the part's own look may override a slot. Skins, animations and morph targets are read and set aside for now. `[design choice]`
- **Sculpting from a loaded mesh.** Because the mesh is a shape, the shape tools that work on a surface take it as their input (displace, smooth, deform, subdivide, a multires base, a material painted by region), and the result is a new shape whose key hashes the file and the steps. Tools are called in function form, as every shape tool is (`smooth(meshFile("statue.glb"), ...)`); `meshFile` gives a one-piece shape. Tools that work on a solid's signed distance (a smooth blend with another solid, a carve) need the mesh closed and turned into a distance field; that is not in the first form, and such a tool refuses. As any refusing tool, it leaves its part out, with the reason told. `[design choice]`
- **Levels of detail come from the mesh.** The file's mesh is level 0. Levels 1 and on, at the part's `detailBySize`, are made by the Loader by decimation (`autolod`'s `buildLods`, which runs on the CPU and keeps level 0 the finest, as `detailLevel` does; its package imports `render`, `gpu` and `sculpt`, so the levels are built by a client's Loader, never the server's, which needs none), keyed and cached as built levels. A mesh part with no `detailBySize` has only its level 0 as content, and the engine's own coarser forms below it (the same decimation, an impostor) are the engine's, as for any shape. `[design choice]`
- **Limits, for a stranger's file.** The Loader checks a file against caps before it builds anything from it, and refuses it if any is exceeded: the file's size (64 MB, beside the world's own total), triangles per part (2 million), vertices, nodes (10,000), materials (256), images (64, none over 8192 on a side) and the depth of its JSON. Every accessor is checked against its buffer before a byte is read (`gltfimport` already does this); Draco and meshopt compression are refused, as `gltfimport` refuses them. The parse runs in a Loader worker under a time limit. A refused or unreadable file, or one that fails in the worker, drops only its part: the part does not exist, the author's log gets one line saying which file and why, and the rest of the world arrives. The numbers are first guesses to be measured. `[design choice]`
- **The spelling: `part statue: meshFile("statue.glb")`,** a shape function in the vocabulary taking a file the part holds, so it composes with the shape tools as any shape does. Not `model(...)`, the word most engines use: it says more than a mesh (a node tree, skins, animation) and is kept for that later. Not `gltf(...)`: it names a format, where content states what it needs. No name in the vocabulary, the shims or the manual collides with `meshFile`. `[design choice]`
- **The server's collision shapes.** Sim's collision and pick shapes for a mesh part come from the file's own mesh, which is read, not built, so the server, like every client, decodes the geometry and no images, and needs no GPU code (`gltfimport` imports no `render`). Whether a world's shapes become a product published beside it, so the server parses no mesh at all, is the open question of a server without geometry tools; a mesh part fits either answer.

### What resilience means

- A part that fails does not exist, and the rest of the world arrives.
- A tool that refuses leaves the part that uses it out, and the refusal is told; the rest of the world is built.
- A tool's warning keeps its result and is told. `[design choice]`
- A handler that fails is dropped, and the rest of the world runs.
- The manual's rule that a tool's refusal stops the world loading changes to match.
- The browser produces very few error messages; a failure it cannot survive is the exception, not the rule.

### What the browser owes the language

- **Where a rule lives** (on the server, on the client or on both) is open in [Local and connected](local-and-connected.md).
- **The order of a step.** What happens in what order within one step of a zone's Sim is owned by [Sim](../actors/sim.md), which decides a reactive order; the manual's events and subscriptions pages follow it.
- **What a handler may reach.** A handler reaches parts only through the language's interface, under a time budget with a watchdog. See [Strangers' worlds](strangers-worlds.md).

### How a world's code becomes something that runs

A world arrives as a program with embedded data ([Arrival](arrival.md)). The browser compiles the world's source itself and never runs native code a stranger supplied ([Strangers' worlds](strangers-worlds.md)). The compiler is part of the Loader. Its intermediate form is the browser's own, and there is no LLVM in the browser. The first working version runs on an interpreter; a native backend, written in Cone, comes later. Changing a world's code reloads the world ([Live editing](live-editing.md)). The stages, the intermediate form, the calls into Cone libraries and the cache are in [Loader](../actors/loader.md), most of them open there.

## What exists today

- **The studio's interpreter** (`C:\src\pegasus3d-wt-incarch17\guidebrowser\src`, branch `incubator-archwalk17`). A world file passes through `lexer.cone`, `parser.cone`, `expand.cone`, `understand.cone` (the checker, with readable errors) and `build.cone` ("the interpreter": it walks the checked values and calls the builders they name), producing parts and a program for the world actor (`world.cone`). Limits: two triggers only, `created` and `clicked(part)` (`understand.cone`); areas feed derived values but raise no entered or left event; a field may live only on the client; `solid` is set aside (`world.cone`); no handler code, no timers. `[differs: the design's language has handlers under a budget]`
- **The island uses no content language** (`C:\src\pegasus3d`, master). Its world is Cone code compiled in (`browser\src\bakedworld\bakedworld.cone`) that answers mail with requests through a door (`Request` and `Message` in `browser\src\parts\parts.cone`). The files named `script.cone` are scripted test runs, not content. It has no budget or watchdog on a handler.
- **The manual** (`C:\src\conescript-manual`). Its conventions ask every page to open with a status banner, and the pages carry none; only the draft story page and the actions proposal pages do. Status appears inline ("proposed", "working hypothesis") and in each page's open questions. The manual names none of the browser's actors; it speaks of the browser, the engines, the server and each visitor's machine.

## Open

### Proposals

- **Where the line falls between a requirement and a mechanism** (a level of detail, a quality tier, a priority), and whether a world may state priorities and qualities of experience.
- **What "public" commits to.** Recommended: any browser may implement the specification and any author may write to it.

- **One language or two.** The language must ultimately not feel like two languages, yet ConeScript is much simpler than Cone, and it serves two kinds of code with different needs: Sim code (reactive, latency matters) and procedural code (bulk mesh building, throughput matters, identical results on every machine). Options: one language and one semantics for both, run by an interpreter first and a native backend later; or two languages or two semantics, one for each kind. Recommended: one language and one semantics; code whose inputs are fixed is evaluated at load and leaves data, so a world is mostly data and only the live remainder is code, and build-time evaluation uses the same interpreter as run-time code. The detail is in [Loader](../actors/loader.md).
- **Versioning.** Three stories do not meet: packages with semantic versions and several live at once; one vocabulary version per browser, with a minimum a world may state; a layout digest with at most two live versions. Recommended: one story: the vocabulary has one version per browser with a minimum a world may state; parts are pinned by content; live editing uses the digest. To be argued, not assumed.
- **One part changing another.** The manual holds two working hypotheses side by side: a part never changes another part's state directly, it sends a message and the receiver decides; and anything in the world can find and change anything else by its path. Both are open.
- **The actions proposal.** Its pages are a proposal that would change the manual's actions, events, subscriptions and visitors pages if accepted: one trigger form, a handler whose effects take effect together or not at all, a different order of a step, timers, and a record for every action.
- **Whether a world's source is always viewable.** Options: always, as a page's source is; or at the world's author's choice.
- **Whether the language's `number` is a 64-bit float.** Leaning yes; undecided.

## What lives elsewhere

- [Local and connected](local-and-connected.md): where a rule lives, what crosses the network.
- [Sim](../actors/sim.md): the order of a step, handlers and their budget.
- [Strangers' worlds](strangers-worlds.md): what a handler may reach, what a world learns.
- [Actions and triggers](actions-and-triggers.md): the action, the trigger, the reactive pages of the manual.
- [Arrival](arrival.md): worlds as programs with embedded data.
- [Loader](../actors/loader.md): how a world's code becomes something that runs.
- The manual: every page; the index maps pages to notes.
