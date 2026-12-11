# W408: the desktop watcher. Runs a command (a test script) and, every 200 ms until it ends, looks at the desktop:
#   - the foreground window (GetForegroundWindow);
#   - every visible window whose rectangle meets a monitor (EnumWindows, MonitorFromRect with MONITOR_DEFAULTTONULL).
# Every Pegasus (pegasus.exe / guidebrowser.exe) sighting is LOGGED with its pid and exe path, and with whether it belongs to this run
# (the command's process tree). The run is stopped at once, exit code 1, only on a sighting of this run's own Pegasus, or of a window of this
# run's tree taking the foreground. Another process's window (another lane's Pegasus, Jon's own) is logged and the run carries on.
# It prints the samples, the sightings of ours and the foreign ones at the end.
#   pwsh -NoProfile -File pegasus\tools\desktop-watch.ps1 pwsh -NoProfile -File pegasus\tools\drive-test.ps1
param([Parameter(Mandatory, Position = 0)][string]$Command, [Parameter(ValueFromRemainingArguments)][string[]]$Rest)
Add-Type -TypeDefinition @'
using System; using System.Collections.Generic; using System.Runtime.InteropServices;
public static class DeskWatch {
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
  delegate bool EnumProc(IntPtr h, IntPtr p);
  [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc f, IntPtr p);
  [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] static extern IntPtr MonitorFromRect(ref RECT r, uint flags);
  [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  public static uint Foreground() { uint pid; GetWindowThreadProcessId(GetForegroundWindow(), out pid); return pid; }
  // the process ids of visible windows whose rectangle meets a monitor
  public static List<uint> OnScreen() {
    var found = new List<uint>();
    EnumWindows((h, p) => {
      if (!IsWindowVisible(h)) return true;
      RECT r; if (!GetWindowRect(h, out r)) return true;
      if (MonitorFromRect(ref r, 0) == IntPtr.Zero) return true;   // MONITOR_DEFAULTTONULL: no monitor meets it
      uint pid; GetWindowThreadProcessId(h, out pid); found.Add(pid); return true;
    }, IntPtr.Zero);
    return found;
  }
}
'@
function Get-Tree([int]$root) {   # the pids of the command and everything it started
  $all = Get-CimInstance Win32_Process -Property ProcessId, ParentProcessId
  $set = [System.Collections.Generic.HashSet[int]]::new(); [void]$set.Add($root)
  do { $n = $set.Count; foreach ($q in $all) { if ($set.Contains([int]$q.ParentProcessId)) { [void]$set.Add([int]$q.ProcessId) } } } while ($set.Count -ne $n)
  $set
}
function Pegasus-Path([uint32]$ProcId) {   # the exe path when pid is a Pegasus process, else $null
  $p = Get-Process -Id $ProcId -ErrorAction SilentlyContinue
  if ($p -and ($p.ProcessName -in 'pegasus', 'guidebrowser')) { "$($p.Path)" } else { $null }
}
$child = Start-Process -FilePath $Command -ArgumentList $Rest -PassThru -NoNewWindow
$samples = 0; $ours = 0; $foreign = 0; $tree = Get-Tree $child.Id; $lastFg = 0
while (-not $child.HasExited) {
  $samples++
  if ($samples % 5 -eq 1) { $tree = Get-Tree $child.Id }   # the tree changes as the test starts each pegasus
  $fg = [DeskWatch]::Foreground()
  if ($fg -ne 0 -and $fg -ne $lastFg) {
    $lastFg = $fg
    $path = Pegasus-Path $fg
    if ($path -or $tree.Contains([int]$fg)) { if ($tree.Contains([int]$fg)) { $ours++ } else { $foreign++ }; Write-Host "SIGHTING: sample ${samples}: foreground window of pid $fg exe $path ours=$($tree.Contains([int]$fg))" }
  }
  foreach ($pid2 in ([DeskWatch]::OnScreen() | Sort-Object -Unique)) {
    $path = Pegasus-Path $pid2
    if ($path) {
      $mine = $tree.Contains([int]$pid2)
      if ($mine) { $ours++ } else { $foreign++ }
      Write-Host "SIGHTING: sample ${samples}: a Pegasus window of pid $pid2 exe $path meets a monitor ours=$mine"
    }
  }
  if ($ours -gt 0) { & taskkill /PID $child.Id /T /F | Out-Null; break }
  Start-Sleep -Milliseconds 200
}
Write-Host "desktop-watch: $samples samples, $ours sightings of this run's own windows, $foreign of other processes' (logged, run carried on)"
if ($ours -gt 0) { exit 1 }
$child.WaitForExit()
exit $child.ExitCode
