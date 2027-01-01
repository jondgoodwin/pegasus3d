# Is this tree fit for master? (W369) One command for the merge checks: builds pegasus, the server and the account service with the
# given compiler, runs both --checks, and prints PASS or FAIL at the first failing step. A merge tests what it changed: the change's own
# tests are the ones its builder hands in, which the merge runs beside this. -Full runs everything there is to check, goes on
# after a failure and names each with the command that runs it alone: see tools\full-checks.ps1.
# -Since runs only what covers the change since a git ref (the ref to the working tree, and the untracked files), as picked by
# tools\pick-checks.ps1: nothing for documents, the worlds that use a changed world file opened off screen, the test scripts that
# cover the change (a file that many cover picks none), a changed program built and checked, a changed library's own tests and the
# programs people run that use it, and the default check above for anything else. The rest waits for the night's -Full.
# A change of world files only (pegasus\worlds, pegasus\marketplace) compiles no Pegasus: the installed one (C:\src\pegasus-hub)
# opens the worlds, and stands in pegasus\build\release for the test scripts when the tree has no build. It may be older than the
# tree: what fails with it is tried again with this tree's own build, and that result counts. With none installed, Pegasus is built
# as for any change.
# The picked libraries' tests and the program builds run together, at most $env:PYTHON_CPU_COUNT / 2 at once (4 when it is
# not set; a share of 2 runs them in turn). The picked test scripts run at most three at once, then those marked `# Alone:` one
# at a time. A script that fails doesn't stop the others: each that failed runs once more by itself at the end, and one
# that then passes is named UNRELIABLE and doesn't fail the run. Of builds and library tests running together the first to fail
# stops the others. Everything else runs one step at a time.
# Usage: pwsh -NoProfile -File tools\merge-checks.ps1 [-Compiler <cone tree>] [-LogDir <dir>] [-Full [-Only <name>] [-List] | -Since <git ref> [-List]]
#   -Compiler  the Cone tree whose conec, conestd and congo build (default: what tools\coneenv.ps1 decides)
#   -LogDir    one log per step (default <tree>\build\merge-checks)
#   -Full      everything (tools\full-checks.ps1)
#   -Only      with -Full: run that one check, building first what it needs
#   -Since     only what covers the change since this ref; not with -Full
#   -List      with -Since or -Full: print what would run and stop
# A world that is broken on purpose says so in its first 10 lines (tools\opened.ps1). With -Since, once the picked worlds have opened
# cleanly they are read for surfaces the change laid in the same place (opened.ps1 Find-Flicker): a new pair is FAIL at flicker.
# Exit 0 only if every step passed (2: the arguments, or git could not list the changes); without -Full stops at the first failure. Never refreshes
# or writes the hub (C:\src\pegasus-hub), from any tree.
# Never runs --xr or a window that needs a person; stops only the processes it started, by their ids (a step that outlives its
# limit is stopped by its id; the test scripts stop their own servers). Does not call loaded-run.ps1: wrap it from outside.
# The conformance step compares against the guide browser: $env:GUIDE_EXE, else this tree's own, built here (an old one cannot read today's worlds).
param([string]$Compiler = '', [string]$LogDir = '', [switch]$Full, [string]$Since = '', [switch]$List, [string]$Only = '')
$ErrorActionPreference = 'Stop'
$tree = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..')).TrimEnd('\')
if (($Since -and $Full) -or ($List -and -not $Since -and -not $Full) -or ($Only -and -not $Full)) { Write-Output 'merge-checks: -Since and -Full cannot be given together, -List needs one of them, and -Only needs -Full'; exit 2 }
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
  if ($picks.Installed) { '  world files only: the installed Pegasus opens them' }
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
$env:PEGASUS_VALIDATE = '1'   # every run this starts draws under Vulkan's validation layer (--checks counts its messages)
$congo = "$snap\tools\congo\congo.py"
$pegExe = "$tree\pegasus\build\release\pegasus.exe"
$srvExe = "$tree\pegasusserver\build\release\pegasusserver.exe"
$guideExe = if ($env:GUIDE_EXE) { $env:GUIDE_EXE } else { "$tree\guidebrowser\build\release\guidebrowser.exe" }
$xrLoader = 'C:\src\openxr\openxr_loader_windows-1.1.65\x64\bin\openxr_loader.dll'
$hub = 'C:\src\pegasus-hub'   # the installed Pegasus: read and run, never written
$borrow = $picks -and $picks.Installed -and (Test-Path "$hub\pegasus.exe")
if ($picks -and $picks.Installed -and -not $borrow -and ($picks.Worlds.Count -or $picks.Uses.Count)) { [void]$picks.Build.Add('pegasus') }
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
    Log = Join-Path $LogDir ('{0:D2}-{1}.log' -f $script:n, $Name); P = $null; Sw = $null; Rc = 1; May = $false; Alone = $false }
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
# -May (every step), or a step's own May: its failure doesn't end the run, the step is put in $script:missed
# -Gather: no failure ends the run; the steps that failed are put in $script:failed
function Wait-Steps([object[]]$Steps, [int]$AtOnce, [switch]$May, [switch]$Gather) {
  $script:missed = @(); $script:failed = @()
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
        if ($May -or $s.May) { "$($s.Name) failed with the installed Pegasus or an earlier build: building this tree's to try again"; $script:missed += $s; continue }
        if ($Gather) { $script:failed += $s; continue }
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

. "$PSScriptRoot\opened.ps1"  # what is wrong with a world's opening, and with directory.txt
. "$PSScriptRoot\pick-checks.ps1"  # Test-PackageTests

# The reason a script gives in its first 15 lines by a line `# <Mark>: <reason>` (nothing: it isn't so marked)
function Get-Mark([string]$File, [string]$Mark) {
  foreach ($line in @(Get-Content -LiteralPath $File -TotalCount 15)) { if ($line -match "^# ${Mark}:\s*(\S.*)$") { return $Matches[1].Trim() } }
}
# A server that serves at an address and has no key yet makes one, and servers started together each make their own (a fault of
# pegasusserver, seen on a fresh tree). So before test scripts run together, one server alone makes the key in the two folders
# they look in: serverkey\ under the tree's root and under pegasus\.
function New-ServerKeys {
  if (-not (Test-Path -LiteralPath $srvExe)) { return }
  foreach ($d in $tree, "$tree\pegasus") {
    if (Test-Path -LiteralPath "$d\serverkey\serverkey.sec") { continue }
    $s = New-Step 'server-key' $srvExe $srvExe @('--port', '0', '--loopback', '--dev-names', '--steps', '1', '--world-dir', "`"$tree\pegasus\tools\fixtures`"",
      '--world-url', 'https://localhost/first.ddd', '--key-dir', "`"$d\serverkey`"") $tree
    # not through Wait-Steps: a driven run that nobody joins ends with 1, and no outcome here may end the run. Without a key the
    # scripts run as they would have.
    $s.Lim = 1
    Start-Step $s
    while (-not (Test-Ended $s)) { Start-Sleep -Milliseconds 100 }
    if (-not $s.P.HasExited) { Stop-Step $s }
    Add-Stderr $s
    Write-Output "server key in $d\serverkey: $(if (Select-String -LiteralPath $s.Log -Pattern "the server's key" -Quiet) { 'made' } else { "NOT made, see $($s.Log)" })"
  }
}

# How many steps run at once: decided here only. Builds and library tests keep processors busy: half the cores the caller was
# given (loaded-run sets PYTHON_CPU_COUNT), at least 1; 4 when it says nothing.
$cores = $env:PYTHON_CPU_COUNT -as [int]
$buildsAtOnce = if ($cores) { [Math]::Max(1, [int][Math]::Floor($cores / 2)) } else { 4 }
# Steps 0 and 1 run together: none of them opens a window, uses a port or measures time, and congo writes each one's output
# under its own package's build folder.
# 0. the picked libraries' tests (test.ps1 where one has it)
$group = @(foreach ($l in @(if ($picks) { $picks.Libs })) {
  $f = "$tree\$l\test.ps1"
  if (Test-Path -LiteralPath $f) { New-Step "test-$l" $f $pwsh @('-NoProfile', '-File', "`"$f`"") "$tree\$l" }
  else { New-Step "test-$l" $congo $py @($congo, 'test', '--release') "$tree\$l" }
})
# 1. builds (the build scripts' own settings; congo's exit code is the step's; no hub refresh). An up-to-date program is only checked.
$checks = if ($picks) { $picks.Checks } else { 'pegasus', 'server' }
$build = if ($picks) { $picks.Build } else { 'pegasus', 'server', 'accountservice' }
. "$PSScriptRoot\waitmemory.ps1"
function New-PegasusBuild { New-Step 'build-pegasus' $congo $py @($congo, 'build', '--release') "$tree\pegasus" }
function Add-Loader { if (Test-Path $xrLoader) { Copy-Item $xrLoader "$tree\pegasus\build\release\" -Force } }   # beside the exe, as pegasus\build.ps1 does
# the guide browser's two C shims are built by hand (cef\build-shim.ps1, shim\build-shim.ps1) and not kept in git: a fresh worktree
# takes the main checkout's
function Add-GuideShims {
  foreach ($d in 'cef\bin', 'shim\out') {
    if (-not (Test-Path "$tree\guidebrowser\$d\*.lib")) { New-Item -ItemType Directory -Force "$tree\guidebrowser\$d" | Out-Null; Copy-Item "C:\src\pegasus3d\guidebrowser\$d\*shim.*" "$tree\guidebrowser\$d\" }
  }
}
# (full-checks.ps1 sets $fullRc and returns: `exit` in a dot-sourced script only returns to here)
if ($Full) { $fullRc = 1; . "$PSScriptRoot\full-checks.ps1"; exit $fullRc }
if ('pegasus' -in $build) { $group += New-PegasusBuild }
if ('server' -in $build) { $group += New-Step 'build-server' $congo $py @($congo, 'build', '--release') "$tree\pegasusserver" }
if ('browser' -in $build) { $group += New-Step 'build-browser' $congo $py @($congo, 'build', '--release') "$tree\browser" }
# (checkhashes.py checks this tree's own guide browser, so it is built even when GUIDE_EXE names another for conformance)
if ('guide' -in $build -and (-not $env:GUIDE_EXE -or ($picks -and $picks.Tests.Contains('tools/checkhashes.py')))) {
  Add-GuideShims
  $group += New-Step 'build-guide' $congo $py @($congo, 'build', '--release') "$tree\guidebrowser"
}
if ('accountservice' -in $build) { $group += New-Step 'build-accountservice' $congo $py @($congo, 'build') "$tree\accountservice" }     # debug: signin-test starts build\debug\accountservice.exe
# When more than one builds at once, Pegasus's build, the longest, starts first.
if ($buildsAtOnce -gt 1) { $group = @($group | Where-Object Name -eq 'build-pegasus') + @($group | Where-Object Name -ne 'build-pegasus') }
if ('pegasus' -in $build) { Wait-PegasusMemory }
if ($group) { Wait-Steps $group $buildsAtOnce }
if ('pegasus' -in $build) { Add-Loader }
if ('server' -in $build -and (Test-Path $srvExe)) { Copy-Item $srvExe "$tree\pegasusserver\build\release\pegasus-server.exe" -Force }
# 2. the programs' own checks, by exit code. The island browser's: any NO line, a timeout or a missing exe fails (the W389
# ragdoll-landing exception is gone: the line passes on master, W535).
$brExe = "$tree\browser\build\release\browser.exe"
$browserChecks = { Step 'checks-browser' $brExe $brExe @('--checks') "$tree\browser" }
if ('pegasus' -in $checks) { Step 'checks-pegasus' $pegExe $pegExe @('--checks', '--no-audio') "$tree\pegasus" }
if ('server' -in $checks) { Step 'checks-server' $srvExe $srvExe @('--checks') "$tree\pegasusserver" }
if ('browser' -in $checks) { & $browserChecks }
if ($picks) {
  if ($picks.Directory) {
    $wrong = @(Test-Directory "$tree\pegasus")
    if ($wrong) { $wrong | ForEach-Object { "  $_" }; Write-Output 'merge-checks: FAIL at directory'; exit 1 }
    'directory.txt          ok'
  }
  # World files only ($borrow): the program is the installed one until something fails with it, then this tree's own, built.
  # Worlds are opened from the hub even when the tree has a build: that build may be from any old commit, and the installed program
  # is the one the world will be seen in. The test scripts take pegasus\build\release\pegasus.exe: a build the tree has is left for
  # them; without one the installed program stands there for this run (congo always links anew, so it never takes it for its own).
  $placed = @()
  function Build-Instead {
    Wait-PegasusMemory
    Wait-Steps @(New-PegasusBuild) 1
    Add-Loader
    $script:borrow = $false; $script:placed = @()
  }
  try {
    if ($picks.Worlds.Count) {
      $person = $env:PEGASUS_BROWSER_FILE
      . "$tree\pegasus\tools\testenv.ps1"   # the window stays away, and the person file is a scratch one
      foreach ($w in $picks.Worlds) {
        $name = $w -replace '^worlds/|\.ddd$' -replace '[\\/]', '-'
        $shot = Join-Path $LogDir "open-$name.bmp"
        $open = { param($exe) New-Step "open-$name" $exe $exe @('--world', $w, '--shot', "`"$shot`"", '--no-audio') "$tree\pegasus" { param($log, $rc) Test-Opened "$tree\pegasus\$w" $log $rc } }
        $may = [bool]$borrow
        Wait-Steps @(& $open $(if ($may) { "$hub\pegasus.exe" } else { $pegExe })) 1 -May:$may
        if ($missed) { Build-Instead; Wait-Steps @(& $open $pegExe) 1 }
        Remove-Item -LiteralPath $shot -ErrorAction SilentlyContinue
      }
      $env:PEGASUS_BROWSER_FILE = $person   # (each test script makes its own)
      $flicker = @(Find-Flicker @($picks.Worlds) $tree $Since $hub)
      if ($flicker) { $flicker | ForEach-Object { "  $_" }; Write-Output 'merge-checks: FAIL at flicker'; exit 1 }
    }
    if ($borrow -and $picks.Uses.Count -and -not (Test-Path $pegExe)) {
      New-Item -ItemType Directory -Force (Split-Path $pegExe) | Out-Null
      # (only what is missing: a dll congo put there is a link into its store, never to be written over)
      foreach ($f in Get-ChildItem "$hub\*" -Include pegasus.exe, *.dll -File) {
        $to = Join-Path (Split-Path $pegExe) $f.Name
        if (-not (Test-Path $to)) { Copy-Item $f.FullName $to; $placed += $to }
      }
    }
    $scripts = @(foreach ($t in $picks.Tests) {
      $f = Join-Path $tree $t
      $run = if ($t -like '*.py') { $py, @("`"$f`"") } else { $pwsh, @('-NoProfile', '-File', "`"$f`"") }
      $s = New-Step ([IO.Path]::GetFileNameWithoutExtension($t)) $f $run[0] $run[1] $tree
      $s.May = $picks.Uses.Contains($t)
      $s.Alone = (Test-Path -LiteralPath $f) -and [bool](Get-Mark $f 'Alone')
      $s
    })
    # three at once, as -Full runs them, then those that need the machine quiet one at a time
    if (@($scripts | Where-Object { -not $_.Alone }).Count -gt 1) { New-ServerKeys }
    $bad = @()
    foreach ($batch in @{ AtOnce = 3; Alone = $false }, @{ AtOnce = 1; Alone = $true }) {
      $these = @($scripts | Where-Object Alone -eq $batch.Alone)
      if (-not $these) { continue }
      foreach ($s in $these) { $s.May = $s.May -and $borrow }
      Wait-Steps $these $batch.AtOnce -Gather
      $bad += $failed
      if ($missed) {
        $again = @($missed)
        Build-Instead
        Wait-Steps @($again | ForEach-Object { New-Step $_.Name $_.Needs $_.Prog $_.ArgList $_.Cwd }) $batch.AtOnce -Gather
        $bad += $failed
      }
    }
    # what failed, once more, each by itself with nothing beside it
    if ($bad) {
      Wait-Steps @($bad | ForEach-Object { New-Step "$($_.Name)-again" $_.Needs $_.Prog $_.ArgList $_.Cwd }) 1 -Gather
      $still = @($failed | ForEach-Object { $_.Name -replace '-again$' })
      foreach ($s in $bad) { if ($s.Name -notin $still) { "UNRELIABLE: $($s.Name) failed, then passed by itself: $($s.Log)" } }
      if ($still) { Write-Output "merge-checks: FAIL at $($still -join ', ')"; exit 1 }
    }
  } finally { foreach ($f in $placed) { Remove-Item -LiteralPath $f -Force -ErrorAction SilentlyContinue } }
  if ($picks.Conformance.Count) {
    Step 'conformance' $guideExe $py (@('-I', "$tree\pegasus\tools\conformance.py", '--pegasus', $pegExe, '--guide', $guideExe) + @($picks.Conformance)) $tree
  }
  Write-Output ('merge-checks: PASS ({0:N0}s; what covers the change since {1})' -f ((Get-Date) - $t0).TotalSeconds, $Since)
  exit 0
}
Write-Output ('merge-checks: PASS ({0:N0}s; builds and both --checks; -Full runs everything)' -f ((Get-Date) - $t0).TotalSeconds)
exit 0
