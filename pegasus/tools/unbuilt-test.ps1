# W240, driven: a part with a material field of no value is left out on its own, its copies are built, the count is 1 and the
# run ends FAILED; so does a copy written above its design (W244). Headless: no window.   pwsh tools\unbuilt-test.ps1
$here = Split-Path -Parent $PSCommandPath
. (Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'testenv.ps1')   # W408: the test window stays off the screen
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
# a warning is a problem too, but no part left out: it is not counted and does not fail the run
$warned = Join-Path $dir 'warned.ddd'
Set-Content -Path $warned -Value @'
part w
  part d
    part body: box(x: -1 ..= 1, y: 0 ..= 1, z: -1 ..= 1), material: plain(color(0.5, 0.5, 0.5))
  part x: d, at: (3, 0, 0)
'@
$out2 = (& $exe --world $warned --steps 900 --no-audio 2>&1 | Out-String)
$code2 = $LASTEXITCODE
# W244: a copy written above its design is left out and counted too, so a driven run with one ends FAILED
$above = Join-Path $dir 'above.ddd'
Set-Content -Path $above -Value @'
part w
  part x: d, at: (3, 0, 0)
  part floor: box(x: -1 ..= 1, y: 0 ..= 1, z: -1 ..= 1), material: plain(color(0.5, 0.5, 0.5))
  part d, inWorld: false
    part body: box(x: -1 ..= 1, y: 0 ..= 1, z: -1 ..= 1), material: plain(color(0.5, 0.5, 0.5))
'@
$out3 = (& $exe --world $above --steps 900 --no-audio 2>&1 | Out-String)
$code3 = $LASTEXITCODE
# W248: a mistake found as the world is read counts the part it leaves out: a part with no material, one using a used file
# that is not there, and the part writing a function below a copy with the design's name. Each is counted, and the run FAILED
$edges = Join-Path $dir 'edges.ddd'
Set-Content -Path $edges -Value @'
part w
  worldUses(file: "gone.ddd")
  part bare: box(x: -1 ..= 1, y: 0 ..= 1, z: -1 ..= 1)
  part lost: box(x: -1 ..= 1, y: 0 ..= 1, z: -1 ..= 1), material: gone.mats.oak
  part d, inWorld: false
    part body: box(x: -1 ..= 1, y: 0 ..= 1, z: -1 ..= 1), material: plain(color(0.5, 0.5, 0.5))
  part room
    part one: d, at: (3, 0, 0)
    fn d() shape { box(x: -1 ..= 1, y: 0 ..= 1, z: -1 ..= 1) }
  part floor: box(x: -1 ..= 1, y: 0 ..= 1, z: -1 ..= 1), material: plain(color(0.5, 0.5, 0.5))
'@
$out4 = (& $exe --world $edges --steps 900 --no-audio 2>&1 | Out-String)
$code4 = $LASTEXITCODE
# W252: a world where nothing builds (its one part is left out) still says the count, and the run FAILED
$none = Join-Path $dir 'none.ddd'
Set-Content -Path $none -Value @'
part w
  part bare: box(x: -1 ..= 1, y: 0 ..= 1, z: -1 ..= 1)
'@
$out5 = (& $exe --world $none --steps 900 --no-audio 2>&1 | Out-String)
$code5 = $LASTEXITCODE
Remove-Item -Recurse -Force $dir
$noneCounted = $out5 -match 'after the builds: 1 parts left out, 0 refusals' -and $code5 -ne 0 -and $out5 -match 'pegasus: FAILED'
Write-Output "nothing builds: counted 1, run FAILED (exit $code5): $noneCounted"
$aboveFails = $out3 -match "'d' is written below this copy" -and $out3 -match 'after the builds: 1 parts left out, 0 refusals' -and $code3 -ne 0 -and $out3 -match 'pegasus: FAILED'
Write-Output "a copy above its design: counted, run FAILED (exit $code3): $aboveFails"
$uncounted = $out2 -match 'also stands at the origin' -and $out2 -notmatch 'after the builds: [1-9]\d* parts left out' -and $code2 -eq 0 -and $out2 -match 'pegasus: ok'
$told = $out -match "'bench' has no value for 'mat'; write 'inWorld: false' if it is only copied"
$built = $out -match '(?m)^meshhash seat ' -and $out -match '2 parts, 1 distinct mesh keys'
$counted = $out -match 'after the builds: 1 parts left out, 0 refusals'
$failed = $code -ne 0 -and $out -match 'pegasus: FAILED' -and -not ($out -match 'pegasus: ok')
Write-Output "told: $told; copies built: $built; counted 1: $counted; run FAILED (exit $code): $failed; a warning not counted (exit $code2): $uncounted"
$edgesFail = $out4 -match 'after the builds: 3 parts left out, 0 refusals' -and $out4 -match '1 parts, 1 distinct mesh keys' -and $out4 -match "'d' on line 9 gives a nearer meaning to a name line 8 reads as a design" -and $code4 -ne 0 -and $out4 -match 'pegasus: FAILED'
Write-Output "mistakes found as read: 3 counted, run FAILED (exit $code4): $edgesFail"
if ($told -and $built -and $counted -and $failed -and $uncounted -and $aboveFails -and $edgesFail -and $noneCounted) { Write-Output 'unbuilt-test: ok'; exit 0 }
Write-Output $out
Write-Output $out2
Write-Output $out3
Write-Output $out4
Write-Output $out5
Write-Output 'unbuilt-test: FAILED'
exit 1
