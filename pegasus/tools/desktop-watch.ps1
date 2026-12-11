# W408: the desktop watcher. Runs a command (a test script) and, every 200 ms until it ends, looks at the desktop:
#   - the foreground window is never a Pegasus (pegasus.exe or guidebrowser.exe) window;
#   - no visible Pegasus window has a rectangle that meets a monitor (EnumWindows, MonitorFromRect with MONITOR_DEFAULTTONULL).
# A sighting stops the run at once (the command's process tree is killed) and is logged; the exit code is 1. No sighting: the
# command's own exit code. It prints the number of samples and sightings at the end.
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
function Test-Pegasus([uint32]$ProcId) {
  $p = Get-Process -Id $ProcId -ErrorAction SilentlyContinue
  $p -and ($p.ProcessName -in 'pegasus', 'guidebrowser')
}
$child = Start-Process -FilePath $Command -ArgumentList $Rest -PassThru -NoNewWindow
$samples = 0; $sightings = 0
while (-not $child.HasExited) {
  $samples++
  $fg = [DeskWatch]::Foreground()
  if ($fg -ne 0 -and (Test-Pegasus $fg)) { $sightings++; Write-Host "SIGHTING: sample ${samples}: a Pegasus window (pid $fg) is the foreground window" }
  foreach ($pid2 in ([DeskWatch]::OnScreen() | Sort-Object -Unique)) {
    if (Test-Pegasus $pid2) { $sightings++; Write-Host "SIGHTING: sample ${samples}: a Pegasus window (pid $pid2) meets a monitor" }
  }
  if ($sightings -gt 0) { & taskkill /PID $child.Id /T /F | Out-Null; break }
  Start-Sleep -Milliseconds 200
}
Write-Host "desktop-watch: $samples samples, $sightings sightings"
if ($sightings -gt 0) { exit 1 }
$child.WaitForExit()
exit $child.ExitCode
