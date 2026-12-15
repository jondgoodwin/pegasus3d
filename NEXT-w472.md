# NEXT-w472 (helper state, 15 Dec; delete with HANDOVER-w472.md at the end of step A's cleanup)
Worktree C:\src\pegasus3d-wt-4557, branch w472-garden-night. Brief: Incubator\3D Web\Sessions\brief-w472-pamela-garden-night-2026-12-14.md ("Review 1").
Steps: A merge origin/master DONE (commit 317d504; CACHE_FORMAT 4, 19 floats: glow at f[10..12], water f[13..18]; vocabgen regenerated; duplicate
  pamela line removed from directory.txt). HANDOVER-w472.md and tools\__pycache__ NOT yet removed (do at the end).
B W469 worldeditcheck gate removed DONE (commit e00c9e8).
C tuning: NOT started. Build of the merged tree running/finished: log C:\src\zz-lane4560\build1.log (ends "exit=0" when done); started by
  `pwsh -NoProfile -File C:\src\zz-lane4560\build.ps1` (wrapper with loaded-run, lane 4560; never put the loaded-run script name on a bash command line).
  Item 4 (round orbs) edited in make-pamela-night.py (ORB_LAT 12, ORB_LON 20): script NOT yet run, pamela-night.ddd NOT regenerated.
D, E, F: not started. Shot helper: pwsh -NoProfile -File C:\src\zz-lane4560\shot.ps1 <exe> <world> <outbase> "<view cm>" [after=60] [runs=2] (untested).
Views (cm): over/start (-800,160,330)->facing -z; maze "2600,160,-600,2600,100,-1500,70"; rose room "2600,160,-1250,2600,100,-1700,70";
  cottage A (-1600,0,0); pond "-1800,160,1800,-2200,120,1300,65"; night picture views in round4 were n-over, n-maze, n-r2, n-cott, n-pond.
Current settings (unchanged from branch): dayness 100..10000 lux; night ambient (k=0) = (1.1,1.4,2.0) nits; night sky zenith (0.2,0.4,1.0), haze (0.45,0.65,1.2);
  nightStops 0.7 x log2(40000/lux); GLOWS windows 120, orbs 300, fairy 150 nits; ORB_DIVISOR 1.5, LAMP_DIVISOR 8.
Last pictures (round4, before this session): maze entrance lower 40% median (0,2,1): black; orbs white (lilac 248,240,255). Plan: raise night ambient
  (applyLights `night` multiplier, ~8x) and moon, orb glow lower (~60-100 nits), then shoot, measure, repeat.
Next command: wait for build1.log "exit=0", then python pegasus\tools\make-pamela-night.py, then shoot with shot.ps1.
