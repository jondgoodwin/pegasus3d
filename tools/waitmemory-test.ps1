# Wait-PegasusMemory and who calls it: a Pegasus compile waits while memory is low and says so; nothing else waits. About 30 seconds.
# Covers: tools/waitmemory.ps1
$ErrorActionPreference = 'Stop'
$bad = 0
function Check([string]$what, [bool]$ok) { if ($ok) { "ok    $what" } else { "WRONG $what"; $script:bad++ } }
# one call in a PowerShell of its own, stopped after $limit seconds: whether it came back, and what it printed
function Call([string]$need, [string]$turn, [int]$limit) {
  $i = [Diagnostics.ProcessStartInfo]::new((Get-Command pwsh).Source)
  '-NoProfile', '-Command', ". '$PSScriptRoot\waitmemory.ps1'; Wait-PegasusMemory; 'went on'" | ForEach-Object { $i.ArgumentList.Add($_) }
  $i.Environment['BROWSER_NEED_GB'] = $need; $i.Environment['BROWSER_TURN'] = $turn; $i.RedirectStandardOutput = $true; $i.UseShellExecute = $false
  $p = [Diagnostics.Process]::Start($i); $text = $p.StandardOutput.ReadToEndAsync()
  $ended = $p.WaitForExit($limit * 1000); if (-not $ended) { $p.Kill($true); $p.WaitForExit() }
  @{ Ended = $ended; Text = $text.Result }
}
$r = Call '9999' '' 8
Check 'too little memory: it waits, and says so' (-not $r.Ended -and $r.Text -match 'waiting for memory' -and $r.Text -notmatch 'went on')
$r = Call '9999' '1' 20
Check 'a caller has waited already: it goes on' ($r.Ended -and $r.Text -match 'went on')
$r = Call '0.01' '' 90
Check 'enough memory: it goes on' ($r.Ended -and $r.Text -match 'went on')
# the scripts that compile the browser call it; the servers' does not
foreach ($f in 'pegasus\build.ps1', 'tools\update.ps1', 'tools\merge-checks.ps1', 'tools\full-checks.ps1') {
  Check "$f waits" ([bool](Select-String -Path "$PSScriptRoot\..\$f" -Pattern '(^|\s)Wait-PegasusMemory\b' -Quiet))
}
Check 'pegasusserver\build.ps1 does not' (-not (Select-String -Path "$PSScriptRoot\..\pegasusserver\build.ps1" -Pattern 'Wait-PegasusMemory' -Quiet))
if ($bad) { "FAILED: $bad"; exit 1 }
'PASS'
