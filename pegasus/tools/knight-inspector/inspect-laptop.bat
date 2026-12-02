@echo off
rem W261d: the knight inspector on the laptop. Keys: 1-5 layers, 6 label, ] / Right / N next stage, [ / Left / B previous, Z undo, P report, mouse button held draws.
cd /d %~dp0..\..
build\release\pegasus.exe --inspect C:\src\knight-inspector\bundle --inspect-marks C:\src\knight-inspector\marks --world tools\knight-inspector\inspect-room.ddd --no-audio %*
