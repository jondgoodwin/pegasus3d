param([string]$Subject, [string]$Fn, [string]$Source, [string]$Gallery = "C:\src\zz-gallery")
# W299: build one gallery subject's stage bundle: stages.ddd from the subject's world file, the stage dumps, stages.txt, script.txt.
# usage: make-subject.ps1 horse horseMesh C:\src\zz-subjects\horse.ddd
$here = $PSScriptRoot
$dir = Join-Path $Gallery $Subject
$bundle = Join-Path $dir "bundle"
New-Item -ItemType Directory -Force $bundle | Out-Null
python -I "$here\make-stages.py" $Source "$dir\stages.ddd" "$bundle\stages.txt" $Fn
$exe = Join-Path $here "..\..\build\release\pegasus.exe"
$env:PEGASUS_NATIVE = '0'
$env:PEGASUS_MESH_CACHE = Join-Path $dir "cache"
New-Item -ItemType Directory -Force $env:PEGASUS_MESH_CACHE | Out-Null
$env:PEGASUS_DUMP_POLY = $bundle
& $exe --steps 300 --world "$dir\stages.ddd" --no-audio 2>&1 | Select-String "problems|could not|^build:" | Select-Object -First 8
python -I "$here\mkscript.py" "$dir\stages.ddd" "$bundle\stages.txt" "$bundle\script.txt"
# a final that equals the stage before dumps under the earlier name only: copy the figure when s_final is missing
if (-not (Test-Path "$bundle\s_final.poly") -and (Test-Path "$bundle\s_figure.poly")) { Copy-Item "$bundle\s_figure.poly" "$bundle\s_final.poly" }
"$((Get-ChildItem $bundle -Filter *.poly).Count) stage dumps in $bundle"
