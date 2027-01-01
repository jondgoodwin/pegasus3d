# Server

## In brief (checked against the code, 1 Jan 2027)

**For:** holding the truth of a shared world (`pegasusserver\src\pegasusserver.cone`).

**Owns:** a server Sim and a Loader (both from `pegasuscore\`, the browser's own), its X25519 key
(`serverkey.cone`), and with `--store FILE` the world's saved state (`worldstore\`, `namedstore.cone`).

**Works with:** clients over [Network](network.md), and the account service only through its public keys.

**Large patterns:**
- The same code as the browser, with stand-ins for display and sound.
- People join by a statement signed by the account service. Joining by bare name must be asked for (`--dev-names`).
- One writer actor commits off the step, and a press is reported applied only once it is on disk.
- A client whose copy of the world differs from the server's is refused.
- A changed world folder starts a new instance; running ones keep their definition. A server with nobody in it
  for 30 s saves and rests.

**Differs from the design:** one world and one Sim per instance, not several scenes. Saved state and admission,
listed as open below, are built.

**Open:** the world's owner; many scenes on one server; who may run a server; how old instances retire.
Gap: the connection is not encrypted and the published server key is not used on it.

## The design as first written

The next paragraph predates Pegasus; the studio and island sentences describe those programs only.

The server is the program that runs a shared world. It holds the truth of the world: it runs one server Sim for each scene it hosts, and admits and serves the people who join. Most of its design is undecided. The island engine's `--serve` mode already runs one headless server on one machine for eight players with admission by a firewall rule per address; the studio has no server.

## The design

### Role

The server owns the truth of a shared world. A world with no server runs whole on the person's machine; a shared world's outcomes are decided on the server, not by a client's word. A server may host several scenes, each with its own Sim, and nothing assumes one world per server. A world also has a world-level owner beside its scene Sims; its role, what it holds and where it runs are Open.

The server runs the Sim program in the server role, with a Loader that builds only what Sim needs ([Sim](sim.md), connected play).

### Design choices

- **A server reads its world from files deployed beside it, or by address, by the browser's own Loader.** `--world-dir` with `--world-url` reads the folder; `--world ADDRESS` fetches the world over the web (`webfetch`, the browser's client, so the server links TLS), tells clients that address, and does not watch it. Imports, used designs and the state file follow the same path rules either way. For the folder, whoever runs a world's server is its publisher, or acts for it, so the server is the world's origin and has no one to verify the world against over TLS. Deploying is copying the world's folder to the server: its rendering file (or the manifest of its rendering files, [Arrival](../design/arrival.md)) and its state file, which is also served beside the rendering file for joined computers ([Worlds and scenes](../design/worlds-and-scenes.md), a world's state and its rendering). The server loads the rendering, then the state. Provenance for people is kept where it matters: each client fetches the world from its origin over https, and at joining the server's sum of the rendering must equal the client's, so a client never plays a world other than the one its origin signed, and a server running a stale copy is refused with a clear reason. Updating without a restart: the server watches the folder, and a new instance of a scene starts from the new definition, while running instances keep theirs ([Worlds and scenes](../design/worlds-and-scenes.md): an instance is never patched live). A world read by address is checked against its origin only as far as https checks it; further verification, for a host running worlds it does not publish, comes later. `[design choice]`

### Who it works with

The kinds of handshake are those of [Messages](messages.md); the proposed kinds are in the proposed table of messages there.

- **Client Sims**, over [Network](network.md). Each server Sim carries a state and event conversation with the client Sims. The server supports many connections.
  - Each scene's snapshot goes out as a shared part encoded once for everyone and a personal part for each client ([Sim](sim.md), connected play; the cells that hold them are in [Network](network.md)).
  - Decided provisionally under delegation: each person's input is read from that connection's own latest-value cell once a step (see [Network](network.md)).
- **An identity service.** How a person is identified to a world's server, and what the server learns of them, is deferred (see Open). Built since: the [account service](accounts.md)'s signed statement.
- **The Loader** ([Loader](loader.md)). The server's Loader builds only what the server's Sim needs.

### What it owns

- The scenes' Sims and the truth they hold.
- The world's saved state, where the world is saved on the server: built, with `--store` (`worldstore\`); the wider questions of saved state are under Open.

### How it spreads its work

Each scene it hosts has its own Sim, as a separate actor doing its own simulation. How a single scene's work spreads is in [Sim](sim.md); how many connections are served across cores is the network library's design.

## What exists today

- **Pegasus, a shared chessboard, and two worlds served as two processes (W229, 30 Nov; `pegasus/worlds/chess.ddd`, `chess.state.ddd`, `pegasus/tools/chess-test.ps1`).** `chess.ddd` is `first.ddd`'s island and board with a whole set, each piece one shape (one part on the wire). Its rules are `first`'s: click a piece, click a square, it glides there; no rules of chess. The server keeps where each piece is for as long as its process runs, with or without anyone there, and tells it to whoever joins; **nothing is saved to disk, so a restarted server has every piece at home.** `held` is one state field, so two people share one hand. A client does not run the click rules, so it plays no glide sound. One `pegasus-server` serves one world on one port, so a second shared world is a second process on a second port. Test: `chess-test.ps1` (mutant `pieces-forgotten`).

- **Pegasus, the server's state file and the address clients use for it (W161, W162, 28-29 Nov; `pegasuscore/src/loaderactor.cone`, `worldfetch.cone`, `simactor.cone`, `netplay.cone`, `pegasusserver/src/pegasusserver.cone`, `pegasus/tools/portal-server-test.ps1`).** A world is split in two files: its rendering (what a client fetches) and its state (the rules and fields only the server decides, `NAME.state.ddd` beside `NAME.ddd`, which a joined computer also fetches). The rendering's root part carries the pointer, as text: `worldState(server: "host:port")` for a world that has a live server, or `worldState(file: "x.state.ddd")` for a world run whole with its state in another file. `pegasus-server` run on `NAME.ddd` fetches or reads `NAME.state.ddd` by that name (the pointer to a server does not name a file) and adds it to the rendering, each line indented once, so the state file's top level is in the root part's scope. The server's sum of the rendering, which covers parts only, equals what a client holds, so the join's definition check is unchanged. A client reaches the pointer's server by `host:port`: the host is a name (looked up by the system, IPv4 only) or a dotted IPv4 address, so `127.0.0.1:47117`, `localhost:47117` and `example.com:47117` all work; before W162 only `localhost` did. An address that cannot be read (no port, a port over 65535, a malformed IPv4 number) is refused with its reason, and the world is not run whole in its place. A server holds a prepared client (`C_PREPARED`) as a row with no slot, no person and no place in the snapshot until `C_ADMIT` (W161). `[differs: no per-address cap on prepared connections; a server is reached over IPv4 only]`

- **Pegasus, `pegasus-server` reads its world from a folder (W160, 28 Nov; `pegasusserver/src/pegasusserver.cone`, `pegasuscore/src/worldfetch.cone`, `pegasus/src/webfetch.cone`, `pegasus/tools/folder-test.ps1`).** `pegasus-server --port PORT --world-dir FOLDER --world-url URL [--steps N] [--loopback] [--until-empty] [--impair L L J]` loads the world named by the last part of URL (a file, or a `.world` manifest, whose sizes and hashes the Loader checks as W156) from FOLDER. The server tells clients URL at the join (the Welcome; a client started with `--world-from-server` fetches from there over https), and a client that built from a definition that differs from the server's (its part count and definition sum, sent as the new reliable message `C_DEFINES`, wire version 3) is refused: the server prints both counts and sums and hangs up, the client prints its own side and ends a few steps later so the message is sent first. `--world FILE` (a local file, no address for clients) still works; an `http(s)` address after `--world` is no longer accepted. **The cut:** the Loader's `Fetcher` read a URL with `actorhttp`'s `HttpClient`; that now sits behind a new actor trait `WebFetch` (`get(loc) Fetched`) given to the Loader at construction. The browser gives `HttpFetch` (new `pegasus/src/webfetch.cone`, the old client code moved unchanged), the server gives `NoWeb`, which refuses any address. `pegasuscore` therefore no longer imports `actorhttp`, `httpclient`, `http` or `tls`, and nor does the server. **Watching:** the server reads the world's text from the folder every second; when it changes and the same changed text is seen twice (a half-written file is not taken), a **new instance** (a new Sim and Loader) starts from it on the next port (PORT+1, +2, ...; with PORT 0, the system's choice), and the older instances keep the definition they started with. Which port a new joiner is sent to is not designed yet (a scene's instances on one endpoint are the open "One server, many scenes"); old instances are not retired (they end by `--steps` or `--until-empty`, or when the server does, which is when its newest instance ends). **Compile memory (conec peak working set, laptop, release, clean build, sampled every 150 ms):** the server's own compile 1,552 MB, against 1,700 MB for the same tree before this change (W149 measured 1,781 on its tree); `pegasuscore` alone 1,722 MB, against 2,124 MB. The cut saved about 150 MB for the server, not the 390 browser-arch expected, and the server's compile still does not fit the Linux machine's 1,200 MB cap; the floor is the dependencies' own (`partbuild` 1,086 MB). Tests: `tools\folder-test.ps1` (the folder server with clients fetching from `https://ddd.jondgoodwin.com/pegasus/worlds/first.ddd`: joined, 0 part-hash differences; a changed file makes instance 1 with the new part while instance 0 keeps its 74 parts; a client with the old definition is refused by instance 1 with the reason on both sides). **Since 29 Dec (one world loader):** `NoWeb` is gone and `webfetch\` holds `HttpFetch`, which the server uses too, so it links `tls` again (the compile memory above was not measured again); `--world` takes a file or an address; a world with imports is served; the server no longer counts the world's keys beforehand.

- **Pegasus, `pegasus-server`, a program of its own (W149, 28 Nov; `pegasusserver/`, `pegasuscore/`, `pegasus/tools/net-test.ps1`).** `pegasusserver/src/pegasusserver.cone` is a small executable (about 130 lines: arguments, the world's key count, a stand-in actor `Mute`, and the start-up Player did for `--serve`); it builds with `pegasusserver\build.ps1` into `build\release\pegasus-server.exe`. Usage: `pegasus-server --port PORT --world FILE [--steps N] [--loopback] [--until-empty] [--impair LOSS LATENCY JITTER]`, and `--checks` (the shared code's checks: connected play, rules, picking, blend, mesh cache, world fetch). It runs the same Sim (server role) and Loader (`simOnly`) as the browser, because both are in the library package `pegasuscore/` which the browser, `pegasus/`, also imports; Sim and the Loader send to the display and the sound through two actor traits (`RenderSink`, `AudioSink`), which Render and Audio meet by their behaviours and the server's `Mute` meets by taking everything. It imports no window, Render, Player, Audio, XR or SDL code, and the Windows program starts with no `SDL3.dll` beside it (the SDL binding still compiles in, below Cone's `sculpt` package). `pegasus --serve` is retired: it prints a pointer and exits 2. `net-test.ps1` glide, glideloss, lamp, light and rejoin run against it (MATCH); `-ServerExe` names another server (a `pegasus.exe` is run as `--serve`, for the old program's number). Measured on the laptop, `tools\fixtures\first.ddd`, cold mesh cache: both the old `--serve` and `pegasus-server` run at 25 to 27 MB peak and build the 70 meshes in 280 to 390 ms: **the server's Loader still builds each mesh in full**, and `shapesOf` takes the collision and pick boxes from the built mesh's bounds (W121); there is no shape-only builder yet (a design question for browser-arch). Open: the compile of the server needs 1,781 MB peak (release, Windows working set) of which `pegasuscore` is 1,930 MB and a program that only imports the same dependencies is 1,030 MB, so the server does not yet fit the Linux server's 1200 MB cap; see the lane's handover.

- **Island, `browser/src/server.cone`, `simactor.cone`.** `--serve PORT` runs the same `SimActor` as single player, with no window, GPU or sound. The main thread loop collects fixed steps, calls `serveTick`, blocks until the tick is served, and sleeps 2 ms. One world, one scene, eight players (`MAX_PLAYERS`). `[differs: the design has several scenes and many connections]`.
- **Island, admission.** A client sends `Hello` with a name within 600 ticks or is refused. The name is at most 24 characters, letters, digits, space and `. _ -`, unique ignoring case. The protocol version (7) is checked. A refused client is hung up 30 ticks later. A leaver's being is despawned; a rejoin is a fresh join. There is no login and no encryption, and a name is not identity.
- **Island, deployment, `browser/server/`.** A headless Linux build through an SDL stand-in (`sdl3shim.c`), `deploy.sh`, `build-on-vm.sh`, and a systemd unit. It runs on one cloud machine (Ubuntu 24.04, 2 vCPU, 4 GB) that also serves the project's websites, on one UDP port, as a non-root user, logging to journald.
- **Island, measured on that machine:** idle at 2.9% of a core and 101 MB resident; about 9 s of world build at start; the scripted two-client test passes against it with round trips of 39 to 64 ms and no corrections.
- **Island, admission by approval.** The UDP port is open only to approved addresses, enforced by the firewall on the machine and by the cloud network rule. The browser's "Play with others" panel (`requestpanel.cone`, `requestplay.cone`) sends an HTTPS request to a small endpoint (`browser/server/request/`) that records the name, a message, the address and the time; a body of 1 KB at most, six requests a minute per address with a burst of three. It changes no firewall rule by itself. An operator approves a name, which adds the address to the firewall and issues a random token the browser stores; a later request carrying a valid token moves the allowed address. `Join` switches a running single-player browser to the server (`goOnline`).
- **Island, known defects** in the server's own status notes, not rechecked on master: a being's slot leaks on join, the rate limit counts all connections and not one address, and the spawn counter only grows.
- **Studio.** No server, no network play. A world is fetched from a site that serves plain files.

## Open

- **The world's owner.** Its role, the state it holds (world-wide state, what a person carries from scene to scene), where it runs, and who starts the world's scene Sims. Recommended: none yet; it is designed with Sim.
- **What a server runs besides Sim.** Proposed: a server has no Audio, Surfaces or Player, and, as [Render](render.md) decides, no Render. Recommended: yes.
- **The server's clock and what it keeps.** Proposed: the server runs on its own step clock, not the clients' frames; the server Sim keeps the catch-up a late joiner receives. Recommended: this.
- **What serves a world's files.** Options: the project's existing web server first; a Cone server in files mode later; one general server (`--serve ADDRESS`) that does both. Recommended: the existing web server first.
- **Admission and scale.** Built since in Pegasus: a joiner gives a signed statement from the account service. Options as written: approval by firewall rule (the island); a token per person with an address that moves; public access for invited visits; encrypted and authenticated packets. The number of players a server accepts per core is unmeasured; the network plan is a hundred to a thousand. Recommended: tokens first, then the rest as the network library gains encryption.
- **Saved state.** A world's lasting values are kept by its server (built). Still open: what "saved" means in the language, whose servers hold a home island, and a ledger for ownership and credits. Recommended: three records per person on the project's servers (who they are, what they own, their island), with the world told what the person owns by a claim in the statement, and a world's own data kept by that world's server under the world's own id; the business side is the author's to decide.
- **Who may run a server.** Whether strangers may host worlds with our identity service, and what a stranger's server may ask of it.
- **An AI character's home.** Where a character's mind runs and how it reaches the scene's Sim (a service the world's server runs is one option) is open.
- **One server, many scenes.** How a person moves from one scene's cells to another's on one endpoint, are designed in outline only.

