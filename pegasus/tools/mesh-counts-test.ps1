# Covers: pegasuscore/src/loaderactor.cone, pegasus/worlds/lamp.ddd
# W602: the Loader prints the world's triangle total as built at load, and with PEGASUS_MESH_COUNTS set a line for each built
# mesh, whose triangles add up to the totals. Usage: pwsh -NoProfile -File pegasus\tools\mesh-counts-test.ps1 [-Exe <pegasus.exe>] [-World <name>]   (exit 0 = pass)
param([string]$Exe = '', [string]$World = 'lamp')
. (Join-Path $PSScriptRoot 'testenv.ps1')      # (first: the window stays away, and the test's own person file)
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
if (-not $Exe) { $Exe = Join-Path $root 'build\release\pegasus.exe' }
$out = Join-Path $root 'build\mesh-counts'
New-Item -ItemType Directory -Force $out | Out-Null
Set-Location $root
function Open-World([string]$Name) {
  $p = Start-Process -FilePath $Exe -ArgumentList @('--world', "worlds/$World.ddd", '--shot', "`"$out\$Name.bmp`"", '--no-audio') -NoNewWindow -PassThru -RedirectStandardOutput "$out\$Name.log"
  if (-not $p.WaitForExit(300000)) { Stop-Process -Id $p.Id; Write-Host 'FAIL: pegasus timed out'; exit 1 }
  if ($p.ExitCode -ne 0) { Write-Host "FAIL: pegasus exited $($p.ExitCode)"; exit 1 }
  @(Get-Content "$out\$Name.log")
}
$total = 'triangles: (\d+) as placed, (\d+) in distinct meshes, as built at load'
$env:PEGASUS_MESH_COUNTS = $null
$plain = Open-World 'plain'
$env:PEGASUS_MESH_COUNTS = '1'
$log = Open-World 'counts'
$env:PEGASUS_MESH_COUNTS = $null
$fail = 0
if ($plain -match '^loader: built ') { Write-Output 'FAIL: a mesh line without PEGASUS_MESH_COUNTS'; $fail = 1 }
if (@($plain -match $total).Count -ne 1) { Write-Output 'FAIL: not one total line without PEGASUS_MESH_COUNTS'; $fail = 1 }
$line = @($log -match $total)
if ($line.Count -ne 1) { Write-Output 'FAIL: not one total line'; exit 1 }
$null = $line[0] -match $total
$placed = [long]$Matches[1]; $distinct = [long]$Matches[2]
$sumPlaced = 0L; $sumDistinct = 0L; $meshes = 0
foreach ($l in $log) {
  if ($l -match '^loader: built \S+: (\d+) triangles, \d+ vertices, (\d+) parts use it$') {
    $meshes++; $t = [long]$Matches[1]; $n = [long]$Matches[2]
    $sumPlaced += $t * $n
    if ($n -gt 0) { $sumDistinct += $t }
  }
}
if (-not $meshes) { Write-Output 'FAIL: no mesh lines'; $fail = 1 }
if ($sumDistinct -ne $distinct) { Write-Output "FAIL: the lines' distinct triangles are $sumDistinct, the total says $distinct"; $fail = 1 }
if ($sumPlaced -ne $placed) { Write-Output "FAIL: the lines' placed triangles are $sumPlaced, the total says $placed"; $fail = 1 }
if ($fail) { exit 1 }
Write-Output "mesh-counts-test: ok ($meshes meshes, $placed as placed, $distinct distinct)"
