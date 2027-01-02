# Player

## In brief (checked against the code, 1 Jan 2027)

**For:** acting for the person at this machine (`pegasus\src\playeractor.cone`).

**Owns:** input and its bindings (`inputmap.cone`), the menu, sheets and strip as state, the person's places and
choices, and the worlds held open: one Sim and Loader each, with the crossing between them (`crossing.cone`).

**Works with:** it sends Sim movement and look (latest values) and actions (events); tells Render what to show and
Audio which world is gone; asks the Loader to open worlds; and uses the Signer (`signin.cone`) to get the account
service's statement, which the world's server checks.

**Large patterns:**
- The privacy gate: a world gets only what Player hands over. Each stranger's world gets a different id.
- Devices end here: a world sees actions, not keys.
- The browser's own screens are Player's state drawn by Render, so no world can imitate its way into them.
- A portal prepares its far world on the person's ask, or on nearness only for a site already visited.

**Differs from the design:** accounts, profiles and signed statements are built; the notes' "deferred" identity
is partly decided in code. The browser's interface is plain code in Player, not a local world.

**Open:** the microphone; grants; safety and comfort (blocks, mutes, personal space).

## The design as first written

The next paragraph predates Pegasus.

Player is the actor that acts for the human at this machine: it establishes who they are, holds what is attached to them, and turns what they do on their devices into actions for the actor each is meant for. This note takes the position that Player is one actor and the browser's privacy gate: a world learns only what Player hands over ([Strangers' worlds](../design/strangers-worlds.md)). Much of who Player exchanges what with, and in what kind, is still open. The rules about identity, settings, safety and avatars are in [The person](../design/person.md); this note says what Player does and owns. The island has an action layer in its shell and a name for a person; the studio has a hand-written input cascade and no identity.

## The design

### Design choices

- **Player holds the person's choice of avatar for each world, and the camera's settings.** It forbids a world or an avatar choosing for the person. `[design choice]`

### Role

