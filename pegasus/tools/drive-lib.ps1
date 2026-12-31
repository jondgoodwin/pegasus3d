# What the drive tests share (drive-shell-test.ps1, drive-menu-test.ps1, drive-address-test.ps1): a real 1280x720 window of
# build\release\pegasus.exe for each script, driven by injected SDL events (--drive, W333), up to three at once, the result read from its log.
# Dot-source it after setting $out (the test's own output folder); it is not a test itself.
$here = $PSScriptRoot
$pg = Split-Path -Parent $here
. (Join-Path $here 'testenv.ps1')   # W408: the test window stays off the screen
$env:PEGASUS_UI_SCALE = '1.0'   # W427: the scripts click at absolute points of the menu and the portal
$testPerson = $env:PEGASUS_BROWSER_FILE   # W490: what this process goes back to after a window's own person file (never unset: unset is the person's own)
$exe = Join-Path $pg 'build\release\pegasus.exe'
New-Item -ItemType Directory -Force $out | Out-Null
$fail = 0
function Check($what, $ok) { if ($ok) { Write-Host "ok   $what" } else { Write-Host "FAIL $what"; $script:fail++ } }
function Lines($log, $pat) { @(Select-String -Path $log -Pattern $pat | ForEach-Object { $_.Line }) }

# Start one window: its own log, picture folder and person file. Its variables are this process's, set for this one start only.
function Start-Window($w) {
  $name = $w.Name
  $log = Join-Path $out "$name.log"
  $shots = Join-Path $out $name
  New-Item -ItemType Directory -Force $shots | Out-Null
  Remove-Item $log, "$log.err", "$shots\*" -ErrorAction SilentlyContinue
  $person = Join-Path $out "$name-person.txt"
  Remove-Item $person -ErrorAction SilentlyContinue
  if ($w.Person) { Set-Content $person $w.Person }
  $cwd = if ($w.Cwd) { $w.Cwd } else { $pg }
  $extra = if ($w.Extra) { $w.Extra } else { @() }
  # (a path with a space is quoted: Start-Process joins the list into one line)
  $argList = @('--no-audio', '--world', $w.World, '--drive', $w.Script, '--drive-log', $log, '--drive-dir', $shots) + $extra | ForEach-Object { if ("$_" -match ' ') { "`"$_`"" } else { $_ } }
  $vars = @{ PEGASUS_BROWSER_FILE = $person }
  if ($w.Env) { $vars += $w.Env }
  $before = @{}
  foreach ($k in $vars.Keys) { $before[$k] = [Environment]::GetEnvironmentVariable($k); [Environment]::SetEnvironmentVariable($k, $vars[$k]) }
  try {
    $p = Start-Process -NoNewWindow $exe -ArgumentList $argList -WorkingDirectory $cwd -RedirectStandardOutput $log -RedirectStandardError "$log.err" -PassThru
    $null = $p.Handle   # (so ExitCode can be read after it ends)
  } finally {
    foreach ($k in $before.Keys) { [Environment]::SetEnvironmentVariable($k, $before[$k]) }
    $env:PEGASUS_BROWSER_FILE = $testPerson
  }
  [pscustomobject]@{ Name = $name; Proc = $p; Log = $log; Broken = [bool]$w.Broken; Time = [Diagnostics.Stopwatch]::StartNew() }
}

# Run every window of the list, up to three at once, then check each (in the list's order) and return them by name: .Log, .Proc.ExitCode.
# A window is a hashtable: Name, World, Script (the .drive file); Extra (more arguments), Cwd (start folder), Env (variables for it only),
# Person (the lines of its person file), Broken (a run broken on purpose: its own run checks are not the test's).
function Run-Script($windows) {
  $queue = [Collections.Generic.Queue[object]]::new()
  foreach ($w in $windows) { $queue.Enqueue($w) }
  $running = @()
  $done = [ordered]@{}
  try {
    while ($queue.Count -or $running.Count) {
      while ($queue.Count -and $running.Count -lt 3) { $running += Start-Window $queue.Dequeue() }
      Start-Sleep -Milliseconds 100
      foreach ($r in @($running)) {
        if (-not $r.Proc.HasExited) {
          if ($r.Time.Elapsed.TotalSeconds -lt 120) { continue }
          Stop-Process -Id $r.Proc.Id -Force; Write-Host "TIMEOUT: $($r.Name)"
        }
        $r.Proc.WaitForExit()
        Write-Host ("     $($r.Name): {0:N1} s" -f $r.Time.Elapsed.TotalSeconds)
        $done[$r.Name] = $r
        $running = @($running | Where-Object { $_.Name -ne $r.Name })
      }
    }
  } finally {
    foreach ($r in $running) { if (-not $r.Proc.HasExited) { Stop-Process -Id $r.Proc.Id -Force -ErrorAction SilentlyContinue } }
  }
  foreach ($w in $windows) {
    $r = $done[$w.Name]
    if ($r.Broken) { continue }
    Check "$($r.Name) ran to its end" ((Test-Path $r.Log) -and (Select-String -Path $r.Log -Pattern 'drive: done' -Quiet) -and $r.Proc.ExitCode -eq 0)
    Check "$($r.Name): the window's Vulkan run had the validation layer on" ([bool](Select-String -Path $r.Log -Pattern 'render: Vulkan validation layer on' -Quiet))
    Check "$($r.Name): the window's Vulkan run printed no validation error" (-not (Select-String -Path "$($r.Log).err" -Pattern 'Vulkan error' -Quiet))
  }
  $done
}

# The last line of a test: the count of failures, as the exit code.
function Finish-Test { if ($fail -gt 0) { Write-Host "$fail failed"; exit 1 }; Write-Host 'all ok'; exit 0 }
