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

- **How a world asks: as parts, not as a declaration on the root.** `part land: islandLand()` and `part sea: islandSea()`, each a part like any other: placed (at the origin, where the island's numbers put it), with a look, solid where it is ground, in the snapshot, costing nothing at rest. A declaration on the root is for what belongs to the whole world and to no part (its avatars, its state); the land and the sea are things in the world. Neither takes arguments for now: the island's constants, its wading depth among them, are fixed. The spelling is not chosen and is the content language's.
- **The names.** Narrowly, `islandLand` is the island's own land, baked from its fixed numbers, and `islandSea` the island's sea around it; neither is terrain or water in general. Engines call these terrain (or landscape) and water. The words "terrain" and "water" are kept free for the language's general features, and each name carries "island" to say which land and which sea. No name in the vocabulary, the partbuild shims or the manual collides with either.
- **Who owns what.**
  - The Loader bakes the island's height grid once, deterministically, under a content key (the shape, its version), as it builds any shape. It sends Render the grid as a height texture with the land's mesh, and the sea's mesh, with two materials whose descriptions name the island's terrain and water shading. It sends Sim the same grid as the land's collision shape: a heightfield whose height query is exact against the drawn triangles, as the island's `groundHeight` is.
  - Sim's walking and physics read the land through that collision shape, as through any collision shape; no Sim code calls the island's code by name. The wading edge (a walker stops where the ground is more than 0.6 m under the sea) is a property of the land's collision shape for now.
  - Render draws the land with the island's terrain shader and the sea with its water shader, the sea's depth read from the height texture. The sea's waves are drawn, not simulated: they are rendering, not state. The island's ground cover (`groundrig.cone`) is Render's too and comes after the land and sea.
- **Which side of the cut.** Both parts sit in the rendering file, which the server also reads. The land's height is what physics depends on, but no rule changes it, so it is declared once in the rendering file, and the server and the client each bake it from the same numbers. They agree only if the bake gives the same grid on every machine; the platform's `sinf` already differs on Linux, so the bake's sum is checked at joining with the rendering's, and the deterministic trig question covers it.
- **How the island's code moves.** It is not copied. The bake and the height query (`island\island.cone`, `ground.cone`) move into a package of their own that the island browser and `pegasuscore` both import, with no GPU code in it, so the server imports it without Render. Its drawing (`terrain.slang`, `water.slang` and their upload) goes to a package Render imports, shared the same way. The island keeps working on the moved code. Not checked: `island.cone` imports `render`'s `Image`, so cutting the bake from the GPU may take more than a move.

### A shape's level of detail, as its recipe sees it

The manual already holds the frame: a part states the detail it needs (`detailBySize`, `visibleUpTo`), the engine chooses which build to draw and may do better, never worse, and the builds are the shape's own, a shape function reading the level it is built for, 0 the finest. What follows makes that concrete. `[design choice]`

- **The level is the engine's, handed to the recipe.** A recipe-visible level is consistent with the manual: the content says where coarser builds may take over, the engine says which build it wants now, and the recipe says what a build at that level is. The recipe never chooses its own level.
- **The spelling: `detailLevel`, a read-only integer in scope inside a shape function, as `self` is.** It is not a parameter, because the part that calls the shape does not know the level; the build does. The manual's word `detail` is not used for it: the vocabulary already has `detail:` as an argument of two other things (`mapleFoliage`'s points round a leaf, `multires`'s stored displacement), so a name in scope would collide with them inside those functions and say three things at once. `detailLevel` pairs with `detailBySize`, whose entries it counts. The spelling is the content language's and the manual's sentence changes with it.
- **0 is the finest, and the levels count down in triangles.** A part with `detailBySize: [a, b]` has three levels: 0 while it is `a` or more across the screen, 1 down to `b`, 2 below. A part with no `detailBySize` has one level, 0. A knob is a formula of `detailLevel`, as procgen-tools proposes (rings = base / 2^`detailLevel`, rounded up, never below a floor the recipe states); the numbers the shape stores do not change with the level.
- **A level not asked for.** The engine asks a recipe only for the levels its part states. Coarser forms beyond the last level (decimation, an impostor) are the engine's own, made from a built mesh, never by asking the recipe for a higher number. A recipe that does not distinguish a level simply evaluates its formulas at it; nothing errs.
- **Measuring is a build at a level the tool names.** The hash match and any measurement ask for level 0 explicitly, so the measured build is the same build a close view draws. For the knight that means its 427k build is level 0, and its display builds are levels 1 and 2 behind a `detailBySize` whose first entry is large enough that level 0 is drawn only when the knight fills the view. procgen-tools' interim "detail 2 is measure" maps to level 0.
- **How the build is chosen.** Render chooses, per part, from the part's apparent size measured once per head pose (not per eye: both eyes draw the same build, or the eyes disagree), with hysteresis: a part goes coarser when it falls 10% under a threshold and finer when it is back over it, so a part on a boundary does not flip each frame. Render asks the Loader for a build it lacks and keeps drawing the resident one until the new one lands, as with materials. The Loader's key already holds the level; its `Recipe.lod` (higher finer today) becomes the level as above.
- **Sim's shapes come from one fixed level.** A part's collision and pick shapes are built from its coarsest stated level, on the server and every client alike, so they agree and the server never builds a fine mesh. A level change in Render never changes what Sim holds.

### What resilience means

- A part that fails does not exist, and the rest of the world arrives.
- A tool step that fails is skipped, and the rest of the part is built.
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
