@echo off
rem W294: the knight inspector in the headset over Link, this worktree's build (C:\src\pegasus3d-wt-w294). Right A next stage, right B previous, right trigger draws, right grip label, right stick click undo; left menu moves the layer cursor, left Y toggles the layer at the cursor, left stick click next sectioning set, left grip shows or hides the original knight. The panel in front shows cursor layer, stage and set.
cd /d %~dp0..\..
build\release\pegasus.exe --inspect C:\src\knight-inspector\bundle --inspect-marks C:\src\knight-inspector\marks --world tools\knight-inspector\inspect-room.ddd --no-audio --xr %*
