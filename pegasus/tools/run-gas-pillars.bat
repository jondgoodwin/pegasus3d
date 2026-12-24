@echo off
rem A demo, not for merging: NASA's Pillars of Creation as gas to fly into (src\space.cone, spacegas.slang). PEGASUS_SPACE names the folder of its files
rem and switches it on; without it nothing of the demo is drawn. Drag to look, scroll or W A S D to fly where you look, H goes back to the start.
rem On a Mac, from the pegasus folder:  PEGASUS_SPACE=worlds/nasa-pillars build/release/pegasus --world worlds/nasa-pillars.ddd
cd /d "%~dp0.."
set PATH=%PATH%;C:\libs\SDL3-3.4.16\lib\x64
set PEGASUS_SPACE=worlds\nasa-pillars
build\release\pegasus.exe --world worlds\nasa-pillars.ddd %*
