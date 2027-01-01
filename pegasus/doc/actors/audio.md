# Audio

## In brief (checked against the code, 1 Jan 2027)

**For:** the sound the person hears, on the device's own clock (`pegasus\src\audioactor.cone`, `audiocore.cone`).

**Owns:** the mixer and the speakers.

**Works with:** Sim's snapshot says which parts sound and how; the frame as Render drew it gives the listener and
which world is heard; the Loader moves it the waves. A server has none.

**Large patterns:** a sound is a part's present state, not an event, so a late arrival hears what is playing; the
mixer's thread is fed through a ring and never waits; at most 24 of 32 voices go to placed sounds, loudest first.

**Open:** the microphone and people talking; sound blocked by walls; thread priority.

## The design as first written

The next paragraph predates Pegasus; Audio is now built.

Audio puts sound out on time. It owns the speakers and the mixer, and it never blocks waiting for Sim, the Loader or a world's code. Most of its design (where its sounds come from, its clock and thread, the microphone) is proposed, and is in Open. The island engine mixes on a thread of its own with a lock-free queue, but the mixer is driven from the view actor and there is no microphone; the studio has no audio of its own.

## The design

### Role

Audio mixes and plays the sound the person hears, on time. A missed buffer is a click, heard at once. Audio never blocks waiting for Sim, the Loader or a world's code ([The frame and its deadlines](../design/frame-and-deadlines.md)).

### Who it works with

The kinds of handshake are those of [Messages](messages.md); the proposed kinds are in the proposed table of messages there.

- **Player** ([Player](player.md)).
  - In: which avatar the person inhabits, so Audio places the listener for 3-D sound ([The person](../design/person.md)).
  - In: that a scene is left (`zoneGone`), so its sounds go.
- **Render** ([Render](render.md)).
  - In: the frame as drawn, the latest value: the head (the listener), the scene it shows and how brightly. Audio hears that scene and no other, and decides none of this itself.
- **Sim** ([Sim](sim.md)).
  - In: the newest snapshot Sim publishes after each step, which never changes after publishing; emitters are parts in it ([Sim](sim.md)). Audio runs on its own buffer clock and never holds a buffer back for Sim.
- **Loader** ([Loader](loader.md)).
  - A sound the Loader builds is built once and moved to Audio, its one user ([Arrival](../design/arrival.md)). What else comes from the Loader is Open.
- **The speakers.** In: the device's buffer clock. Out: the mixed buffer.

### What it owns

- The mixer.
- The speakers.

Who owns the microphone as a device is Open.

### How it spreads its work

Not settled (see Open).

## What exists today

