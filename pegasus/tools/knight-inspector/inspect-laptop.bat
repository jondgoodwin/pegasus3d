@echo off
rem W299: the gallery on the laptop: knight, horse, man, woman, each beside its original. Key G (or the SUBJECT row, Enter on it) switches subject; the knight keeps its sets (8) and the other keys of W261d/W296. This worktree build.
cd /d %~dp0..\..
build\release\pegasus.exe --inspect C:\src\knight-inspector\bundle --inspect-gallery C:\src\zz-gallery\gallery.txt --inspect-marks C:\src\zz-gallery\marks --world tools\knight-inspector\inspect-room.ddd --no-audio %*
