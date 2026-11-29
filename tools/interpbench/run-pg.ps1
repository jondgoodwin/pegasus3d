# run-pg.ps1 WORLD TAG ROUNDS STEPS : pegasus --steps with PEGASUS_PROFILE_RULES=1, interpreter then PEGASUS_NATIVE=1, round by round
param([string]$World, [string]$Tag, [int]$Rounds, [int]$Steps)
$env:PATH += ";C:\libs\SDL3-3.4.16\lib\x64"
$pg = "C:\src\pegasus3d-wt-native-time\pegasus\build\release\pegasus.exe"
$env:PEGASUS_PROFILE_RULES = "1"
$csv = "C:\src\native-bench\idle\pg-$Tag.csv"
"round,mode,runsTotalUs,perRunUs,stepMedianUs,stepP95Us,stepMaxUs,dropped,loadBefore,loadAfter" | Set-Content $csv
for ($r = 1; $r -le $Rounds; $r++) {
  foreach ($mode in 'interp', 'native') {
    # Both modes explicit: unset is native on Windows since native-default
    if ($mode -eq 'native') { $env:PEGASUS_NATIVE = "1" } else { $env:PEGASUS_NATIVE = "0" }
    $o = & C:\src\native-bench\idle\pin.ps1 "pg-$Tag-$mode-$r" $pg --world $World --steps $Steps 2>&1 | Out-String
    $hdr = ($o -split "`n")[0]
    $lb = if ($hdr -match 'before ([\d.]+)%, after ([\d.]+)%') { "$($Matches[1]),$($Matches[2])" } else { "," }
    $rp = if ($o -match 'run time total ([\d.]+) us \(per run ([\d.]+) us\)') { "$($Matches[1]),$($Matches[2])" } else { "," }
    $sf = if ($o -match 'run time per step median ([\d.]+) us, p95 ([\d.]+) us, max ([\d.]+) us') { "$($Matches[1]),$($Matches[2]),$($Matches[3])" } else { ",," }
    $dr = if ($o -match '(\d+) dropped as late') { $Matches[1] } else { "" }
    "$r,$mode,$rp,$sf,$dr,$lb" | Add-Content $csv
  }
}
"done" | Add-Content $csv
