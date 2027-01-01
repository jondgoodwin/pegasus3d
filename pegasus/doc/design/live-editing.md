# Live editing

**The large pattern:** editing is a first-class part of play, on a person's machine and on a server; a change to a
world's code reloads the world. This note covers creating and destroying parts, editing in place and saving back.

**In Pegasus (checked on `origin/master`, 1 Jan 2027, by reading):** a first form is built. From inside the world a
part can be moved, turned or a copy of a design added, and the change is written into the world's own file
(`worldedit.cone`). A world opened from this machine's disk is reopened when one of its files changes; a world from the
web or a server is not watched (`playeractor.cone`, `watchFile`). Editing on a server, and parts created or destroyed
by a world's code while it runs, were not found.

## Principles

**Editing is live, in the world; creating and destroying objects on the fly are first-class.** It forbids a world that must restart to gain or lose an object.

**Changing a world's code reloads the world.** It forbids swapping code under a running instance.

Inherits: [Parts and imports](parts-and-imports.md) (a part is an id, and Sim owns the live parts), [Worlds and scenes](worlds-and-scenes.md) (an instance starts from the scene's definition or a save), [Arrival](arrival.md) (new content reaches a part as any content does).

## The design

### Design choices

- **Editing, creating and destroying objects live are requests to Sim, which asks the Loader to build anything new.** It forbids another actor changing a part, or building content for it, on its own. `[design choice]`

### Creating, destroying and editing

- The studio is one case of live editing. Servers edit too, as people change their own island or character. Games often lack this; the browser needs it.
- A created part's id is allocated by Sim at once, with no content yet, and the part shows when its content is resident ([Sim](../actors/sim.md), [Loader](../actors/loader.md)).
- Render owns the meshes and textures it draws; an editor hands Render a copy ([Render](../actors/render.md)).
- The studio is a local world whose data comes live from local files and which its owner reshapes locally.

### Changing a world's code

Changing a world's code reloads the world: the running instance ends and a new instance starts from the changed definition ([Worlds and scenes](worlds-and-scenes.md)). Nothing swaps code under a running instance, and an instance is never copied live. What state survives a reload is open.

## What exists today

Entries that name the island or the studio describe the earlier programs, not Pegasus.

- **The studio re-reads files** (`C:\src\pegasus3d-wt-incarch17\guidebrowser\src`, branch `incubator-archwalk17`). It polls its two configuration files every 250 ms and compares whole text (`incubator.cone`, `incubatorcfg.cone`): one holds what exists and where it is meant to be, the other what the person did in the room; the newer entry per item wins, a bad edit keeps the last good layout and shows the error, and the person's moves are written back one second after the last change through a temporary file renamed into place. Documents reload on a change of modification time, with margin marks on changed blocks, and keep the last good page when a change fails to parse (`docpanel.cone`). Reloading is done by the loop thread; who does it in the design is open. `[differs: closing a page stalls on the GPU (a wait for device idle in incubator.cone), and nothing may delay the picture]`
- **The studio loads a world file once per process:** `Loader.arrive` has one call site (`guidebrowser.cone`). `[differs: a changed world file does not reload the world]`
- **The island creates nothing after start-up** (`C:\src\pegasus3d`, master): the world builds its objects one a turn and then only answers mail; Sim spawns people, creatures and the portal puppet itself (`browser\src\simactor.cone`). A despawn does not free the part's GPU meshes (`browser\src\parts\parts.cone`). The replay log drops a despawned part's entries (`replaylog.cone`). `[differs: creating and destroying are requests to Sim for anyone, and freeing content is proposed below]`
- **Changes by file come from an editing session:** the studio's changes to documents and to the room arrive as edited files that the studio reloads (`incubator.cone`, `docpanel.cone`); the person's click positions go back as a log file.

## Open

- **Who asks, and where.** Whether a world's own code, an editor and a person's tool all ask Sim the same way; and whether, on a person's machine, the request goes to the Sim (the whole role in a local world, the client Sim otherwise) and, in a shared world, to the server Sim, which owns the truth. Recommended: yes to both.
- **Who owns a mesh being edited.** Recommended: the editor that edits it, handing Render a copy.
- **What counts as code.** A change to a world's definition may be a change to its code or to its data (a part's parameters, a document). Options: any change reloads the world; or data changes apply as edits to the live parts while only code changes reload. Recommended: compare the new part tree with the running one by qualified path and send only the added, changed and removed parts, so unchanged parts keep their state; a mistake is shown and the old world keeps running.
- **What state survives a reload.** Options: nothing, so the new instance starts from the definition or a save; the viewer's own state (position, what is open) outside what reloads; state a world marks as lasting. Recommended: state outside what reloads, stable names for parts, the swap between frames, and a bad load refused so the last good one stays.
- **How a change to a local world's file reaches the running world.** Recommended: the Loader watches the world's origin and sends Sim new content for the changed key; a surface watches its own one source.
- **Freeing content.** Recommended: the Loader's catalog counts the parts that use each content key, frees what nobody uses, and re-supplies after eviction; Sim tells the Loader that a destroyed part has let go of its content.
- **Saving back.** Recommended: an edit saved is written back to the world's origin by the Loader, as bulk; a studio's room layout is the world's content.
- **Who may edit.** On a shared world the server Sim accepts edits only from a person with the privilege to edit that world. Recommended: an edit carries the person's standing with it, and a world's own rules cannot give themselves it.
- **Editing by an AI companion.** Whether a companion edits through the person's tools and grants, or as a character of the world. Recommended: through a few tools, changing data rather than writing code in the live loop.

## A local world follows its files (W450, W644)

A world opened from a local `.ddd` file (never a server's or an https world) is followed by Player, which watches every file the world
was read from: the main file, what it imports, however deep, the designs it `use`s, its materials' pictures and its portal cards'
previews, including an imported file that is not there yet. The Loader, which reads them, tells Player the list
(`BrowserSink.worldReads`), so there is no second rule for finding them; a reload takes the list afresh. A reading with a problem keeps
the list from before and adds to it, so that mending a broken edit reloads.

About four times a second each file gets a stat, and, when its size or time changed (or it is under three seconds old, since the time
counts whole seconds, or it is being waited on), a read and a hash of its bytes. Once a hash differs from what the world has, and
every file has held the same for 150 ms (so a half-saved file is never taken, and an edit of several files is one reload), Player runs
its ordinary `reload`, which keeps the person's feet and yaw: no new process or window. Sim tells Player the text of the file after its own
write (a move put down, an undo: `BrowserSink.wrote`), so the browser never reloads for its own write. What Player remembers is one
world's files: a crossing into a world with a different address forgets them, so the first look takes them as the world has them (going
to another local world, or coming back to one whose files changed meanwhile, is not a change); a reload of the same world keeps them.
`--no-watch` turns it off.

Not watched: files over the internet, a `.world` manifest's pieces (their hashes would refuse an edit), sounds, and state files. A file
newly added to the list takes its first look as what the world has, so a save between the Loader's read and that look is not seen.

## What lives elsewhere

- [Sim](../actors/sim.md): requests to create, destroy and edit parts.
- [Loader](../actors/loader.md): building what is new, the catalog, writing back.
- [Render](../actors/render.md): the copy of an edited mesh.
- [Surfaces](../actors/surfaces.md): documents and pages that reload their own source.
- [Parts and imports](parts-and-imports.md): ids and content keys.
- [Strangers' worlds](strangers-worlds.md): what an editor may do inside a world.
- The manual's actions and designs pages: how a world's code spawns and removes parts.
