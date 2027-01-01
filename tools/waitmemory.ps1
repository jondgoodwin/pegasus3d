# Wait-PegasusMemory: a compile of the Pegasus browser calls it just before it starts, and it returns once 5 GB of memory is free.
# Only that compile waits: not the servers', not a test (Jon, 31 Dec 2026). Two compiles that come together start 20 seconds apart, so that
# the second sees some of the memory the first has taken (its peak is about 2 GB). Called by pegasus\build.ps1, tools\update.ps1,
# tools\merge-checks.ps1 and, for its -Full, tools\full-checks.ps1. BROWSER_NEED_GB asks for another amount (a test does); BROWSER_TURN set means a caller has waited already.
function Wait-PegasusMemory {
  if ($env:BROWSER_TURN) { return }
  $need = if ($env:BROWSER_NEED_GB) { [double]$env:BROWSER_NEED_GB } else { 5 }
  $dir = 'C:\src\zz-tmp'; $given = "$dir\browser-turn-given"     # written as each compile starts
  [void][IO.Directory]::CreateDirectory($dir)
  for ($n = 0; ; $n++) {
    try { $free = [Math]::Round((Get-CimInstance Win32_OperatingSystem -ErrorAction Stop).FreePhysicalMemory / 1MB, 1) } catch { return }   # no reading: no wait
    if ($free -ge $need) {
      # one at a time through these lines; Windows lets the file go if the holder is killed
      $look = try { [IO.File]::Open("$dir\browser-turn-look.lock", 'OpenOrCreate', 'ReadWrite', 'None') } catch [IO.IOException] { $null }
      if ($look) {
        try { if (((Get-Date) - [IO.File]::GetLastWriteTime($given)).TotalSeconds -ge 20) { [IO.File]::WriteAllText($given, "$PID"); return } }
        finally { $look.Dispose() }
      }
    } elseif ($n % 60 -eq 0) { Write-Host "waiting for memory: $free GB is free at $(Get-Date -Format HH:mm), and a Pegasus compile starts at $need" }
    Start-Sleep 1
  }
}
