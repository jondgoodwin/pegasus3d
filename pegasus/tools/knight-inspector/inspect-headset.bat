@echo off
rem W261d: the knight inspector in the headset over Link (right A/B stages, left Y toggles the layer at the cursor, left menu moves it, right trigger draws, grip label, stick click undo).
cd /d %~dp0..\..
build\release\pegasus.exe --inspect C:\src\knight-inspector\bundle --inspect-marks C:\src\knight-inspector\marks --world tools\knight-inspector\inspect-room.ddd --no-audio --xr %*
