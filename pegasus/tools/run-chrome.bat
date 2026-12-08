@echo off
rem W262: Pegasus with the browser's panel. Tab opens it (mouse moves the pointer, click, type an address, Enter goes), Esc closes it.
rem Bookmarks and history are kept in %USERPROFILE%\.pegasus\person-default.txt. Esc with the panel closed quits.
cd /d "%~dp0.."
set PATH=%PATH%;C:\libs\SDL3-3.4.16\lib\x64
build\release\pegasus.exe --world worlds\tree.ddd %*
