@echo off
rem W261d: re-dump the knight's stages (and stages.txt, origins.txt are made by the same run) into the inspector's bundle.
cd /d %~dp0..\..
set PEGASUS_DUMP_POLY=C:\src\knight-inspector\bundle
build\release\pegasus.exe --steps 300 --world tools\knight-inspector\stages.ddd
