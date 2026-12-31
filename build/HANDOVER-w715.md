# W715 handover (lane 6680), 30 Dec

Brief: MyDrive\Incubator\3D Web\Sessions\brief-water-looks-better-2026-12-30.md; spec WI\water-looks-better-2026-12-30.md.
Design: C:\src\zz-lane-checkpoints\row-W715-design.md (checked by a fresh agent; its section "After the design check").

## Done
- partbuild/src/flowpack.cone: the normal stream's length is now 1 + steepness (slope coming down to each ring, carried
  downstream, FOAM_CARRY 1.2 m). tests/flowing.cone has the step tests: failed before (C:/src/zz-lanes/6680/logs/flowing-before.log),
  pass after (logs/flowing-after.log).
- pegasus/src/waterfx.slang: flowing branch rewritten (`brook`, every look number at the top of its section); fall, pool, mist
  untouched. waterfx.cone: streams 3, environment: true. Compiled with
  `python C:\src\cone\tools\shaders\shaders.py C:\src\pegasus3d-wt-6680\pegasus\src` (add --check for the check).
- Pegasus built (logs/build.log), copy in C:\src\zz-lanes\6680\exe-new.

## Pictures (C:\src\zz-lanes\6680)
- scripts/makeprobe.py: Island copy in iw\ with flowing added (still 0.5 m/s, cascade 1.1). scripts/places.py the six cameras
  (calm, bend, step, down, cascade, far). scripts/shots.py <exe> <outdir> [names like calmA calmB]; A and B are 0.5 s apart.
  scripts/sheet.py out.png calm,bend pics/before pics/v1.
- pics/before (W714 exe in exe-before): all six, A and B. pics/old: the old island's brook (scripts/oldshots.py; calm and step
  were retaken with pos-agl, pics/old/shots2.txt, because those heights are under the old ground). Old brook exists at all six.
- pics/v1: first look of the new shader, A only. Sheets pics/cmp1.png (calm, bend, step), pics/cmp2.png (down, cascade, far).

## Seen in v1, to fix next (in waterfx.slang, rebuild with pegasus/build.ps1, look again)
1. Foam on the step works but is flat, large, hard-edged blotches: finer noise (about 9 and 23 cells), softer threshold,
   part see-through, and smear along the flow (average 2-3 samples at q + along*0.06) so it streaks downstream.
2. Sun glint is a big white blob in calm: exponent about 1400, strength about 2.
3. Ripples are subtle and sky hardly shows at walker height: raise BIG_HEIGHT/SMALL_HEIGHT (try 0.026 / 0.009) and the
   reflection (F a bit above Schlick).
4. Edge fade is too wide (starts at a = 0.65): the water reads narrower, darker and browner than before in cascade, far and
   down. Start about 0.8 and keep more cover near the edge; the middle looks near black from above, ease 0.55 / 1.4.

## Left
- The fixes above; B frames; a run of pictures moving along the brook (far water must not sparkle or crawl).
- Unchanged pool, fall and mist: same picture with exe-before and exe-new on pegasus/worlds/pamela-water.ddd.
- Frame times before (exe-before) and after, window 1280x720 and eye size 2064x2272 (how W714 did it:
  C:\src\zz-lanes\6671 measure scripts; PEGASUS_DRAW_TIMES). This is a timed run.
- Part 2 trial: custom pipelines get only groups 0-2 (render's custom.cone), so this shader cannot read the scene capture;
  a trial is a glass material (ior 1.33) on a probe brook, timed at eye size, engine code only if cheap.
- shaders.py --check, tools\merge-checks.ps1 -Since master -List and what it picks, quality-pass, report, land.
- Report for World designer: foam does not carry from one part (reach) into the next; with flowing the cascade's impact
  rings are gone (W714), the foam now comes from slope only, and the cascade's slopes are gentle (0.04-0.14).
