# W696 particles(...): handover from lane 6570 (context limit)

Read: the brief; C:\src\zz-lane-checkpoints\row-W696-design.md; C:\src\zz-lane-checkpoints\lane-6570.md; this note. Lane 6566's
and 6560's notes are in git history of build/HANDOVER.md (6560's judgement calls are copied below).

## State
- Everything compiles: pegasus builds (C:\src\zz-lanes\6570\build4.log), `pegasus.exe --checks` exit 0 (checks.log),
  conescript/test.ps1 35/35 (cs-test.log), partbuild/test.ps1 green except particles (now blessed, 21/21, particles.out
  committed; the rest of partbuild/test.ps1 ran green in pb-test.log), gen_vocab.py --check and names-check exit 0.
- pegasus/tools/particles-test.ps1 has NOT passed yet: its only failure so far was the fixture's colour `let`s without
  `: color` (fixed in the last commit, not rerun). The language needs a type on a `let` colour.

## Left
1. Run particles-test (one command; the exe is built):
   pwsh -NoProfile -File C:\src\zz-tmp\browser-turn.ps1 pwsh -NoProfile -File C:\src\factory\tools\loaded-run.ps1 -LrBuild -LrLane <N>
   -LrCores 2 pwsh -NoProfile -File <script running particles-test.ps1 -OutDir ...> (browser-turn until 11:00 30 Dec; after that
   without it). Model: C:\src\zz-lanes\6570\all3.ps1 and all3.cmd.sh. Waits of hours happen.
2. Look at pictures (day, night, early, eye-0.bmp) in -OutDir; tune PARTICLES_GLOW_STRENGTH / SMOKE_OPACITY / motion in
   pegasus/src/particlefx.cone; add one picture with heightFog (vfx discards depth at the end of its pass).
3. tools\merge-checks.ps1 -Since master (large: conescript+partbuild tests, builds of accountservice, guide, pegasus, server,
   --checks, ~30 scripts incl. worldlint). Its -List output is picked; run it on the final commit (in the background, through the
   browser turn).
4. Quality pass (C:\Users\jondg\.claude\scripts\quality-pass.md), report, result.json, land.

## To say in the report (judgement calls)
- speed/spread default 0; rate, lasts, size, color required; colour values are color()/srgb() with written numbers or `let` names
  (a `let` colour states its type, `: color`); `name(t)` of a colour curve refused; size curve times not used; other changing
  settings follow W250; no world wind; old emitters' f32 time not mended; client clock ahead-offset moves only past 30 steps.
- A renderer that first hears a part after it began again reconstructs the stopped spell from the look's last stop.
- Each place in vfx's draw order has one glow and one smoke emitter, so both looks are drawn farthest first; over 20,000 the
  farthest are left out. Glow 0.3 x opacity, smoke 0.5 x opacity; glow drag 2, buoyancy 3, cooling 3, wobble 0.1/9, stretch
  0.02, fade 0.06/0.45; smoke: smoke.cone's numbers; jitters 0.2. Not yet judged from a picture.
- Render keeps a part's record by its look's key and never drops it.
- PEGASUS_MUTANT=emitting-ignored is in simactor applyEmits (the driven test's mutant).
- New public names: ParticlesRec (+seed), ParticlesMade, noParticles, PARTICLES_GLOWING/SMOKY, ATMOS_PARTICLES,
  ToolValue.Particles, Ty.Rate, N_PER_S, N_PARTICLES, N_EMITTING, P_EMITTING, followingArg, LOOK_PARTICLES, PARTICLES_NEVER,
  PARTICLES_ALIVE_MAX, PARTICLES_DRAWN_MAX, SHADER_PARTICLES, MaterialContent.particles, Snapshot.clockStep,
  LookPart.particles, SimRules.takeEmits/clientEmits; Render: ParticleFx, EmitterPart(s), Spell(s), EmitterSpells, KeptRec,
  EmitterDraw, DrawPlace, particlesEmitter, particlesPlacement, drawNothing, drawGrass, smokeLight, luminance, worldSeconds,
  shotSeconds, RenderCore.emitters, Gfx.particles, PARTICLES_GLOW_STRENGTH, PARTICLES_SMOKE_OPACITY, PARTICLES_WIND_PUSH/X/Z.
