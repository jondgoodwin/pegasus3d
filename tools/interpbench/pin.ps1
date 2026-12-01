# pin.ps1 NAME EXE [ARGS...]   (NB6)
# Runs EXE pinned to one logical CPU of a P-core (the one, of CPUs 0-15, whose core -- itself and its hyper-thread sibling --
# is least busy over a 3 s sample), writes C:\src\native-bench\idle\NAME.txt with the machine load before and after, and the output.
# Extra environment goes in $env: before the call. Refuses to run while Jon's pegasus runs: a pegasus.exe from either of
# the two paths below (other copies are build lanes').
param([string]$Name, [string]$Exe, [Parameter(ValueFromRemainingArguments = $true)]$Rest)
$out = "C:\src\native-bench\idle\$Name.txt"
$jon = Get-CimInstance Win32_Process -Filter "Name='pegasus.exe'" | Where-Object { $_.ExecutablePath -in 'C:\src\pegasus3d\pegasus\build\release\pegasus.exe','C:\src\pegasus-hub\pegasus.exe' }
if ($jon) { "Jon's browser is running: not timing"; exit 3 }
function Sample($sec) {
  $c = Get-Counter '\Processor(*)\% Processor Time' -SampleInterval 1 -MaxSamples $sec
  $acc = @{}
  foreach ($s in $c) { foreach ($i in $s.CounterSamples) { $acc[$i.InstanceName] += $i.CookedValue / $sec } }
  $acc
}
$b = Sample 3
$total = $b['_total']
$best = -1; $bestLoad = 1e9
foreach ($core in 0..7) {
  $l = $b["$(2*$core)"] + $b["$(2*$core+1)"]
  if ($l -lt $bestLoad) { $bestLoad = $l; $best = $core }
}
$cpu = if ($b["$(2*$best)"] -le $b["$(2*$best+1)"]) { 2*$best } else { 2*$best+1 }
$mask = [int64]1 -shl $cpu
$sib = if ($cpu % 2 -eq 0) { $cpu + 1 } else { $cpu - 1 }
$t0 = Get-Date
$psi = New-Object System.Diagnostics.ProcessStartInfo
$psi.FileName = $Exe; $psi.Arguments = ($Rest -join ' '); $psi.UseShellExecute = $false
$psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
$p = [System.Diagnostics.Process]::Start($psi)
try { $p.ProcessorAffinity = [IntPtr]$mask } catch {}
$stdout = $p.StandardOutput.ReadToEndAsync(); $stderr = $p.StandardError.ReadToEndAsync()
$p.WaitForExit()
$a = Sample 3
$hdr = "table $Name; $($Exe) $($Rest -join ' '); started $t0; pinned to logical CPU $cpu (mask 0x$('{0:X}' -f $mask); P-core, sibling CPU $sib busy $([math]::Round($b["$sib"],1))% before, own CPU $([math]::Round($b["$cpu"],1))%); total CPU load before $([math]::Round($total,1))%, after $([math]::Round($a['_total'],1))% (3 s samples); exit $($p.ExitCode); wall $([math]::Round(((Get-Date)-$t0).TotalSeconds,1)) s"
Set-Content -Path $out -Value ($hdr + "`n" + $stdout.Result + $stderr.Result)
$hdr
$stdout.Result
$stderr.Result
