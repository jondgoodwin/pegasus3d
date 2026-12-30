# W696 particles(...): handover from lane 6556 (context limit). NOTHING IS COMPILED OR RUN YET.
Read: brief; C:\src\zz-lane-checkpoints\row-W696-design.md (with "Corrections"); C:\src\zz-lane-checkpoints\lane-6556.md.

## Done (this commit)
- partbuild: ParticlesRec/ParticlesMade/noParticles/PARTICLES_GLOWING/SMOKY (partbuild.cone), ATMOS_PARTICLES + PartAtmosphere.particles
  (builder.cone), ToolValue.Particles (handles.cone), toolParticles (tools.cone), vocab.list row `particles`, gen_vocab "Speed","Rate",
  vocabgen regenerated.
- conescript: N_PER_S=262 + "/s" in names + lexer branch; Ty.Rate (enum end, tyName, unitDim, isRateTy); new src/particleargs.cone
  (particleArg for from/size/color; needs Ty.Color curves, below).

## Left, in order
1. understand.cone call() (param loop, at `let got = if place >= 0i64 ...` ~l.4500): when callee is the one name "particles", ask
   `particleArg(self, params[p].name, &args[i].value, scope)` first (Some(x): got = x). Watch knownKinds/oneKind and the
   "no such call" checks walking disc(...)/curve(...) in a maker (test will tell).
2. curve.cone: color curves. kind Ty.Color, `values` holds 5 per point (colorNumbers in particleargs.cone); curvePoints accepts
   color()/srgb(); curveWords writes n=0 for a color curve (and sizes it so); understand.cone curveCalc (~l.5960) refuses `name(t)`
   of a color curve; plainNumber already refuses (kind != Pure).
3. emitting: formula: parser.cone lightStrengthArg (l.543) also returns the `emitting:` arg of callee "particles" (then expand.cone
   needs nothing); understand.cone ~l.2990 run strengthFormula for Kind.Atmosphere too; in strengthFormula replace the arg with
   `true` (Expr.Truth) and addDerive(Target(P_EMITTING = 1031, slot)) wanting Ty.Truth; add the branch in addDerive (~l.5381); check
   addDerive/calc handles Truth. Check `var burning` read there is not held (heldInMaker uses lightStrengthArg: ok).
4. pegasuscore messages.cone: PARTICLES_ALIVE_MAX=5000, PARTICLES_DRAWN_MAX=20000 (one place), LOOK_PARTICLES=9, a SHADER_PARTICLES,
   MaterialContent gets `particles: Option[ParticlesRec]` (constructors: loadercore.cone:682, pegasus materialcheck.cone:24,
   surfacecheck.cone:49), Snapshot gets `clockStep: u64`.
5. Loader: worldimage.cone lookPartsOf (~l.620-700): for ATMOS_PARTICLES cap rate*lifetime to PARTICLES_ALIVE_MAX and tell
   (problems.push); key = 24-bit hash of record words + path (seed too: hash of path); look: kind=LOOK_PARTICLES, exposure=1 if
   emitting else 0, amount = -2*lifetime (emitting) or -1e9, reach=-1e9, cone=f32(key). Carry (key, rec) in ImageWorld; loaderactor
   ~l.1387 (after looks) `if !simOnly render.material(MaterialContent(key, ..., SHADER_PARTICLES, Some(rec)))`. Look parts keep
   material NO_CONTENT (a non-zero one would make Sim ask the Loader to build it).
6. Sim: simrules.cone derivePass (~l.2327) accept P_EMITTING: emitNow(slot, v>0.5), pushing to a new emitChanged list; first
   evaluation false pushes -1 (never emitted). First derive runs in workOut() BEFORE declareParts (simactor.cone ~l.771): keep the
   changes until parts exist. simactor applyTints (~l.3144): for LOOK_PARTICLES parts of that slot: on: exposure=1, amount=now;
   off: exposure=0, reach=now; -1: exposure 0, amount=reach=-1e9. now = (step + worldOffset)*STEP_NS*1e-9. Client: worldOffset =
   server step - own step, set where stream data with `s` is applied (~l.2688, 2711); publish snapshot clockStep = step+offset.
   takeLooksFromView (~l.3172): keep own look for a part whose emitting derive is client's (reads me).
7. Render: new pegasus/src/particlefx.cone (vfx dependency in pegasus/congo.toml as browser/congo.toml has it): table of records by
   key (from takeMaterial when c.particles is Some, do not upload); ONE function makes vfx Emitter from the record (glowing numbers
   from browser/src/bakedworld/flame.cone tongue + FLAME_DIMMED; smoky from smoke.cone: drag, buoyancy, wind (0.9,0.44) WIND_PUSH,
   jitters 0.2, fades; smoke color scaled each frame like smokeLight in browser/src). Per part: events (a new start while the old
   finishes = second Event); seed = hash of path (put in record or derive from key); placement = part placement * rotation +y ->
   facing; clock = blended clockStep*STEP_NS; 20,000 cap, farthest left out, log once per change; smoke farthest first by pouring
   sorted emitters into a pool of smoke handles (vfx draws in handle order; each eye has its own submit). Log count drawn.
   renderactor.cone drawFx (~l.1725): take renderScene/renderFinish route when there are particles, draw after renderScene and grass
   into g.post.hdr/g.fx.depth with g.fx.sceneCamera; eyesmooth.cone drawEyePicture: after g.renderer.render into
   g.post.hdr/g.target.depth; renderer.keepDepth = true whenever particles. vfx discards depth at end: check a fog picture.
8. Tests: conescript (/s, `30 deg / s`, `1/2 m`, inline and let color curve, too many points, `var`/`let` colors in an inline curve);
   pegasus world under pegasus/tools (burner per brief with `var burning`, smoky chimney) + script: parts not left out, burning
   false -> count 0, false->true gives two events (log), mutant (PEGASUS_MUTANT, emitting ignored) it catches. Pictures: day, night,
   late steps, eye bench (PEGASUS_EYE_BENCH + PEGASUS_EYE_SHOT), fog. pegasus.exe --checks, partbuild/conescript test.ps1,
   gen_vocab.py --check, names-check.ps1, merge-checks.ps1. Docs: content-language.md, pegasus/doc/actors/render.md, sim.md or
   messages.md.

## To say in the report
Choices: speed/spread default 0; rate, lasts, size, color required; color values are color()/srgb() with written numbers or let
names; `name(t)` of a color curve refused; size curve times are not used (vfx start/end over life); other changing settings follow
the W250 rule (part left out; calc keeps first value); no world wind; old emitters' f32 time not mended. New public names:
ParticlesRec, ParticlesMade, noParticles, PARTICLES_GLOWING/SMOKY, ATMOS_PARTICLES, ToolValue.Particles, Ty.Rate, N_PER_S.
