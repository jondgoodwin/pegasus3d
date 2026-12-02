# The kill test: journalkill appends steps in a loop; this script kills it at random moments, 20 times, and after each
# kill runs 'journalkill verify', which recovers and checks that every acknowledged step is present and every record
# is as written. Below-normal priority throughout. usage: killtest.ps1 [-Rounds 20] [-Seed 1]
param([int]$Rounds = 20, [int]$Seed = 1, [string]$Exe = "$PSScriptRoot\build\release\examples\journalkill\journalkill.exe")
$ErrorActionPreference = 'Stop'
$folder = Join-Path $env:TEMP "w268-kill"
if (Test-Path $folder) { Remove-Item -Recurse -Force $folder }
New-Item -ItemType Directory $folder | Out-Null
$rng = [System.Random]::new($Seed)
$bad = 0
for ($i = 1; $i -le $Rounds; $i++) {
  $p = Start-Process -FilePath $Exe -ArgumentList @('append', $folder) -PassThru -WindowStyle Hidden
  try { $p.PriorityClass = 'BelowNormal' } catch {}
  $ms = $rng.Next(30, 600)
  Start-Sleep -Milliseconds $ms
  $died = $p.HasExited
  if (-not $died) { Stop-Process -Id $p.Id -Force; $p.WaitForExit() }
  $out = & $Exe verify $folder
  $code = $LASTEXITCODE
  "round $i killed after $ms ms (already exited: $died): $out"
  if ($code -ne 0) { $bad++ }
}
"rounds=$Rounds failures=$bad"
if ($bad -ne 0) { exit 1 }
