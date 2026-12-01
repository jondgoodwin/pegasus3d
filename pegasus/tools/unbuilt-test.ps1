# W240, driven: a part with a material field of no value is left out on its own, its copies are built, the count is 1 and the
# run ends FAILED. Headless: no window.   pwsh tools\unbuilt-test.ps1
$here = Split-Path -Parent $PSCommandPath
$exe = (Resolve-Path (Join-Path $here '..\build\release\pegasus.exe')).Path
$env:PATH += ';C:\libs\SDL3-3.4.16\lib\x64'
$env:PEGASUS_MESH_HASHES = '1'
$env:PEGASUS_MESH_CACHE = 'off'
$dir = Join-Path $env:TEMP "unbuilt-test-$PID"
$null = New-Item -ItemType Directory -Force $dir
$world = Join-Path $dir 'unbuilt.ddd'
Set-Content -Path $world -Value @'
part w
  part materials
    part oak: plain(color(0.5, 0.3, 0.1))
  part bench
    field mat: material
    part seat: box(x: -1 ..= 1, y: 0 ..= 1, z: -1 ..= 1), material: mat
  part a: bench(mat: materials.oak), at: (3, 0, 0)
  part b: bench(mat: materials.oak), at: (6, 0, 0)
'@
$out = (& $exe --world $world --steps 900 --no-audio 2>&1 | Out-String)
$code = $LASTEXITCODE
Remove-Item -Recurse -Force $dir
$told = $out -match "'bench' has no value for 'mat'; write 'inWorld: false' if it is only copied"
$built = $out -match '(?m)^meshhash seat ' -and $out -match '2 parts, 1 distinct mesh keys'
$counted = $out -match 'after the builds: 1 parts left out, 0 refusals'
$failed = $code -ne 0 -and $out -match 'pegasus: FAILED' -and -not ($out -match 'pegasus: ok')
Write-Output "told: $told; copies built: $built; counted 1: $counted; run FAILED (exit $code): $failed"
if ($told -and $built -and $counted -and $failed) { Write-Output 'unbuilt-test: ok'; exit 0 }
Write-Output $out
Write-Output 'unbuilt-test: FAILED'
exit 1