- **Pegasus, `pegasus/src/audioactor.cone` and `audiocore.cone` (W155, 28 Nov).** `Audio` is its own actor, and real. It reuses Cone's `audiomixer` and `audiodevice`. Three modes: the speakers (a window; `audiodevice`'s feeder thread mixes on the device's buffer clock, 40 ms ahead, and the mixer's commands go in its lock-free ring, so Audio never waits for the mixer), a null device (a headless run, or no device: the mixer is rendered in the actor a wall-clock's worth a 10 ms tick, to nowhere, so a run counts what it would have played), and `--no-audio` (nothing is mixed). `pegasus-server` has no Audio; its stand-in drops what it is sent. What it takes: the newest snapshot (Row 2), where the parts are; `Audio.sample(SampleContent)`, a sound the Loader decoded (a WAV beside the world file, `sounds/glide.wav`) and moved here; `Audio.playOn(key, part)`, "play sound S on part P" from Sim (the rook's glide plays `glide.wav` on the rook); and the head as Render drew it, read as a latest value on Audio's own tick, as the listener. A sound is a 3-D source on its part (inverse-distance attenuation from 1.5 m, pan and head shadow by the mixer), follows the part as it moves, and is forgotten when it ends. Driven check `checkAudio` (`pegasus --checks`): a part to the right is louder in the right ear, louder in the left once the listener turns half a turn, quieter at 12 m than at 3 m; `PEGASUS_MUTANT=listener-ignored` fails it. A 30 s run on the laptop (28 Nov): device opened, 3046 buffers delivered, 0 underruns, worst feeder wake 1529 us late. `[differs: the feeder thread is not set to a high priority (audiodevice sets none), and the latency is the package's 40 ms ahead; Audio's own tick is 10 ms.]` `[FOR REVIEW: how a world declares a sound on a part is not in ConeScript; see `WI\content-language.md`, "Sound".]`
- **Pegasus, a world's sounds (sound 1, 31 Dec).** A sound is a part with a look (`LOOK_SOUND`, `messages.cone`): the snapshot carries where it is, how loud it is now, how far it is heard and the key of its wave (a recording's, or one baked from a sound a function makes, W737), so a late visitor hears the present state (an event would be missed). That settles how a world's sounds reach Audio. One pass over each new snapshot lists the sounding parts, and each 10 ms tick a voice is started (ramped up over 0.05 s), moved, turned or stopped to match. A wave loops, unless it is a recording its line plays once (`repeat: 1`): that one is started when first heard, not while the picture is dark, and not again in that visit (while its part stays in its world's snapshots, and until the world is left). A placed sound's gain is its loudness times an easing, 1 up to 60% of `heardTo:` and smooth to 0 at it; under 0.003 it holds no voice. At most 24 of the 32 voices go to placed sounds, the loudest at the listener; a sound heard `everywhere` plays on the ambience bus with no place. The Loader's `SoundMaker` sends each wave once; a wave that lands after its part starts then. `PEGASUS_AUDIO_WAV=FILE`, in the no-device mode, writes the mix to a WAV at stop. A looping sound starts `frac(part number × 0.618034)` of the way into its wave, so that two copies of one fire don't sound like one louder fire. `checkAudio` covers the voices (from looks made by hand) and the recording's header check, not the `SoundMaker` or the WAV file; `PEGASUS_MUTANT=sound-once-again` (a sound that plays once is started again) fails it.
- **Pegasus, sound follows the picture (W738, 31 Dec).** *How Audio knows the world:* it reads the frame as Render drew it (`DrawnFrame`), the same one that gives the listener. Its `zone` says which world is heard, and its `shown` how loudly: the jump fade's level, and 0 while the crossing space is drawn. Every voice's gain is multiplied by `shown`; at a change of zone the old world's voices stop and the new one's start in the same tick, over 0.02 s. No message about a crossing goes to Audio. It keeps the newest snapshot of each zone and lists the sounding parts of the shown one only. A zone's `playOn` is heard only while its zone is shown. A later zone's Sim and Loader send through `ZoneAudio` (`zonesinks.cone`), which tags what they send. *Leaving:* `Player.retireZone` tells Audio `zoneGone(zone)`; Audio drops the zone's snapshot, and each sound that no zone still holds leaves the mixer once its voices have ended (`Control.removeSound`, `reclaim`). One sent again before that stays; one still on its way from a left zone is dropped. A zone holds its own copy of a name whose content differs (two worlds' `sounds/glide.wav`). *The headset:* with `--xr` Audio opens the playback device whose name holds Oculus, Quest, Rift or Meta (or `PEGASUS_XR_AUDIO_DEVICE`), else the default, and says which. Not tried with a headset. A recording that fails is forgotten by the Loader, so reading the world again asks for it again. Checks: `checkAudio` (mutants `listener-ignored`, `sound-no-easing`, `sound-gain-at-once`, `sound-any-world`, `sound-in-step`, `sound-once-again`) and `tools\sound-portal-test.ps1`. `[differs: sounds of the person's own (their avatar's, the browser's) don't exist yet; only a world's voices follow the zone and `shown`]`
- **Island, `browser/src/audioview.cone`.** Audio is not an actor: `AudioView` lives in the view actor's state, and `audioFrame` runs once per frame from `publishSnapshot`. `[differs: the design has Audio as its own actor]`.
- **Island, sources of sound.** Sound is derived from the view's own state each frame, and the one world-driven sound is the balloon's burner, recognised by the part's name. The listener is the view's eyes, or the headset's head in the headset.
- **Island, the mixer.** Commands go into a lock-free single-producer ring consumed by the feeder thread of the device package. Automated runs mix in-thread to a null device, with a fixed 48000/60 samples per step so runs repeat. A server has no audio. The sounds are recipes, not files.
- **Cone packages `audiomixer` and `audiodevice`.** Voices through three buses (music, effects, ambience) and a master; priority voice stealing; spatial sound with distance attenuation, a pan law, a head-shadow low-pass filter on the far ear (no interaural delay, no head-related transfer function), Doppler shift, and occlusion as a number from 0 to 1 that the caller sets. Synthesised recipes for wind, brook, fire, footsteps on grass, wood and stone, and a bird. WAV decode. A test counts heap allocations across 600 rendered blocks. A bench measures a 10 ms block of 32 voices at about 0.2 ms with sample voices and about 0.9 ms with procedural voices (release build). The device keeps 40 ms of sound queued plus the device's own buffer.
- **Studio.** No audio code. A separate voice program owns the microphone and speakers and speaks the companion's replies.

