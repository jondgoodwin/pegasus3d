# Lane 6689, row W698 (particles: smoke that stays behind, burst, swirl, picture, whole curves). HANDED OVER
Brief: C:\Users\jondg\MyDrive\Incubator\3D Web\Sessions\brief-particles-3-pegasus-2026-12-29.md
Worktree C:\src\pegasus3d-wt-6689, branch lane-6689-particles-smoke-that-stays-beh. Scratch C:\src\zz-lanes\6689.
Design (with the design check's corrections at its end; step 5 is done): C:\src\zz-lane-checkpoints\row-W698-design.md

## Done (committed, NOTHING BUILT OR RUN YET: expect compile errors)
- Cone pin a0dce248 (installed at C:\src\cone-official\a0dce2480).
- All code of design items 1-6: conescript particleargs (8 points), vocab.list + regenerated vocabgen.cone (burst, swirl,
  picture appended after look), partbuild record/tool/builder (resolveParticlePicture), pegasuscore worldimage (limits,
  key, LookPart.picture) + loaderactor (sendParticles), pegasus particlefx.cone rewritten, renderactor (picture sets,
  zoneGone, standInTarget depth usage, headset eye-depth swap). Mutants: short-trail, hard-smoke.
- partbuild/tests/particles.cone updated (test written before the code; not yet run on either side).

## Next, in order
1. Test: pwsh -NoProfile -File C:\src\factory\tools\loaded-run.ps1 -LrBuild -LrLane <N> -LrCores 2 pwsh -NoProfile -File partbuild\test.ps1 particles
   (then partbuild/tests/particles.out: new check count). Then build pegasus\build.ps1 and pegasusserver\build.ps1 the same way.
2. Set PEGASUS_BROWSER_FILE to a file in your lane folder; dot-source pegasus\tools\testenv.ps1.
3. New fixture under pegasus/tools/fixtures (NOT particles.ddd): burner + chimney on something that moves
   (`at:` with now(world)), a burst, a swirl, a picture (small PNG beside it, copy into OutDir), smoke against a wall.
   Add to pegasus/tools/particles-test.ps1 (its "# Covers:" line lists the fixture): no part left out, pictures (day,
   night, trail along path vs mutant short-trail, swirl, picture, wall; log says "moving: N places kept"), eye bench
   (PEGASUS_EYE_BENCH + PEGASUS_EYE_SHOT) wall vs mutant hard-smoke. LOOK at the pictures; report their paths.
4. pwsh tools\merge-checks.ps1 -Since master -List and run what it picks; C:\src\factory\tools\names-check.ps1 <worktree>.
5. Docs: pegasus\doc\design\content-language.md `particles` entry (burst, swirl, picture, 8 points, limits);
   pegasus\doc\actors\render.md (recent places kept, soft edge, depth, pictures).
6. Cost (brief step 8): eye bench gpu_us median, 20 still emitters mixed glow and smoke, head vs a build of origin/master
   f27bbae3 (build it in a second worktree). Timed: timed-request.json (quiet, measures, whyQuiet) or loaded-run -LrTimed.
7. Quality pass, report (C:\src\zz-lanes\<N>\report.md), result.json, land.

## For the report
- Judgement calls: picture particles don't stretch; a picture shared with a material loads twice (salted key); disc
  stand-in (vfx.setPicture can't be unset); from-start burst as its own draw (seed+1); 5,000 per part counts spells'
  bursts, oldest events left out; new vocab params appended so positional order is unchanged.
- Waiting for World designer: the spelling of a sheet's columns and rows (only the single picture ships).
- renderxr's eye depth lacks TEXTURE_BINDING (Cone); Pegasus lends its own; unverified on a real headset.
- New public names: LookPart.picture; ParticlesRec sizes/sizeAt/sizeKeys/colorKeys/burst/swirl/picture,
  ParticlesMade.pictureFile; ConeScript burst:, swirl:, picture: (the brief's); mutants short-trail, hard-smoke.
