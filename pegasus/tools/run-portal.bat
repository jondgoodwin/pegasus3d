@echo off
rem W271: Pegasus in the hub world with the universal portal. Walk onto the glowing pad (ahead and to the right of where you arrive) and the portal opens;
rem step off and it closes. Tab opens the browser's panel anywhere; its PORTAL button opens the same portal. Esc closes (Esc with it closed quits).
rem The worlds the portal can find are listed in worlds\directory.txt (or %USERPROFILE%\.pegasus\directory.txt, or PEGASUS_DIRECTORY).
cd /d "%~dp0.."
set PATH=%PATH%;C:\libs\SDL3-3.4.16\lib\x64
build\release\pegasus.exe --world tools\fixtures\cardshub.ddd %*
