# Is this tree fit for master? (W369) One command for the merge checks: builds pegasus, the server and the account service with the
# given compiler, runs both --checks, and prints PASS or FAIL at the first failing step. A merge tests what it changed: the change's own
# tests are the ones its builder hands in, which the merge runs beside this. -Full adds the end-to-end scripts, the
# conformance run and the island browser's build and checks, for a run of everything.
# -Since runs only what covers the change since a git ref (the ref to the working tree, and the untracked files), as picked by
# tools\pick-checks.ps1: nothing for documents, the changed worlds opened off screen, the test scripts that cover the change, a
# changed program built and checked, a changed library's tests, the tests of the libraries that use it and the programs that
# use it, and the default check above for anything else.
# The changed libraries' own tests and the program builds run together, at most $env:PYTHON_CPU_COUNT / 2 at once (4 when it is
# not set; a share of 2 runs them in turn), and -Full's ten end-to-end scripts run all together. In both, the first to
# fail stops the others. Everything else runs one step at a time.
# Usage: pwsh -NoProfile -File tools\merge-checks.ps1 [-Compiler <cone tree>] [-LogDir <dir>] [-Full | -Since <git ref> [-List]]
#   -Compiler  the Cone tree whose conec, conestd and congo build (default: what tools\coneenv.ps1 decides)
#   -LogDir    one log per step (default <tree>\build\merge-checks)
#   -Full      also the end-to-end scripts, conformance and the island browser
#   -Since     only what covers the change since this ref; not with -Full
#   -List      with -Since: print the picks and stop
# A world that is broken on purpose says in its first 10 lines what opening it gives, anything it does not name being 0:
#   Opens with: <n> problems, <n> parts dropped, <n> parts left out, <n> refusals, <n> unread pictures
# Exit 0 only if every step passed (2: the arguments, or git could not list the changes); stops at the first failure. Never refreshes
# or touches the hub (C:\src\pegasus-hub), from any tree.
# Never runs --xr or a window that needs a person; stops only the processes it started, by their ids (a step that outlives its
# limit is stopped by its id; the test scripts stop their own servers). Does not call loaded-run.ps1: wrap it from outside.
# The conformance step compares against the guide browser: $env:GUIDE_EXE, else this tree's own, built here (an old one cannot read today's worlds).
param([string]$Compiler = '', [string]$LogDir = '', [switch]$Full, [string]$Since = '', [switch]$List)
$ErrorActionPreference = 'Stop'
$tree = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..')).TrimEnd('\')
if (($Since -and $Full) -or ($List -and -not $Since)) { Write-Output 'merge-checks: -Since and -Full cannot be given together, and -List needs -Since'; exit 2 }
$picks = $null
if ($Since) {
  # --no-renames: a renamed file's old name counts as a change too
  $diff = @(& git -C $tree -c core.quotepath=false diff --name-only --no-renames $Since -- 2>$null); $c1 = $LASTEXITCODE
  $untracked = @(& git -C $tree -c core.quotepath=false ls-files --others --exclude-standard 2>$null); $c2 = $LASTEXITCODE
  if ($c1 -or $c2) { Write-Output "merge-checks: git could not list the changes since $Since (exit $c1, $c2)"; exit 2 }
  . "$PSScriptRoot\pick-checks.ps1"
  $picks = Get-CheckPicks (@($diff) + @($untracked) | Where-Object { $_ }) $tree
  Write-Output "since ${Since}: $(if ($picks.Why.Count) { 'picked' } else { 'nothing changed' })"
  $picks.Why | ForEach-Object { "  $_" }
  foreach ($t in $picks.ByHand) { "  by hand, not run: $t" }
  "  library tests: $($picks.Libs -join ', '); to build: $($picks.Build -join ', ');--checks: $($picks.Checks -join ', '); scripts: $($picks.Tests -join ', ')"
  if ($List) { exit 0 }
}
if ($Compiler) { $env:CONE_ROOT = [IO.Path]::GetFullPath($Compiler).TrimEnd('\') }
. "$PSScriptRoot\coneenv.ps1"   # $snap, CONGO_HOME, CONEC, CONESTD, CONE_DEPS, LIB and PATH
if (-not $LogDir) { $LogDir = Join-Path $tree 'build\merge-checks' }
New-Item -ItemType Directory -Force $LogDir | Out-Null
$LogDir = (Resolve-Path $LogDir).Path
$pwsh = (Get-Command pwsh).Source
$py = (Get-Command python).Source

# the test scripts' selfsigned.ps1 needs openssl on PATH: Git for Windows has one, whether or not the caller's PATH does
if (-not (Get-Command openssl -ErrorAction SilentlyContinue)) {
  $git = Get-Command git -ErrorAction SilentlyContinue
  if ($git) { $gu = Join-Path (Split-Path (Split-Path $git.Source)) 'usr\bin'; if (Test-Path "$gu\openssl.exe") { $env:PATH = "$env:PATH;$gu" } }
}
$congo = "$snap\tools\congo\congo.py"
$pegExe = "$tree\pegasus\build\release\pegasus.exe"
$srvExe = "$tree\pegasusserver\build\release\pegasusserver.exe"
$guideExe = if ($env:GUIDE_EXE) { $env:GUIDE_EXE } else { "$tree\guidebrowser\build\release\guidebrowser.exe" }
$xrLoader = 'C:\src\openxr\openxr_loader_windows-1.1.65\x64\bin\openxr_loader.dll'
$limitMin = 40       # no test step runs longer than this; it is stopped by its id (and its children) and fails
$buildMin = 120      # a build from nothing under load took over 40 min (9 Dec)
$t0 = Get-Date
$script:n = 0

# A step: a precondition (a file that must exist, or ''), the program and its arguments, the folder to run in. $Judge (given the
# log and the exit code, returns lines saying what is wrong) decides the step instead of the exit code. Its number, and so its
# log's name, is the order it is made in, whenever it is started.
function New-Step([string]$Name, [string]$Needs, [string]$Prog, [string[]]$ArgList, [string]$Cwd, [scriptblock]$Judge) {
  $script:n++
  [pscustomobject]@{ Name = $Name; Needs = $Needs; Prog = $Prog; ArgList = $ArgList; Cwd = $Cwd; Judge = $Judge
    Lim = if ($Name -match '^(build|test)-') { $buildMin } else { $limitMin }   # (a library's tests build it first)
    Log = Join-Path $LogDir ('{0:D2}-{1}.log' -f $script:n, $Name); P = $null; Sw = $null; Rc = 1 }
}
function Start-Step($s) {
  $s.Sw = [Diagnostics.Stopwatch]::StartNew()
  if ($s.Needs -and -not (Test-Path -LiteralPath $s.Needs -PathType Leaf)) { "FAIL: missing $($s.Needs)" | Set-Content $s.Log; $s.Judge = $null; return }
  $s.P = Start-Process -FilePath $s.Prog -ArgumentList $s.ArgList -WorkingDirectory $s.Cwd -RedirectStandardOutput $s.Log -RedirectStandardError "$($s.Log).err" -PassThru -WindowStyle Hidden
  $null = $s.P.Handle
}
function Test-Ended($s) { -not $s.P -or $s.P.HasExited -or $s.Sw.Elapsed.TotalMinutes -ge $s.Lim }
# Stops a process this script started, by its id, with its children. taskkill /T misses a child born while it works, so what is
# under the step is noted before it, and after it whatever is left of that or was born to it is stopped too.
function Stop-Step($s) {
  $mine = @{ $s.P.Id = $s.P.StartTime.AddSeconds(-1) }   # id -> when it was created, so that a reused id is not taken for ours
  $alive = {
    foreach ($c in @(Get-CimInstance Win32_Process -ErrorAction SilentlyContinue | Sort-Object CreationDate)) {
      $id = [int]$c.ProcessId; $par = [int]$c.ParentProcessId
      if (-not $mine.ContainsKey($id) -and $mine.ContainsKey($par) -and $c.CreationDate -ge $mine[$par]) { $mine[$id] = $c.CreationDate; $id }
      elseif ($mine.ContainsKey($id) -and ($c.CreationDate - $mine[$id]).Duration().TotalSeconds -le 1) { $id }
    }
  }
  $null = & $alive
  & taskkill /T /F /PID $s.P.Id *> $null
  $null = $s.P.WaitForExit(10000)
  foreach ($try in 1..5) {
    $left = @(& $alive)
    if (-not $left) { break }
    foreach ($id in $left) { & taskkill /F /PID $id *> $null }
    Start-Sleep -Milliseconds 200
  }
}
function Add-Stderr($s) {
  $err = "$($s.Log).err"
  if (Test-Path $err) { $e = Get-Content $err -Raw; if ($e) { "--- stderr ---`n$e" | Add-Content $s.Log }; Remove-Item $err -Force -ErrorAction SilentlyContinue }
}
# An ended (or overrunning) step: its exit code, its log made whole, its result line
function Complete-Step($s) {
  if ($s.P) {
    if ($s.P.HasExited) { $s.P.WaitForExit(); $s.Rc = $s.P.ExitCode }
    else { Stop-Step $s; $s.Rc = 124; "TIMEOUT after $($s.Lim) min, stopped pid $($s.P.Id) and its children" | Add-Content $s.Log }
    Add-Stderr $s
    if ($null -eq $s.Rc) { $s.Rc = 1 }
  }
  Write-Output ('{0,-22} exit {1,-4} {2,6:N1}s  {3}' -f $s.Name, $s.Rc, $s.Sw.Elapsed.TotalSeconds, $s.Log)
}
# Start the steps in the order given, at most $AtOnce running, and wait for them all. The first that fails ends the run: the
# others still running are stopped, and said to be, so that nobody reads them as failures.
function Wait-Steps([object[]]$Steps, [int]$AtOnce) {
  $waiting = [Collections.Generic.List[object]]::new($Steps); $running = [Collections.Generic.List[object]]::new()
  try {
    while ($waiting.Count -or $running.Count) {
      while ($waiting.Count -and $running.Count -lt $AtOnce) { $s = $waiting[0]; $waiting.RemoveAt(0); Start-Step $s; $running.Add($s) }
      foreach ($s in @($running)) {
        if (-not (Test-Ended $s)) { continue }
        Complete-Step $s
        $null = $running.Remove($s)
        $wrong = @(if ($s.Judge) { & $s.Judge $s.Log $s.Rc } elseif ($s.Rc -ne 0) { "exit $($s.Rc)" })
        if (-not $wrong) { continue }
        if ($s.Judge) { $wrong | ForEach-Object { "  $_" } }
        foreach ($o in @($running)) {
          if (Test-Ended $o) { Complete-Step $o }
          else {
            Stop-Step $o
            Add-Stderr $o
            "STOPPED because $($s.Name) failed; not a failure of this step" | Add-Content $o.Log
            Write-Output ('{0,-22} stopped    {1,6:N1}s  {2}  (because {3} failed; not a failure of its own)' -f $o.Name, $o.Sw.Elapsed.TotalSeconds, $o.Log, $s.Name)
          }
          $null = $running.Remove($o)
        }
        foreach ($o in $waiting) { Write-Output ('{0,-22} not started' -f $o.Name) }
        Write-Output "merge-checks: FAIL at $($s.Name)"; exit 1
      }
      if ($running.Count) { Start-Sleep -Milliseconds 100 }
    }
  } finally { foreach ($s in $running) { if ($s.P -and -not $s.P.HasExited) { Stop-Step $s } } }   # (left only if this script breaks off)
}
# Run one step in turn
function Step([string]$Name, [string]$Needs, [string]$Prog, [string[]]$ArgList, [string]$Cwd, [scriptblock]$Judge) {
  Wait-Steps @(New-Step $Name $Needs $Prog $ArgList $Cwd $Judge) 1
}

# What is wrong with a world's opening (nothing: it is clean, or as the world says it opens).
function Test-Opened([string]$World, [string]$Log, [int]$Rc) {
  $head = (Get-Content -LiteralPath "$tree\pegasus\worlds\$World.ddd" -TotalCount 10) -join "`n"
  $said = if ($head -match 'Opens with:(.*)') { $Matches[1] } else { '' }
  $text = @(Get-Content -LiteralPath $Log)
  $all = $text -join "`n"
  $got = @{ 'unread pictures' = @($text -match '^loader: imageFile: ').Count }
  if ($all -match ' (\d+) problems, (\d+) parts dropped') { $got['problems'] = [int]$Matches[1]; $got['parts dropped'] = [int]$Matches[2] }
  if ($all -match 'after the builds: (\d+) parts left out, (\d+) refusals') { $got['parts left out'] = [int]$Matches[1]; $got['refusals'] = [int]$Matches[2] }
  $wrong = @()
  foreach ($k in 'problems', 'parts dropped', 'parts left out', 'refusals', 'unread pictures') {
    $want = if ($said -match "(\d+) $k") { [int]$Matches[1] } else { 0 }
    if (-not $got.ContainsKey($k)) { $wrong += "the log has no count of $k" } elseif ($got[$k] -ne $want) { $wrong += "${k}: $($got[$k]), expected $want" }
  }
  # parts left out fail the program's own checks, so it then ends with 1
  $wantRc = if ($said -match '[1-9]\d* parts left out') { 1 } else { 0 }
  if ($Rc -ne $wantRc) { $wrong += "pegasus exited $Rc, expected $wantRc" }
  # other files it could not read (a portal card's missing preview picture is only noted: the card still works)
  if ($said -notmatch '[1-9]\d* unread pictures') { $wrong += @($text -match '^loader: .*( cannot be opened| is not a WAV file)' -notmatch '\.preview\.png cannot') }
  if ($wrong) { $wrong += @($text -match '^[^\s:][^:]*\.ddd:\d+:\d+: |^loader: imageFile: ') }
  $text -match '\.preview\.png cannot be opened' | ForEach-Object { "note: $_" } | Write-Host
  $wrong
}

# How many steps run at once: decided here only. Builds and library tests keep processors busy: half the cores the caller was
# given (loaded-run sets PYTHON_CPU_COUNT), at least 1; 4 when it says nothing. The end-to-end scripts mostly wait, so their
# number does not follow the cores.
$cores = $env:PYTHON_CPU_COUNT -as [int]
$buildsAtOnce = if ($cores) { [Math]::Max(1, [int][Math]::Floor($cores / 2)) } else { 4 }
$scriptsAtOnce = 10
# Steps 0 and 1 run together: none of them opens a window, uses a port or measures time, and congo writes each one's output
# under its own package's build folder.
# 0. the changed libraries' own tests (test.ps1 where one has it)
$group = @(foreach ($l in @(if ($picks) { $picks.Libs })) {
  $f = "$tree\$l\test.ps1"
  if (Test-Path -LiteralPath $f) { New-Step "test-$l" $f $pwsh @('-NoProfile', '-File', "`"$f`"") "$tree\$l" }
  else { New-Step "test-$l" $congo $py @($congo, 'test', '--release') "$tree\$l" }
})
# 1. builds (the build scripts' own settings; congo's exit code is the step's; no hub refresh). An up-to-date program is only checked.
$checks = if ($picks) { $picks.Checks } else { 'pegasus', 'server' }
$build = if ($picks) { $picks.Build } else { 'pegasus', 'server', 'accountservice' }
if ('pegasus' -in $build) { $group += New-Step 'build-pegasus' $congo $py @($congo, 'build', '--release') "$tree\pegasus" }
if ('server' -in $build) { $group += New-Step 'build-server' $congo $py @($congo, 'build', '--release') "$tree\pegasusserver" }
if ($Full -or 'browser' -in $build) { $group += New-Step 'build-browser' $congo $py @($congo, 'build', '--release') "$tree\browser" }
# (checkhashes.py checks this tree's own guide browser, so it is built even when GUIDE_EXE names another for conformance)
if (($Full -or 'guide' -in $build) -and (-not $env:GUIDE_EXE -or ($picks -and $picks.Tests.Contains('tools/checkhashes.py')))) {
  # its two C shims are built by hand (cef\build-shim.ps1, shim\build-shim.ps1) and not kept in git: a fresh worktree takes the main checkout's
  foreach ($d in 'cef\bin', 'shim\out') {
    if (-not (Test-Path "$tree\guidebrowser\$d\*.lib")) { New-Item -ItemType Directory -Force "$tree\guidebrowser\$d" | Out-Null; Copy-Item "C:\src\pegasus3d\guidebrowser\$d\*shim.*" "$tree\guidebrowser\$d\" }
  }
  $group += New-Step 'build-guide' $congo $py @($congo, 'build', '--release') "$tree\guidebrowser"
}
if ('accountservice' -in $build) { $group += New-Step 'build-accountservice' $congo $py @($congo, 'build') "$tree\accountservice" }     # debug: signin-test starts build\debug\accountservice.exe
# When more than one builds at once, Pegasus's build, the longest, starts first.
if ($buildsAtOnce -gt 1) { $group = @($group | Where-Object Name -eq 'build-pegasus') + @($group | Where-Object Name -ne 'build-pegasus') }
if ($group) { Wait-Steps $group $buildsAtOnce }
if ('pegasus' -in $build -and (Test-Path $xrLoader)) { Copy-Item $xrLoader "$tree\pegasus\build\release\" -Force }   # beside the exe, as pegasus\build.ps1 does
if ('server' -in $build -and (Test-Path $srvExe)) { Copy-Item $srvExe "$tree\pegasusserver\build\release\pegasus-server.exe" -Force }
# 2. the programs' own checks, by exit code. The island browser's: any NO line, a timeout or a missing exe fails (the W389
# ragdoll-landing exception is gone: the line passes on master, W535).
$brExe = "$tree\browser\build\release\browser.exe"
$browserChecks = { Step 'checks-browser' $brExe $brExe @('--checks') "$tree\browser" }
if ('pegasus' -in $checks) { Step 'checks-pegasus' $pegExe $pegExe @('--checks', '--no-audio') "$tree\pegasus" }
if ('server' -in $checks) { Step 'checks-server' $srvExe $srvExe @('--checks') "$tree\pegasusserver" }
if ('browser' -in $checks) { & $browserChecks }
if ($picks) {
  if ($picks.Worlds.Count) {
    $person = $env:PEGASUS_BROWSER_FILE
    . "$tree\pegasus\tools\testenv.ps1"   # the window stays away, and the person file is a scratch one
    foreach ($w in $picks.Worlds) {
      $shot = Join-Path $LogDir "open-$w.bmp"
      Step "open-$w" $pegExe $pegExe @('--world', "worlds/$w.ddd", '--shot', "`"$shot`"", '--no-audio') "$tree\pegasus" { param($log, $rc) Test-Opened $w $log $rc }
      Remove-Item -LiteralPath $shot -ErrorAction SilentlyContinue
    }
    $env:PEGASUS_BROWSER_FILE = $person   # (each test script makes its own)
  }
  foreach ($t in $picks.Tests) {
    $f = Join-Path $tree $t
    $run = if ($t -like '*.py') { $py, @("`"$f`"") } else { $pwsh, @('-NoProfile', '-File', "`"$f`"") }
    Step ([IO.Path]::GetFileNameWithoutExtension($t)) $f $run[0] $run[1] $tree
  }
  if ($picks.Conformance.Count) {
    Step 'conformance' $guideExe $py (@('-I', "$tree\pegasus\tools\conformance.py", '--pegasus', $pegExe, '--guide', $guideExe) + @($picks.Conformance)) $tree
  }
  Write-Output ('merge-checks: PASS ({0:N0}s; what covers the change since {1})' -f ((Get-Date) - $t0).TotalSeconds, $Since)
  exit 0
}
if (-not $Full) { Write-Output ('merge-checks: PASS ({0:N0}s; builds and both --checks; -Full adds the end-to-end scripts, conformance and the island browser)' -f ((Get-Date) - $t0).TotalSeconds); exit 0 }
# 3. the end-to-end scripts, together: each has its own folders and takes free ports, and stops only what it started. Then the
# guide worlds.
$group = @(foreach ($t in 'gallery-test', 'chess-test', 'store-test', 'gallery-store-test', 'signin-test', 'xrsim-test', 'marker-test', 'pickmove-test', 'xrhands-test', 'watch-test') {
  New-Step $t "$tree\pegasus\tools\$t.ps1" $pwsh @('-NoProfile', '-File', "$tree\pegasus\tools\$t.ps1") $tree
})
Wait-Steps $group $scriptsAtOnce
Step 'conformance' $guideExe $py @('-I', "$tree\pegasus\tools\conformance.py", '--pegasus', $pegExe, '--guide', $guideExe) $tree
# 4. last: the island browser's own checks
& $browserChecks
Write-Output ('merge-checks: PASS ({0:N0}s)' -f ((Get-Date) - $t0).TotalSeconds)
exit 0
