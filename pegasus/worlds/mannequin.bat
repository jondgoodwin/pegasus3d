@echo off
rem W703: Pegasus with the walking mannequin (a test). The installed Pegasus is beside this worlds folder; in a work tree
rem it is the release build's. Add --xr for the headset. Esc closes.
if exist "%~dp0..\pegasus.exe" (
  "%~dp0..\pegasus.exe" --mannequin %*
) else (
  set "PATH=%PATH%;C:\libs\SDL3-3.4.16\lib\x64"
  "%~dp0..\build\release\pegasus.exe" --mannequin %*
)
