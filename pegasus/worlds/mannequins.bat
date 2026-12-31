@echo off
rem W709: Pegasus with the mannequins of mannequins.ddd, walking and standing. The installed Pegasus is beside this worlds
rem folder; in a work tree it is the release build's. Add --xr for the headset. Esc closes.
if exist "%~dp0..\pegasus.exe" (
  "%~dp0..\pegasus.exe" "%~dp0mannequins.ddd" %*
) else (
  set "PATH=%PATH%;C:\libs\SDL3-3.4.16\lib\x64"
  "%~dp0..\build\release\pegasus.exe" "%~dp0mannequins.ddd" %*
)
