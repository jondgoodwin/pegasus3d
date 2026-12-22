# Builds the vendored SQLite amalgamation (c\sqlite3.c, version 3.54.1, public domain) into c\out\sqlite3.lib, a static library, with MSVC.
# Run it once before building anything that imports the sqlitesync package (out\ is not committed).
param([string]$Out = "$PSScriptRoot\c\out")
New-Item -ItemType Directory -Force $Out | Out-Null
$vc = "C:\Program Files\Microsoft Visual Studio\2022\Community\VC\Auxiliary\Build\vcvars64.bat"
cmd /c "`"$vc`" >nul && cl /nologo /O2 /c /MD /DSQLITE_THREADSAFE=1 /DSQLITE_OMIT_LOAD_EXTENSION /DSQLITE_DQS=0 `"$PSScriptRoot\c\sqlite3.c`" /Fo`"$Out\sqlite3.obj`" && lib /nologo /OUT:`"$Out\sqlite3.lib`" `"$Out\sqlite3.obj`""