Player acts on behalf of the human at this machine. It establishes who they are (a signed-in account, or a guest) and holds what is attached to them: their resources and settings, browser-wide and for each world they enter, such as which avatar they use there and how its camera is set. It forwards what they do on their input devices as actions to the simulation, and to the other actors where an action is meant for them (a page they are typing into, the browser's own controls).

The avatar is a part in the world, and Sim's; its camera is a part of the avatar. A character run by an AI is not a Player (where such a character lives is in [The person](../design/person.md)).

### Who it works with

The kinds of handshake are those of [Messages](messages.md). The kinds of the rows the first browser is built to are decided there; the kinds of the rest are in the proposed table of messages there.

**The devices** (keyboard, mouse, controllers, hands, headset).
- In: what the person does on them, of four kinds ([Actions and triggers](../design/actions-and-triggers.md)). The browser's own controls stay live while text goes to a focused field ([Actions and triggers](../design/actions-and-triggers.md)); which inputs are reserved from worlds is deferred (see Open). The owner of raw streams (the microphone) is open (see Open).
- Bindings are triggers ([Actions and triggers](../design/actions-and-triggers.md)); a world sees the actions, never the devices.

**The client Sim of the scene the person is in.**
- Out: the person's actions; Player and Sim talk in actions, aimed by domain ([Actions and triggers](../design/actions-and-triggers.md)).
- Out: the avatar choice, which Player shares with Sim.
- What else passes between them is proposed (see Open).

**Render.**
- Out: which avatar the person inhabits, and how its camera is set ([The person](../design/person.md)).
- The head pose is read last by Render and never travels as a message ([The frame and its deadlines](../design/frame-and-deadlines.md)). In the headset Render reads the runtime at the predicted display time; on the desktop it reads Player's mouse look, a latest value Player publishes. In: the frame's display time and the head and hands as drawn, a latest value, so a ray means what the person saw. Player owns the controllers and the actions ([Render](render.md)).

**Audio.**
- Out: which avatar the person inhabits, so Audio places the listener for 3-D sound ([The person](../design/person.md)).
- Anything to do with the microphone is open (see Open).

**The focused page or document (a Surface).**
- Out: text, straight to the focused field ([Strangers' worlds](../design/strangers-worlds.md)). How the pointer reaches the page is open (see Open).

**The identity service (on a server).** Player establishes who the person is: a signed-in account, or a guest. What passes between Player and the identity service is deferred (see Open). Built since: sign-in through the [account service](accounts.md).

**Entering a world** goes through Player, and runs one sequence ([Worlds and scenes](../design/worlds-and-scenes.md)). The sequence starts the world's Sim (Player starts it for now and asks the Loader to open the world for it; the Loader moves the world image and Sim units to that Sim, see [Sim](sim.md)), hands it what Player gives that world about the person, chooses the avatar, and, for a portal, has the old world's Sim release the avatar. What is checked first, under the rule about origins, is deferred (see Open).

**A portal.** A portal is an imported part: a world can import parts published elsewhere, and a portal is one, made available by some world, placed in a host world and managed as an asset apart from the world it leads to. Its look is its own capability, not necessarily a live window. On proximity, a button or another trigger it gets ready; on entry it sends an action telling the browser "we are entering a new world", which goes to Player. Until decided otherwise, a portal prepares its far world only on the person's explicit ask, because preparing fetches from the far world's server, which would otherwise learn the person's address before they chose to go.

### What it owns

- The session: signed in or guest. What else the session holds is proposed (see Open).
- The person's identity, settings, grants and bindings, browser-wide and for each world they enter, written only by the person ([The person](../design/person.md)).
- The devices.
- The choice of avatar for each world and the camera's settings (see Design choices).

Not Player's: the avatar and its camera as parts, which are Sim's. The avatar's behaviour is always the world's. A person's own avatar from their store lends its look, if the world allows it.

### How it spreads its work

Player is one actor: its work is a sequence of handoffs down one stack (who they are, entering worlds, acting within one), so one coordinator fits. Subcomponents can come later. How it spreads its work over cores is not settled, and its cost is unmeasured (see Open).

## What exists today

- **Places, `playeractor.cone` (W699).** `places()` gives the listed places of the current world (title and name, as written; the first is always there, as "Start" when it has no title), and `jumpTo(name)` jumps to one: a doorway that is open closes, Render fades the view out (`fadeOut`), Sim moves the person (`jumpTo`), and `jumped` fades it in (`fadeIn`). An address or a chosen place that is the current world with `#name` jumps, with no doorway and no new load, whether it is typed in the menu's address field or chosen on the portal's page (`jumpWithin`). The menu's Waypoints page (the middle of the top bar, as the character) lists `places()` and a pick calls `jumpTo` (`fillPlaces`). In a world with scenes (W791, `scene` lines) it lists instead the world's own listed waypoints, then a row for each scene, with the other waypoints of the scene the person is in under its row (`fillScenePlaces`, `pickPlace`): a pick in the scene the person is in jumps, and any other crosses by the doorway and lands on that waypoint. A world with a server lists none there and says so. A written name that fits two places goes to the first, and Sim says so in the log (`doubtfulName`, `messages.cone`). `PEGASUS_JUMP=a,b` drives the jumps in a test.
- **Pegasus crosses a portal between two worlds, `playeractor.cone`, `crossing.cone`, `zonesinks.cone` (W151, 28 Nov).** A world's `portal(self, to: world, arrival: name, arrive: instant, mouth: .., near: ..)` makes Sim send Player two browser-domain actions (`BrowserSink` in `pegasuscore.cone`): `prepare` (on a click on the portal, or when the person comes within `near`, only for a far world on an origin the session already talks to; `--no-proximity` turns the proximity case off) and `enter` (the person is at the mouth). Player runs the design's six steps from `Crossing`, a state machine with no actor in it (`DO_PREPARE`, `DO_WELCOME`, `DO_SPACE`, `DO_INHABIT`, `DO_RELEASE`, `DO_RETIRE`, `DO_CANCEL`): it starts a second Sim and Loader (the Sim holds at its first steps), asks it to admit the person, tells Render to inhabit it when it has admitted and its builds near the arrival are delivered, releases the scene left (which fires Left), retires it and tells its Loader to release the content the next world does not also use. The time limit (60 s, `PEGASUS_CROSS_LIMIT_MS`; W793, it was 10 s, less than a large world such as the island takes to be read and built again) or `cancelCrossing` undoes it until the far scene admits. The doorway opened from the address or a menu holds the person stepped into it for the same limit. A world known not to open (its file cannot be had, or a mistake stops its reading so that it names nothing to build) is refused by its Loader and closes the doorway without waiting, for a scene and for any other world ("the world could not be reached"). `check crossing order` drives the order; `PEGASUS_MUTANT=release-before-admit` is caught. `--cross-at STEP` walks the headless person into the mouth, `--prepare-at STEP` clicks the portal ahead. Figures: `tools\portal-test.ps1`, `Sessions\lane-w151-portal-report-2026-11-28.md`. Not built: a live window through the portal; the browser's back and stop controls (only `cancelCrossing` exists, nothing calls it from the window); a shared world's crossing; the crossing space's fade and progress sign are not drawn (Render holds an empty space).

- **Pegasus, the headset steers the walk, `playeractor.cone` (W129, 28 Nov).** In `--xr` Player puts the head yaw Render drew last frame into the LookIntent every poll, so the person walks and faces where the head turns; on the desktop the mouse look is used as before. `steerYaw(xr, mouseYaw, headYaw)` is the choice; `--checks` has `check steer yaw` and mutant `walk-mouse-yaw` is caught. Not seen in a headset.
- **Pegasus, hands are the pointers under the simple_controller (W184, 29 Nov; desktop checks only, nothing seen in a headset).** Meta's runtime reports both hands on `khr/simple_controller` (active, aim valid) once the controllers are put down, and Player took that as a controller held, so tracked hands never pointed. Now `XrHands.takeHands` counts a controller as held only when it is active and not the simple_controller; otherwise a tracked hand with an aim pose is the pointer and its pinch the trigger, with the simple_controller's select (read as the trigger) folded into the same trigger by taking the larger, so one pinch seen by both paths is one press (one hysteresis state per hand). Touch controllers act as before and picking one up switches back. `pegasus-xr.log` gains `pointer now the hands|the controllers (left <profile>, right <profile>)` on each change, and pull lines say `pinch+select` when both fired, each with its ray and the part its beam meets. `check hands` covers the cases; mutant `simple-controller-held`.
- **Pegasus skeleton, `pegasus/src/playeractor.cone` (W110, 28 Nov).** A `Player` actor: the shell (main thread, which owns the SDL window) sends it an `InputSample` each poll; it writes `MoveIntent` and `LookIntent` latest values (the look is the desktop's mouse-look slot Render reads) and turns a left click into an `Action` aimed along the `DrawnFrame`. It starts the scene's Sim in one function, `startZoneSim`, then sends the Loader `openWorld`. Headless (`--steps N`) it runs a script instead of input. Interactive input built but not yet tried by hand.
- The island's shell (`browser\src\browser.cone`, in `C:\src\pegasus3d`) reads window events on the main thread, turns them into actions with the Cone `input` package (bindings in `browser\src\walk.cone`), and builds the frame's input. Held state travels as numbered input samples and edges as reliable commands (`browser\src\simview.cone`). The keep: signals resolved through bindings into actions. `[differs: this is the shell, not an actor, and there are no contexts a world declares.]`
- The island's headset hands come from `browser\src\xrhands.cone`; Render reads the head at the predicted display time inside `drawXr` (`browser\src\renderactor.cone`) and returns the hands in the draw's reply, one frame late. The keep: Render reads the head. `[differs: hands travel through the shell into the next frame's input.]`
- The island's identity is a name string (`--name`) and a play token that authorises a firewall rule (`browser\server\request\`, `browser\src\requestplay.cone`); the token is not an identity the simulation sees. `[differs: no account, no guest, no per-world id.]`
- The studio (`guidebrowser\src`, branch `incubator-archwalk17` of `C:\src\pegasus3d-wt-incarch17`) tests input in a hand-written cascade in `fn event` (`guidebrowser.cone`): web focus, edit focus, palette, keyboard, desktop, chips, pages, then parts. The keep: the browser's own interface and the focused page win before the world. `[differs: a cascade of tests, not bindings; the palette acts by direct state changes; the file xr.cone duplicates the island's stick and trigger constants.]`
- The studio's visitor is a free-flying eye with no avatar, name or identity.
- **Pegasus, the headset's real steps (31 Dec; `playeractor.cone`; `tools\room-steps-test.ps1`, mutants `room-not-sent` and `room-not-walked`).** Every `MoveIntent` Player writes, from input or the script, carries the last ray's `walked` (as `room`) and `headUp` (as `roomUp`), so the stick and the steps move one person in any mixture. `PEGASUS_XR_SIM`'s `realstep X Z MS` walks a simulated wearer: Player moves a head offset that it sends Render (`simHead`), and reads the steps back from the ray, as a headset's. The way back to a world (`standing`) goes to the eyes' place, so includes the lean.

## Open

- **The form of the browser's own interface.** Built so far as plain code; no record found settles it. It is the palette, keyboard, HUD, error card and the prompts no world may draw. Options: a trusted local world with its own Sim, written in the content language, drawn above the worlds and tested first for clicks; or plain code inside Player. Recommended: the local world, so one model of parts and triggers serves everything. The cost is that the browser's most trusted prompts then depend on the content language's runtime being correct. Rows of [Messages](messages.md) that depend on this are marked.
- **Preparing and entering** are settled as two requests, with the crossing's order and when a portal prepares, in [Worlds and scenes](../design/worlds-and-scenes.md), crossing a portal. Still proposed: Player's own interface shows the destination a portal names before crossing, as a browser shows a link's address, because a host world could dress any portal to look like another; and an imported part's code runs in its host with the host's authority, except the portal's requests, which Player judges. Recommended: yes.
- **Navigation.** What an address names (a world, a scene, an arrival), history, back and home. Options: an address names a world and the world says where a person arrives. Recommended: none yet.
- **Who fetches the person's avatar file into a world, and how other people's browsers get it in a connected world.** Options: from the person's own store; through the world's server. This touches the Loader and the origin rule.

- **The microphone.** Options: Audio owns the device and Player decides who hears it; Player owns both. Recommended: Audio owns the device, because capture runs on the audio clock and echo cancellation needs the speaker's signal.
- **The order in which a signal is resolved.** Options: reserved inputs, then the browser's controls, then the focused page, then the world's actions in the contexts switched on; or another order. Recommended: that order.
- **Player's clock and cost.** Proposed: Player works on the frame's clock, with a light job each frame (reading signals, resolving them through bindings, forwarding). Recommended: this, to be measured.
- **The proposed handshakes with the devices.** In: signals (a key down, a stick's position, a hand's pose, a button), read each frame. Out: vibration. Recommended: this.
- **The proposed handshakes with the client Sim.** Out: movement and look intents, sampled with a sequence number, as state; the person's actions as events (press along a ray at the time of the frame drawn, a button or gesture action, the world's own actions bound to keys); grants the person has given this world (microphone, hands, eyes, face, the room's shape) and withdrawals. In: admitted or refused; a being offered to inhabit; requests for a grant, which Player answers in its own interface; the world's declared actions (names, value types, contexts, suggested inputs); a page was clicked and offers focus; which contexts are on (on foot, a menu, typing). Recommended: this.
- **The proposed handshakes with Render.** In, as a latest value: when each frame was drawn and where the head and hands were, so a point means what the person saw. Out: the inhabited avatar as an event, with a mode (eyes, chase, spectate); the browser's own interface, drawn over the worlds (its form is the first question above). Recommended: this.
- **The proposed handshakes with Audio.** Out: who may hear the microphone. In: the microphone as a stream, passed on only to those Player allows. These rest on who owns the microphone (above).
- **The pointer on a focused page.** Typing goes straight to the focused page ([Strangers' worlds](../design/strangers-worlds.md)). Proposed: the pointer goes straight to the focused surface too and through no world, so a world adds no step of delay and cannot read it; focus is Player's. Recommended: yes.
- **The browser's own controls.** Proposed: back, home, leave, open a world, mute, switch camera, settings, the safety menu and panic mode are handled inside Player. Recommended: yes.
- **What else the session and Player hold.** Proposed: the session holds the worlds open, which world the person is in, and focus; the person's settings are kept in layers; Player holds the worlds' declared actions, how each binding was resolved, the reserved inputs, the browser's own interface (the palette, keyboard, HUD), and device settings kept apart because they do not travel to another machine. A world's data about the person (inventory, progress, rights in that world) is not Player's: the world's server keeps it. Recommended: this.

### Deferred, with safety and identity

- **Identity.** Options: one browser key every world sees; a server token bound to a name; the browser's own identity service with a separate id per world, a signed statement to the world, and guests first-class. Recommended: the identity service, which lets a world be told only what Player hands over and still lets ownership and payment sit on the account. On it rest: sign-in by whichever way the person uses, which the browser draws and no world can; the account, synced settings and a signed statement for each world coming back; the signed statement handed to the client Sim of a world being joined, which the world's server checks itself; a world's data about the person kept under that world's own id for the person.
- **The rule about origins at entering.** Proposed: entering a world first checks the origin rule (the origin decides what an asset may do).
- **The browser's own prompts and reserved inputs.** Proposed: the browser draws its own prompts (sign-in, consent, permissions, the controls review), which no world may draw, and keeps its reserved inputs (the exit chord, the menu button). Question: which inputs are reserved?
- **Safety and comfort.** Proposed: blocks, mutes and the personal-space bubble follow the person into every world and are never shown to one; Player sends Render comfort effects to draw (a vignette), whom to hide and the bubble, and sends Audio whom to silence. Comfort reshapes some actions on the way (a smooth turn becomes snap turns).

## What lives elsewhere

- [The person](../design/person.md): identity, settings, grants, safety, comfort, avatars and where an AI character lives.
- [Strangers' worlds](../design/strangers-worlds.md): what a world may learn and the prompts the browser keeps.
- [Actions and triggers](../design/actions-and-triggers.md): the action, the trigger, the four domains and bindings.
- [Parts and imports](../design/parts-and-imports.md): portals and avatars as imported parts.
- [Worlds and scenes](../design/worlds-and-scenes.md): entering, scenes, the world's owner.
- [Messages](messages.md): every message to and from Player, by kind.
- [Sim](sim.md), [Render](render.md), [Audio](audio.md), [Surfaces](surfaces.md): the partners.
- [Server](server.md): the identity service.
- The manual's visitors, avatars, outside and overlays pages.

- **Pegasus, controllers and a gamepad (W147, 28 Nov).** `HandRay` carries the headset sticks' walk and strafe (W678, below); Player adds them (and a gamepad's left stick, `InputSample.walk`/`strafe`) to the keys' intent. A trigger pull on either hand is a press along that hand's ray. The gamepad's south button presses along the look. Not seen in a headset.
- **Pegasus, a pinch is a press (W158, 28 Nov).** With both controllers put down, Render's tracked hands are the pointers (`XrHands.takeHands`) and a pinch past 0.75 (let go under 0.5) is a trigger pull along the hand's aim ray, counted in `HandRay.pulls` as the controllers' pulls are; Player's `press` is unchanged. `--checks` has `check hands` and mutant `pinch-inverted` is caught. Hand tracking is on since W175 (29 Nov; see [Render](render.md)); not yet seen in a headset.
- **Pegasus, running is a held press (W635, 24 Dec).** The action `world.walk.run` (left stick held in, Shift, or the pad's left stick held in; `pegasus/data/input-bindings.map`) goes into `MoveIntent.run`. A world that takes the `left-stick-click` slot hides it, as slots do. The simulator presses it with `stickpress on|off`.
- **Pegasus, walking and turning with the headset's sticks (W678, 26 Dec).** `WalkStick.step` (`pegasus/src/walkstick.cone`), once a frame, takes both sticks, the head's yaw, the frame's time and the person's choice, and gives the walk in the head's frame and how far to turn the headset's space. Sim and the wire are unchanged. The **heading** is the way the head faces when a stick leaves rest, and only the sticks' own turning (or an arrival) moves it, so a glance aside does not bend the path.
  - Way 1 (the default), turn without strafing: the left stick's angle off straight turns (none to 8 degrees, up to 100 degrees a second at fully sideways) and the forward speed falls from 45 degrees to nothing at 90. The right stick pushed sideways does nothing (strafing is for combat, not designed yet).
  - **The right stick scrolls lists** (27 Dec): pushed up or down, a row each 150 ms, while the right hand's line is on the menu's cards, the portal's list or a sheet with an open drop-down. It then does not climb in flight; elsewhere it climbs and descends. The left stick scrolls nothing.
  - Way 2: as 1, but a stick that leaves rest more than 65 degrees off straight strafes until it is back at rest; the right stick turns by 30 degrees.
  - Way 3: as before W678.
  - Turning is in steps of 10 degrees (the default) or smooth. The menu, a sheet or the ring open turns nobody.
  - The choice is on the You screen's **Walking** tab (actions `browser.walk.way` 1-3 and `browser.walk.turning` 1-2), kept in the person's file (`walk N`, `turning N`).
  - `HandRay.walk`/`strafe` carry that walk; `stickWalk`/`stickStrafe` carry the left stick itself, for the ring; the lists read the right stick (`rise`) and the right hand's ray (`rightFrom`/`rightAlong`). The simulator's `sticks LX LY RX RY MS` and `where` drive it; `--checks` has `check walk stick`, with its mutants.
  - Climbing the stone lighthouse's stair (driven run, W678): a constant left stick 46 to 54 degrees left of straight climbs it steadily; at 58 the person catches for a few seconds, and at 64 they hardly gain.
- **Pegasus, the headset's left controller (W683, 26 Dec; `walkstick.cone`, `playeractor.cone`, `data/input-bindings.map`).** The grip (`person.speed.up`) steps the speed through 1.4, 2.2, 3.2 and 4.5 m/s; a press at the top, or a second of standing still, goes back to 1.4. The stick's click (`person.walk.keep`) keeps the person walking along the heading with the stick let go, until a second click, the stick pulled back (which goes to 1.4), an open menu or sheet, or another world. The right controller's A (`person.jump`; W783, since the left thumb cannot push the stick and press X) jumps and is sent for at most 0.4 s a press; in Build, A keeps its tool lines and does not jump, and a world that binds `primary` takes it. A speed over 1.4 is sent as `run` with the wish scaled by speed over `RUN_SPEED`. X does nothing, the left grip takes nothing, and the stick held in no longer runs. The marker (`marker.cone`) works in Build only (W783; in the headset B, A and the right stick's click, on the desktop M, N and X), and leaving Build switches it off.
- **Pegasus, sitting (W784, 2 Jan; `playeractor.cone`, `data/input-bindings.map`).** In Explore the right B (`person.sit`) sits the person down and stands them up: Player sends `Sim.sitOrStand` unless the menu, a sheet or the ring is open, and when Sim answers `sat` it stops a walk kept going. In Build B keeps its own lines, and a world that binds the `secondary` or `radial` slot takes it. There is no key on the desktop. The menu's page of buttons says it.
- **Pegasus, the headset's hand on a held part (27 Dec; `playeractor.cone` `useStep`, `handStep`).** Sim tells Player when the hand holds a part (`BrowserSink.holds`) and tells Render in the snapshot (`held`, `heldAt`). While it does, the right trigger sends `useHeld` and presses nothing, the right stick's Y is `carryPart`'s push instead of a scroll or a climb, and the carry follows the right hand's ray. A trigger already down at the grab says nothing until it is pulled again.
