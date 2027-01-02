# Covers: pegasuscore/src/opentimes.cone, conescript/src/times.cone, pegasuscore/src/loaderactor.cone, pegasus/src/renderactor.cone, pegasus/tools/fixtures/first.ddd
# W786: an opening's stage lines are printed, and the stages with what is in none of them add up to the whole.
# Run from the pegasus folder:  pwsh -NoProfile -File tools\open-times-test.ps1 [-Exe <pegasus.exe>]   (exit 0 = all pass)
param([string]$Exe)
$here = Split-Path -Parent $PSCommandPath
$pg = Split-Path -Parent $here
. (Join-Path $here 'testenv.ps1')
if (-not $Exe) { $Exe = Join-Path $pg 'build\release\pegasus.exe' }
$out = Join-Path $pg 'build\open-times-test'
New-Item -ItemType Directory -Force $out | Out-Null
Remove-Item (Join-Path $out '*') -Force -ErrorAction SilentlyContinue
$fail = 0
function Check($what, $ok) { if ($ok) { Write-Host "ok   $what" } else { Write-Host "FAIL $what"; $script:fail++ } }
$a = @('--world', 'tools/fixtures/first.ddd', '--shot', "`"$out\first.bmp`"", '--no-audio')
$p = Start-Process -FilePath $Exe -WorkingDirectory $pg -ArgumentList $a -NoNewWindow -PassThru -RedirectStandardOutput "$out\run.log" -RedirectStandardError "$out\run.err"
$null = $p.Handle
if (-not $p.WaitForExit(300000)) { Stop-Process -Id $p.Id -Confirm:$false }
$log = @(Get-Content "$out\run.log")

$head = @($log | Where-Object { $_ -match '^open-time: .*first\.ddd: parts known (\d+) ms after the open' })
Check "the heading is printed once, with the time the parts were known" ($head.Count -eq 1)
# the lines between the heading and "all of the above" are the stages
$stages = @(); $whole = -1
$in = $false
foreach ($line in $log) {
  if ($line -match '^open-time: .*parts known') { $in = $true; continue }
  if (-not $in) { continue }
  if ($line -match '^open-time:   all of the above: (\d+) ms') { $whole = [int]$Matches[1]; break }
  if ($line -match '^open-time:   (.+): (\d+) ms, (\d+) ms busy, (\d+) run$') { $stages += [pscustomobject]@{ name = $Matches[1]; ms = [int]$Matches[2] } }
}
$names = $stages.name
foreach ($want in 'parsing', 'expanding: copies made', 'checking', 'formulas folded into places', 'parts and their content keys', 'in no stage above') {
  Check "a line for '$want'" ($names -contains $want)
}
$sum = ($stages | Measure-Object ms -Sum).Sum
# each line drops its part of a millisecond, so the sum may fall short of the whole by less than a millisecond a line
Check "the stages add up to the whole ($sum ms of $whole ms, $($stages.Count) lines)" ($whole -ge 0 -and $sum -le $whole -and ($whole - $sum) -le $stages.Count)
Check "what is in no stage is small beside the whole" (@($stages | Where-Object name -eq 'in no stage above' | Where-Object { $_.ms -le [Math]::Max(100, $whole / 4) }).Count -eq 1)
Check "the first mesh's line follows" (@($log | Where-Object { $_ -match '^open-time:   first mesh asked for, read and sent: \d+ ms' }).Count -eq 1)
Check "the first picture's line follows" (@($log | Where-Object { $_ -match '^open-time:   sent to the card and first picture: \d+ ms .* first part drawn \d+ ms after the open' }).Count -eq 1)
Check "each worker says when it was ready" (@($log | Where-Object { $_ -match '^open-time:   beside: worker \d: read .* ready \d+ ms after the open' }).Count -eq 3)

if ($fail) { Write-Host "open-times-test: $fail FAILED (log $out\run.log)"; exit 1 }
Write-Host 'open-times-test: all pass'
