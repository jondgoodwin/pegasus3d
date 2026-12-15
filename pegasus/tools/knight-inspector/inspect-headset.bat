@echo off
rem W299: the gallery in the headset over Link, this worktree build: knight, horse, man, woman, each beside its original. Point the right ray at the SUBJECT row of the control panel and pull the trigger to change subject (laptop key G). Panels and buttons as W296.
cd /d %~dp0..\..
build\release\pegasus.exe --inspect C:\src\knight-inspector\bundle --inspect-gallery C:\src\zz-gallery\gallery.txt --inspect-marks C:\src\zz-gallery\marks --world tools\knight-inspector\inspect-room.ddd --no-audio --xr %*
