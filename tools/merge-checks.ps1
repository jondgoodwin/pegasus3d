# Is this tree fit for master? (W369) One command for the merge checks: builds pegasus, the server and the account service with the
# given compiler, runs both --checks, and prints PASS or FAIL at the first failing step. A merge tests what it changed: the change's own
# tests are the ones its builder hands in, which the merge runs beside this. -Full adds the end-to-end scripts, the
# conformance run and the island browser's build and checks, for a run of everything.
# -Since runs only what covers the change since a git ref (the ref to the working tree, and the untracked files), as picked by
# tools\pick-checks.ps1: nothing for documents, the changed worlds opened off screen, the test scripts that cover the change, a
# changed program built and checked, a changed library's tests and the programs that use it, and the default check above for
# anything else.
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

# Run one step: a precondition (a file that must exist, or ''), the program and its arguments, the folder to run in.
# $Judge (given the log and the exit code, returns lines saying what is wrong) decides the step instead of the exit code.
function Step([string]$Name, [string]$Needs, [string]$Prog, [string[]]$ArgList, [string]$Cwd, [scriptblock]$Judge) {
  $script:n++
  $lim = if ($Name -match '^(build|test)-') { $buildMin } else { $limitMin }   # (a library's tests build it first)
  $log = Join-Path $LogDir ('{0:D2}-{1}.log' -f $script:n, $Name)
  $sw = [Diagnostics.Stopwatch]::StartNew()
  $rc = 1
  if ($Needs -and -not (Test-Path -LiteralPath $Needs -PathType Leaf)) {
    "FAIL: missing $Needs" | Set-Content $log; $rc = 1; $Judge = $null
  } else {
    $err = "$log.err"
    $p = Start-Process -FilePath $Prog -ArgumentList $ArgList -WorkingDirectory $Cwd -RedirectStandardOutput $log -RedirectStandardError $err -PassThru -WindowStyle Hidden
    $null = $p.Handle
    if ($p.WaitForExit($lim * 60000)) { $p.WaitForExit(); $rc = $p.ExitCode }
    else { & taskkill /T /F /PID $p.Id *> $null; $rc = 124; "TIMEOUT after $lim min, stopped pid $($p.Id) and its children" | Add-Content $log }
    if (Test-Path $err) { $e = Get-Content $err -Raw; if ($e) { "--- stderr ---`n$e" | Add-Content $log }; Remove-Item $err -Force }
    if ($null -eq $rc) { $rc = 1 }
  }
  Write-Output ('{0,-22} exit {1,-4} {2,6:N1}s  {3}' -f $Name, $rc, $sw.Elapsed.TotalSeconds, $log)
  $wrong = @(if ($Judge) { & $Judge $log $rc } elseif ($rc -ne 0) { "exit $rc" })
  if ($wrong) { if ($Judge) { $wrong | ForEach-Object { "  $_" } }; Write-Output "merge-checks: FAIL at $Name"; exit 1 }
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

# 0. the changed libraries' own tests (test.ps1 where one has it)
foreach ($l in @(if ($picks) { $picks.Libs })) {
  $f = "$tree\$l\test.ps1"
  if (Test-Path -LiteralPath $f) { Step "test-$l" $f $pwsh @('-NoProfile', '-File', "`"$f`"") "$tree\$l" }
  else { Step "test-$l" $congo $py @($congo, 'test', '--release') "$tree\$l" }
}
# 1. builds (the build scripts' own settings; congo's exit code is the step's; no hub refresh). An up-to-date program is only checked.
$checks = if ($picks) { $picks.Checks } else { 'pegasus', 'server' }
$build = if ($picks) { $picks.Build } else { 'pegasus', 'server', 'accountservice' }
if ('pegasus' -in $build) {
  Step 'build-pegasus' $congo $py @($congo, 'build', '--release') "$tree\pegasus"
  if (Test-Path $xrLoader) { Copy-Item $xrLoader "$tree\pegasus\build\release\" -Force }   # beside the exe, as pegasus\build.ps1 does
}
if ('server' -in $build) {
  Step 'build-server' $congo $py @($congo, 'build', '--release') "$tree\pegasusserver"
  if (Test-Path $srvExe) { Copy-Item $srvExe "$tree\pegasusserver\build\release\pegasus-server.exe" -Force }
}
if ($Full -or 'browser' -in $build) { Step 'build-browser' $congo $py @($congo, 'build', '--release') "$tree\browser" }
# (checkhashes.py checks this tree's own guide browser, so it is built even when GUIDE_EXE names another for conformance)
if (($Full -or 'guide' -in $build) -and (-not $env:GUIDE_EXE -or ($picks -and $picks.Tests.Contains('tools/checkhashes.py')))) {
  # its two C shims are built by hand (cef\build-shim.ps1, shim\build-shim.ps1) and not kept in git: a fresh worktree takes the main checkout's
  foreach ($d in 'cef\bin', 'shim\out') {
    if (-not (Test-Path "$tree\guidebrowser\$d\*.lib")) { New-Item -ItemType Directory -Force "$tree\guidebrowser\$d" | Out-Null; Copy-Item "C:\src\pegasus3d\guidebrowser\$d\*shim.*" "$tree\guidebrowser\$d\" }
  }
  Step 'build-guide' $congo $py @($congo, 'build', '--release') "$tree\guidebrowser"
}
if ('accountservice' -in $build) { Step 'build-accountservice' $congo $py @($congo, 'build') "$tree\accountservice" }     # debug: signin-test starts build\debug\accountservice.exe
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
# 3. the end-to-end scripts, then the guide worlds
foreach ($t in 'gallery-test', 'chess-test', 'store-test', 'gallery-store-test', 'signin-test', 'xrsim-test', 'marker-test', 'pickmove-test', 'xrhands-test', 'watch-test') {
  Step $t "$tree\pegasus\tools\$t.ps1" $pwsh @('-NoProfile', '-File', "$tree\pegasus\tools\$t.ps1") $tree
}
Step 'conformance' $guideExe $py @('-I', "$tree\pegasus\tools\conformance.py", '--pegasus', $pegExe, '--guide', $guideExe) $tree
# 4. last: the island browser's own checks
& $browserChecks
Write-Output ('merge-checks: PASS ({0:N0}s)' -f ((Get-Date) - $t0).TotalSeconds)
exit 0
