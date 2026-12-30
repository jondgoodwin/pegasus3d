# W696 particles(...): handover from lane 6560 (context limit)

Read: the brief; C:\src\zz-lane-checkpoints\row-W696-design.md (with "Corrections"); C:\src\zz-lane-checkpoints\lane-6560.md.
Continue on branch lane-6560-high-particles-in-conescript-a (branch from its head, not from master).

## Done
- (6556) partbuild record, vocab row, tool; `/s` unit; conescript/src/particleargs.cone.
- (6560, commit ac263b09) checker wired: from/size/color go to particleArg in call(); color curves (curve.cone), `name(t)` of one
  refused; `emitting:` as a formula (followingArg, renamed from lightStrengthArg; P_EMITTING=1031; N_PARTICLES, N_EMITTING).
  conescript/test.ps1 run on that commit: 35 passed, check_leaves ok (log C:\src\zz-lanes\6560\cs-test1.log).
- (6560, last commit, NOT COMPILED) pegasuscore: messages (LOOK_PARTICLES=9, PARTICLES_NEVER/ALIVE_MAX/DRAWN_MAX,
  SHADER_PARTICLES=3, MaterialContent.particles, Snapshot.clockStep); worldimage (particles look part: rate cap told, notes
  told, seed = hash of path in ParticlesRec.seed, key in look.cone, LookPart.particles); loaderactor sends the record by
  render.material; simrules (emitNow/takeEmits/clientEmits); simactor (applyEmits, worldAhead/learnClock, clockStep,
  takeLooksFromView keeps a client formula's look). PARTICLES_SMOKY etc. added to pegasuscore.cone's partbuild import.
  Things to watch when compiling: fnv64(path.view(), ..) takes &Array[u8] (may need another way from a &str); the
  `if let Some(x) = special { x }` expression in understand.cone call() compiled fine.

## Left
1. Render: new pegasus/src/particlefx.cone. vfx needs no congo.toml line that I could find (pegasus/congo.toml has no
   [dependencies]; browser just imports it): `import vfx use ...`, package C:\src\cone-official\<hash>\packages\vfx.
   - takeMaterial (renderactor.cone ~730): FIRST `match c.particles { case Some -> keep (key, rec) in a table; return }`:
     as it stands SHADER_PARTICLES != SHADER_PLAIN would wait for the land for ever.
   - Gather emitters where the looks are read (renderactor.cone ~540-590, `kind == LOOK_PARTICLES`: key = u64.from(u32.from(l.cone)),
     place = self.blendedPlace(k, p), exposure = emitting, amount = start s, reach = stop s).
   - ONE function makes the vfx Emitter from the record. vfx API: Emitter.make(), fields rate lifetime lifetimeJitter shape
     radius spread speed speedJitter drag gravity buoyancy cooling wobble wobbleRate sizeStart sizeEnd sizeJitter fadeIn
     fadeOut colors[4] colorAt[4] layer; Event(seed, start f64, stop f64 = NEVER, placement); ParticleRenderer.create(device,
     colorFormat, depthFormat), addEmitter(device, STYLE_SPRITES|STYLE_SMOKE), update(device,h,&e,&ev,now) count,
     render(device,encoder,target,depth,camera). Launch is about local +y: placement = part placement * (rotate +y to facing).
     Glowing: from browser/src/bakedworld/flame.cone flameTongue (buoyancy, cooling, jitters 0.2, fades) scaled by a dim like
     FLAME_DIMMED (0.3); world color opacity = strength. Smoky: smoke.cone (drag 0.1, buoyancy 0.12, cooling 0.3, wobble
     0.05/0.7, fadeIn 0.08, fadeOut 0.65, wind gravity 0.05*(0.9,0,0.44)). The HDR frame holds exposed values (grass gets
     env.exposure), so smoke colour = albedo * g.renderer.exposure * (luma(g.light.ambient) + luma(g.light.color)*sunShare*0.3183)
     (see browser renderactor.cone:822 smokeLight); glowing is fixed values, judge from a picture.
   - Events per part: new start while the old finishes = second Event (own handle, reused after stop+longestLife). Clock =
     blended newest snapshot clockStep*STEP_NS*1e-9 (clockStep 0 = use step; blendAlpha, renderactor ~1448), NOT renderer.time.
     Times negative before world start are fine. 20,000 cap, farthest left out, log once per change; smoke drawn farthest
     first (vfx draws in handle order: keep a pool of smoke handles). Log the count drawn. No renderer made with no particles.
   - Draw: renderactor.cone drawFx (~1725): take the renderScene/renderFinish route when there are particles, grass or not,
     draw after renderScene+grass into g.post.hdr / g.fx.depth with g.fx.sceneCamera; eyesmooth.cone drawEyePicture: after
     g.renderer.render into g.post.hdr / g.target.depth, before post.apply (each eye its own submit; the eye bench at
     renderactor ~2095 calls it too). g.renderer.keepDepth = true whenever particles. Gfx struct ~150, constructors 2731, 2791.
     vfx discards depth at end of its pass: check a fog picture.
2. Build pegasus (pegasus/build.ps1 via loaded-run), pegasuscore checks (pegasus.exe --checks), partbuild/test.ps1,
   conescript/test.ps1 again, partbuild/gen_vocab.py --check, C:\src\factory\tools\names-check.ps1, tools\merge-checks.ps1.
3. Tests: conescript (`400/s`, `30 deg / s`, `1/2 m`, inline and let color curve, too many points, `var` colors named in an
   inline curve: may need values put in by expand); a world under pegasus/tools (brief's burner with `var burning`, smoky
   chimney) + script: no part left out, burning false -> 0 drawn, false->true gives two events (log lines
   "sim: particles: ... started/stopped emitting"), a PEGASUS_MUTANT (emitting ignored) it catches. Set
   PEGASUS_BROWSER_FILE to a scratch file, dot-source pegasus\tools\testenv.ps1, Start-Process -NoNewWindow.
   Pictures: burner day, smoke day, night, later step (smoke already there), eye bench (PEGASUS_EYE_BENCH +
   PEGASUS_EYE_SHOT), fog.
4. Docs: pegasus/doc/design/content-language.md, pegasus/doc/actors/render.md, sim.md or messages.md.

## To say in the report
speed/spread default 0; rate, lasts, size, color required; color values are color()/srgb() with written numbers or let names;
`name(t)` of a color curve refused; size curve times not used; other changing settings follow W250 (part left out; calc keeps
first value); no world wind; old emitters' f32 time not mended; client clock ahead-offset moves only past 30 steps.
New public names: ParticlesRec (+seed), ParticlesMade, noParticles, PARTICLES_GLOWING/SMOKY, ATMOS_PARTICLES,
ToolValue.Particles, Ty.Rate, N_PER_S, N_PARTICLES, N_EMITTING, P_EMITTING, followingArg, LOOK_PARTICLES, PARTICLES_NEVER,
PARTICLES_ALIVE_MAX, PARTICLES_DRAWN_MAX, SHADER_PARTICLES, MaterialContent.particles, Snapshot.clockStep,
LookPart.particles, SimRules.takeEmits/clientEmits.
