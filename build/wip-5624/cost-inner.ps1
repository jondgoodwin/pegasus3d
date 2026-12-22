param([string]$Exe, [string]$Src, [string]$Dir)
. C:\src\pegasus3d-wt-5608\pegasus\tools\testenv.ps1
$env:PEGASUS_BROWSER_FILE = 'C:\src\zz-lanes\5624\browser.txt'
$lines = Get-Content $Src
$base = $lines | Where-Object { $_ -notmatch '^\s*part \w+One:' -and $_ -notmatch '^\s*part floor:' }
$pl = $lines | Where-Object { $_ -match '^\s*part \w+One:' }
$objs = @{}
foreach ($l in $pl) { $null = $l -match 'part (\w+):'; $objs[$Matches[1]] = $l }
$objs['none'] = ''
foreach ($k in $objs.Keys) {
  $text = @(); foreach ($l in $base) { $text += $l; if ($l -match '^\s*folder arrivals') { } }
  # put the placement just before the sun light line
  $out = @(); foreach ($l in $base) { if ($l -match '^\s*light sun:') { $out += $objs[$k] }; $out += $l }
  $w = "$Dir\$k.ddd"; Set-Content $w $out
  $cache = "$Dir\cache-$k"; Remove-Item -Recurse -Force $cache -ErrorAction SilentlyContinue
  $env:PEGASUS_MESH_CACHE = $cache
  $p = Start-Process -FilePath $Exe -ArgumentList @('--world', $w, '--shot', "$Dir\$k.bmp", '--shot-view', '0,200,1200,0,100,0,60') -WorkingDirectory (Split-Path $Exe) -NoNewWindow -PassThru -RedirectStandardOutput "$Dir\$k.log" -RedirectStandardError "$Dir\$k.err"
  $p.WaitForExit(240000) | Out-Null
  if (-not $p.HasExited) { $p.Kill(); "$k TIMEOUT" }
  "$k exit $($p.ExitCode)"
}
