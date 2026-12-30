# W696 particles(...): handover from lane 6566 (context limit)

Read: the brief; C:\src\zz-lane-checkpoints\row-W696-design.md (with "Corrections"); C:\src\zz-lane-checkpoints\lane-6566.md;
this note; C:\src\pegasus3d-wt-6560\build\HANDOVER.md (the earlier one: design facts, what to say in the report).
Continue on branch lane-6566-high-particles-in-conescript-a (it is lane 6560's three commits rebased onto origin/master
89e0a7c7, plus this lane's commit).

## Done here
- Rebased (vocabgen.cone regenerated with partbuild/gen_vocab.py).
- Render written, NOT COMPILED: pegasus/src/particlefx.cone (all of the drawing: one function makes the Emitter,
  `ParticleFx.draw` draws); hooked in renderactor.cone (takeMaterial, sceneLook, RenderCore.emitters / shotSeconds /
  worldSeconds, frame() in drawWith, drawFx two-part route, drawGrass and smokeLight made module fns at the top),
  eyesmooth.cone (drawEyePicture), pegasus.cone (import vfx use ...).
- partbuild/tests/particles.cone written (not run), added to partbuild/test.ps1; no .out file yet (make it from the first
  passing run, as the other tests' .out).
- worldimage.cone: `p.atmosphere.particles` is ParticlesMade {rec, emitting}; fixed.

## First build (log C:\src\zz-lanes\6566\build1.log, 13 errors, all in pegasuscore; it waited ~30 min for cores)
- worldimage.cone:656-662: fixed (above).
- loaderactor.cone:1394: `plainProducts()` needs its arguments (plainProducts(Mesh(), Color, Vec3).material, or another
  default MaterialRec).
- simactor.cone:522 `Self(...)` in Sim's init: does not take the new field `worldAhead` (default `0i64`): move the field or
  pass it.
Render has not been reached by any compile.

Build command (run in the background, wait with the loop of the protocol):
`pwsh -NoProfile -File C:\src\factory\tools\loaded-run.ps1 -LrBuild -LrLane <N> -LrCores 2 pwsh -NoProfile -File <wt>\pegasus\build.ps1`

## Left
1. Compile to clean; conescript/test.ps1 (35/35 before this lane), partbuild/test.ps1, `pegasus.exe --checks`,
   partbuild/gen_vocab.py --check, C:\src\factory\tools\names-check.ps1, tools\merge-checks.ps1 -Since master -List.
   (Checks that build RenderCore/Gfx or WorldLook by position may need the new field: the compiler will say.)
2. Test world + script under pegasus/tools (brief's burner with `var burning` and named colors, smoky chimney): no part
   left out; burning false -> render log "0 particles drawn" for the flame; false->true gives "2 events" (Render's line
   "render: particles: part N at T s: E events, D particles drawn", Sim's "sim: particles: step S, NAME started/stopped
   emitting"); a PEGASUS_MUTANT (emitting ignored) it catches. Model: pegasus/tools/light-formula-test.ps1 (set
   PEGASUS_BROWSER_FILE, testenv.ps1, `--steps`, `--no-audio`). Note: a part whose formula is false at load: the Sim's
   first word is applied only if the part is already in `Sim.parts` (simactor applyEmits); the test will show it.
3. Pictures (off screen, silent): burner day, smoke day, night, a later step (smoke already there at first frames), eye
   bench (PEGASUS_EYE_BENCH + PEGASUS_EYE_SHOT), one with heightFog (vfx discards depth at the end of its pass). Tune
   PARTICLES_GLOW_STRENGTH / SMOKE_OPACITY / motion numbers in particlefx.cone from the pictures.
4. Docs: pegasus/doc/design/content-language.md, pegasus/doc/actors/render.md, sim.md or messages.md.
5. Quality pass, report, result.json, land.

## Judgement calls so far (this lane; earlier ones in 6560's note)
- Particles: each place in vfx's draw order has one glow and one smoke emitter, so emitters of both looks are drawn
  farthest first together; the farthest are left out over 20,000.
- Glow strength 0.3 x opacity, smoke opacity 0.5 x opacity; glow: drag 2, buoyancy 3, cooling 3, wobble 0.1/9, stretch 0.02,
  fade 0.06/0.45; smoke: smoke.cone's numbers; jitters 0.2. Not yet judged from a picture.
- Render keeps a part's record by its look's key and never drops it (a few hundred bytes a key).
- A particle part's spells: a new start ends an older running one at the part's last stop.
- New names: ParticleFx, EmitterPart(s), Spell(s), EmitterSpells, KeptRec, EmitterDraw, DrawPlace, particlesEmitter,
  particlesPlacement, drawNothing, drawGrass, smokeLight, luminance, worldSeconds, shotSeconds, RenderCore.emitters,
  Gfx.particles, PARTICLES_GLOW_STRENGTH, PARTICLES_SMOKE_OPACITY, PARTICLES_WIND_PUSH/X/Z.