### Deferred, with safety and identity

- **Identity.** Largely built since (see the [account service](accounts.md)), with no record found that it is agreed. Proposed: our own identity service, with other companies' logins only as ways into it; a separate id for the person in each world by default; a signed statement for the world they join, carrying that world's id for the person and claims such as "guest" and what the person owns, which the world's server checks itself; guests first-class; ownership and payment on the person's account. Reason: every platform studied converges on it, it lets a world learn only what is handed over, and it still lets a marketplace work; it sets the business's account model. Recommended: this. The service itself is undesigned: accounts and sign-in ways (passkey, email, linked logins), recovery (designed with the same care as sign-in), a second factor, parental links, where it runs, and how the world's server learns the service's signing key. No source designs it.

## What lives elsewhere

- [Local and connected](../design/local-and-connected.md): server truth, prediction, what rules run where.
- [Worlds and scenes](../design/worlds-and-scenes.md): scenes, the world's owner, instances and saves.
- [The person](../design/person.md): the signed statement, per-world identity.
- [Network](network.md): the library, the wire, admission limits.
- [Sim](sim.md), [Loader](loader.md), [Player](player.md), [Messages](messages.md); the manual's distribution page.

- **Pegasus, `pegasus-server` takes a world at an address (W149b, 28 Nov; `pegasusserver.cone`, `pegasuscore/src/xrlog.cone`, `tools\https-test.ps1`).** After the merge of the https work (W150): `--world` may be an `http://` or `https://` address (it is not fetched by the program's main; the Loader fetches it, and the server counts no keys then). A client started with `--join HOST:PORT --world-from-server` against `pegasus-server --world https://ddd.jondgoodwin.com/pegasus/worlds/first.ddd` was told the address, fetched the world itself, joined, and its checks passed (0 mismatches, 200 snapshots, 0 hash differences). `https-test.ps1`'s connected test now starts `pegasus-server.exe` (no `--keys-from`). The XR log's two helpers `xrLog` and `vecText` moved to `pegasuscore/src/xrlog.cone` because Sim writes a line to it for each press.