## Open

These are proposed settlements, not decided design.

- **What Audio plays, and its deadline.** Proposed: the world's sounds placed in 3-D around the listener, the browser's own sounds, and the voices of other people; its deadline is every audio buffer, a few milliseconds. Recommended: this.
- **Where Audio runs.** Proposed: on the person's machine only; a server has no Audio. Recommended: yes.
- **How Audio spreads its work.** Proposed: a thread of its own at high priority, small and always ready; the mixer's render never allocates and never locks, and shares a single-producer queue of plain-data commands with the rest of the program, where a full queue refuses a command and counts it; mixing a few dozen sounds is light work. Recommended: this, as the packages are built.
- **What the mixer holds.** Proposed: voices, buses, fades, the choice of which voice to drop when there are too many, and the listener's state. Recommended: this.
- **Sound from the Loader.** Proposed: the Loader sends decoded sound as bulk; sounds that are recipes, not files (wind, a brook, footsteps), are made by Audio's own synthesis. Recommended: this.
- **Who owns the microphone.** Proposed: Audio owns the device and Player decides who hears it. Reason: capture runs on the audio buffer's clock, and echo cancellation needs the signal being played; every platform separates the device from the permission. Recommended: this. The stream goes to Player (bulk, on Audio's clock), which passes it only to those allowed.
- **Occlusion.** Sound blocked by geometry needs a number the mixer takes, and the geometry is Sim's collision shapes. Options: Sim sets occlusion per emitter in the snapshot; or Audio reads the immutable shapes. No source recommends.
- **People talking to each other.** Voice and text chat between people in a scene: who carries the stream, which codec, how the listener hears a speaker placed at their avatar, who may mute whom. Player's side (who hears the microphone, whom to silence) is drafted; the transport, which belongs with [Network](network.md), and the world's side are not.
- **Where an AI character's speech originates and how it is heard.** Depends on where an AI character lives, which is open.
- **Latency target.** The built feeder holds 40 ms queued; a deadline of a few milliseconds per buffer needs a smaller queue or a callback on the device's own thread. The target is unmeasured, and the callback depends on Cone letting a foreign thread call into it.
- **The browser tier.** The package design uses Web Audio in a browser, but nothing is compiled for it. Recommended: keep the mixer's core as portable arithmetic and do not let the tier shape the actor.
- **Not yet built:** streamed music, Ogg Vorbis and Opus decoding (Opus is the likely voice codec), a measured head-related transfer function, reverb zones.

### Deferred, with safety and identity

- **Muting.** Whether Player tells Audio whom to silence, or the snapshot omits that person's emitter. Recommended: Player tells Audio, since a mute should follow the person into every world. This rests on safety following the person into every world, which is deferred.

## What lives elsewhere

- [The frame and its deadlines](../design/frame-and-deadlines.md): why Audio never blocks on the other actors.
- [Isolation and ownership](../design/isolation.md): how a structure read by two actors is shared.
- [The person](../design/person.md): who may hear the microphone, muting, the body's privacy.
- [Sim](sim.md), [Render](render.md), [Player](player.md), [Loader](loader.md), [Network](network.md), [Messages](messages.md).
