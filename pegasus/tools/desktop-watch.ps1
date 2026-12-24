# W408: the desktop watcher. Runs a command (a test script) and, every 200 ms until it ends, looks at the desktop:
#   - the foreground window (GetForegroundWindow);
#   - every visible window whose rectangle meets a monitor (EnumWindows, MonitorFromRect with MONITOR_DEFAULTTONULL).
# Every sighting of a Pegasus (pegasus.exe / guidebrowser.exe) window, or of any window of the command's process tree, is LOGGED with its
# hwnd, class, title, rect, style, exstyle, pid, exe path, and whether it is the foreground window. Round 3: a sighting says WHAT it saw.
# The run is stopped at once, exit code 1, only on a sighting of a Pegasus window of this run's own tree, or of a window of this run's tree
# taking the foreground. Another process's window (another lane's Pegasus, Jon's own) and a non-Pegasus window of the tree (a console) are
# logged (once per hwnd) and the run carries on. It prints the samples, the sightings of ours and the foreign ones at the end.
#   pwsh -NoProfile -File pegasus\tools\desktop-watch.ps1 pwsh -NoProfile -File pegasus\tools\drive-shell-test.ps1
param([Parameter(Mandatory, Position = 0)][string]$Command, [Parameter(ValueFromRemainingArguments)][string[]]$Rest)
Add-Type -TypeDefinition @'
using System; using System.Collections.Generic; using System.Runtime.InteropServices; using System.Text;
public static class DeskWatch {
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
  delegate bool EnumProc(IntPtr h, IntPtr p);
  [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc f, IntPtr p);
  [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] static extern IntPtr MonitorFromRect(ref RECT r, uint flags);
  [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll", EntryPoint = "GetWindowLongPtrW")] static extern IntPtr GetWindowLongPtr(IntPtr h, int i);
  public class Win { public long Hwnd; public uint Pid; public string Cls, Title; public int L, T, R, B; public long Style, ExStyle; public bool Fg; }
  public static uint Foreground() { uint pid; GetWindowThreadProcessId(GetForegroundWindow(), out pid); return pid; }
  // the visible windows whose rectangle meets a monitor
  public static List<Win> OnScreen() {
    var found = new List<Win>(); var fg = GetForegroundWindow();
    EnumWindows((h, p) => {
      if (!IsWindowVisible(h)) return true;
      RECT r; if (!GetWindowRect(h, out r)) return true;
      if (r.R <= r.L || r.B <= r.T) return true;   // round 3: a 0x0 window (the ConPTY's PseudoConsoleWindow at 0,0,0,0) is seen by no one
      if (MonitorFromRect(ref r, 0) == IntPtr.Zero) return true;   // MONITOR_DEFAULTTONULL: no monitor meets it
      uint pid; GetWindowThreadProcessId(h, out pid);
      var c = new StringBuilder(256); GetClassName(h, c, 256); var t = new StringBuilder(256); GetWindowText(h, t, 256);
      found.Add(new Win { Hwnd = h.ToInt64(), Pid = pid, Cls = c.ToString(), Title = t.ToString(), L = r.L, T = r.T, R = r.R, B = r.B,
        Style = GetWindowLongPtr(h, -16).ToInt64(), ExStyle = GetWindowLongPtr(h, -20).ToInt64(), Fg = h == fg });
      return true;
    }, IntPtr.Zero);
    return found;
  }
}
'@
function Get-Tree([int]$root) {   # the pids of the command and everything it started
  $all = Get-CimInstance Win32_Process -Property ProcessId, ParentProcessId
  $set = [System.Collections.Generic.HashSet[int]]::new(); [void]$set.Add($root)
  do { $n = $set.Count; foreach ($q in $all) { if ($set.Contains([int]$q.ParentProcessId)) { [void]$set.Add([int]$q.ProcessId) } } } while ($set.Count -ne $n)
  , $set   # (the comma: a one-element set is not unrolled to an int)
}
function Pegasus-Path([uint32]$ProcId) {   # the exe path when pid is a Pegasus process, else $null
  $p = Get-Process -Id $ProcId -ErrorAction SilentlyContinue
  if ($p -and ($p.ProcessName -in 'pegasus', 'guidebrowser')) { "$($p.Path)" } else { $null }
}
$child = Start-Process -FilePath $Command -ArgumentList $Rest -PassThru -NoNewWindow
$samples = 0; $ours = 0; $foreign = 0; $tree = Get-Tree $child.Id; $logged = @{}
$t0 = [DateTime]::UtcNow
while (-not $child.HasExited) {
  $samples++
  if ($samples % 5 -eq 1) { $tree = Get-Tree $child.Id }   # the tree changes as the test starts each pegasus
  foreach ($w in [DeskWatch]::OnScreen()) {
    $path = Pegasus-Path $w.Pid
    $mine = $tree.Contains([int]$w.Pid)
    if (-not $path -and -not $mine) { continue }
    $key = "$($w.Hwnd)"
    if (-not $logged.ContainsKey($key)) {
      $logged[$key] = 1
      $sec = ([DateTime]::UtcNow - $t0).TotalSeconds
      Write-Host ("SIGHTING: sample {0} at {1:N1} s: hwnd 0x{2:X} pid {3} exe '{4}' class '{5}' title '{6}' rect ({7},{8},{9},{10}) style 0x{11:X} exstyle 0x{12:X} foreground={13} ours={14} pegasus={15}" -f $samples, $sec, $w.Hwnd, $w.Pid, $path, $w.Cls, $w.Title, $w.L, $w.T, $w.R, $w.B, $w.Style, $w.ExStyle, $w.Fg, $mine, [bool]$path)
    }
    if ($path -and $mine) { $ours++ } elseif ($path) { $foreign++ }
    if ($w.Fg -and $mine -and -not $path) { $ours++ }
  }
  if ($ours -gt 0) { & taskkill /PID $child.Id /T /F | Out-Null; break }
  Start-Sleep -Milliseconds 200
}
Write-Host "desktop-watch: $samples samples, $ours sightings of this run's own windows, $foreign of other processes' (logged, run carried on)"
if ($ours -gt 0) { exit 1 }
$child.WaitForExit()
exit $child.ExitCode
