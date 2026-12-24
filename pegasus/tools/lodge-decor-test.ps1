# Covers: pegasus/worlds/lodge-decor.ddd
# W582: worlds\lodge-decor.ddd opens with 0 problems, 0 parts dropped and 0 parts left out by the builds, and its parts are
# drawn. Usage: pwsh -NoProfile -File pegasus\tools\lodge-decor-test.ps1 [-Exe <pegasus.exe>]   (exit 0 = pass)
param([string]$Exe = '')
. (Join-Path $PSScriptRoot 'testenv.ps1')      # (first: the window stays away, and the test's own person file)
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
if (-not $Exe) { $Exe = Join-Path $root 'build\release\pegasus.exe' }
$out = Join-Path $root 'build\lodge-decor'
New-Item -ItemType Directory -Force $out | Out-Null
Set-Location $root
$p = Start-Process -FilePath $Exe -ArgumentList @('--world', 'worlds/lodge-decor.ddd', '--shot', "`"$out\showroom.bmp`"", '--shot-view', '0,560,720,0,0,-260,60', '--no-audio') -NoNewWindow -PassThru -RedirectStandardOutput "$out\showroom.log"
if (-not $p.WaitForExit(300000)) { Stop-Process -Id $p.Id; Write-Output 'FAIL: pegasus timed out'; exit 1 }
if ($p.ExitCode -ne 0) { Write-Output "FAIL: pegasus exited $($p.ExitCode)"; exit 1 }
$log = Get-Content "$out\showroom.log" -Raw
$fail = 0
foreach ($want in '0 problems, 0 parts dropped', 'after the builds: 0 parts left out, 0 refusals', 'render: \d+ parts drawn') {
  if ($log -notmatch $want) { Write-Output "FAIL: log lacks '$want'"; $fail = 1 }
}
if ($fail) { exit 1 }
Write-Output 'lodge-decor-test: ok'
