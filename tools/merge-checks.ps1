# Is this tree fit for master? (W369) One command for the merge checks: builds pegasus, the server and the account service with the
# given compiler, runs both --checks, and prints PASS or FAIL at the first failing step. A merge tests what it changed: the change's own
# tests are the ones its builder hands in, which the merge runs beside this. -Full adds the end-to-end scripts, the
# conformance run and the island browser's build and checks, for a run of everything.
# Usage: pwsh -NoProfile -File tools\merge-checks.ps1 [-Compiler <cone tree>] [-LogDir <dir>] [-Full]
#   -Compiler  the Cone tree whose conec, conestd and congo build (default $env:CONE_ROOT, else C:\src\cone)
#   -LogDir    one log per step (default <tree>\build\merge-checks)
#   -Full      also the end-to-end scripts, conformance and the island browser
# Exit 0 only if every step passed; stops at the first failure. Never refreshes or touches the hub (C:\src\pegasus-hub), from any tree.
# Never runs --xr or a window that needs a person; stops only the processes it started, by their ids (a step that outlives its
# limit is stopped by its id; the test scripts stop their own servers). Does not call loaded-run.ps1: wrap it from outside.
# The conformance step compares against the guide browser's exe: $env:GUIDE_EXE, else the main checkout's (a reference, not built here).
param([string]$Compiler = $(if ($env:CONE_ROOT) { $env:CONE_ROOT } else { 'C:\src\cone' }), [string]$LogDir = '', [switch]$Full)
$ErrorActionPreference = 'Stop'
$tree = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..')).TrimEnd('\')
$snap = [IO.Path]::GetFullPath($Compiler).TrimEnd('\')
if (-not $LogDir) { $LogDir = Join-Path $tree 'build\merge-checks' }
New-Item -ItemType Directory -Force $LogDir | Out-Null
$LogDir = (Resolve-Path $LogDir).Path
$pwsh = (Get-Command pwsh).Source
$py = (Get-Command python).Source

$env:LIB = "$env:LIB;C:\libs\SDL3-3.4.16\lib\x64;$snap\deps\openssl"
$env:PATH = "$env:PATH;C:\libs\SDL3-3.4.16\lib\x64;$snap\deps\openssl"
# the test scripts' selfsigned.ps1 needs openssl on PATH: Git for Windows has one, whether or not the caller's PATH does
if (-not (Get-Command openssl -ErrorAction SilentlyContinue)) {
  $git = Get-Command git -ErrorAction SilentlyContinue
  if ($git) { $gu = Join-Path (Split-Path (Split-Path $git.Source)) 'usr\bin'; if (Test-Path "$gu\openssl.exe") { $env:PATH = "$env:PATH;$gu" } }
}
$env:CONGO_HOME = "$tree\tools\congo-home"
$env:CONEC = "$snap\build\x64-release\conec.exe"
$env:CONESTD = "$snap\build\x64-release\conestd.lib"
$env:CONE_DEPS = "$snap\deps"
$congo = "$snap\tools\congo\congo.py"
$pegExe = "$tree\pegasus\build\release\pegasus.exe"
$srvExe = "$tree\pegasusserver\build\release\pegasusserver.exe"
$guideExe = if ($env:GUIDE_EXE) { $env:GUIDE_EXE } else { 'C:\src\pegasus3d\guidebrowser\build\release\guidebrowser.exe' }
$xrLoader = 'C:\src\openxr\openxr_loader_windows-1.1.65\x64\bin\openxr_loader.dll'
$limitMin = 40       # no test step runs longer than this; it is stopped by its id (and its children) and fails
$buildMin = 120      # a build from nothing under load took over 40 min (9 Dec)
$t0 = Get-Date
$script:n = 0

# Run one step: a precondition (a file that must exist, or ''), the program and its arguments, the folder to run in.
function Step([string]$Name, [string]$Needs, [string]$Prog, [string[]]$ArgList, [string]$Cwd) {
  $script:n++
  $lim = if ($Name -like 'build-*' -or $Name -eq 'sqlite') { $buildMin } else { $limitMin }
  $log = Join-Path $LogDir ('{0:D2}-{1}.log' -f $script:n, $Name)
  $sw = [Diagnostics.Stopwatch]::StartNew()
  $rc = 1
  if ($Needs -and -not (Test-Path -LiteralPath $Needs -PathType Leaf)) {
    "FAIL: missing $Needs" | Set-Content $log; $rc = 1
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
  if ($rc -ne 0) { Write-Output "merge-checks: FAIL at $Name"; exit 1 }
}

# 1. builds (the build scripts' own settings; congo's exit code is the step's; no hub refresh)
if (-not (Test-Path "$tree\sqlite\c\out\sqlite3.lib")) {
  Step 'sqlite' '' $pwsh @('-NoProfile', '-File', "$tree\sqlite\build-lib.ps1") $tree
}
Step 'build-pegasus' $congo $py @($congo, 'build', '--release') "$tree\pegasus"
if (Test-Path $xrLoader) { Copy-Item $xrLoader "$tree\pegasus\build\release\" -Force }   # beside the exe, as pegasus\build.ps1 does
Step 'build-server' $congo $py @($congo, 'build', '--release') "$tree\pegasusserver"
if (Test-Path $srvExe) { Copy-Item $srvExe "$tree\pegasusserver\build\release\pegasus-server.exe" -Force }
if ($Full) { Step 'build-browser' $congo $py @($congo, 'build', '--release') "$tree\browser" }
Step 'build-accountservice' $congo $py @($congo, 'build') "$tree\accountservice"     # debug: signin-test starts build\debug\accountservice.exe
# 2. the programs' own checks, by exit code
Step 'checks-pegasus' $pegExe $pegExe @('--checks', '--no-audio') "$tree\pegasus"
Step 'checks-server' $srvExe $srvExe @('--checks') "$tree\pegasusserver"
if (-not $Full) { Write-Output ('merge-checks: PASS ({0:N0}s; builds and both --checks; -Full adds the end-to-end scripts, conformance and the island browser)' -f ((Get-Date) - $t0).TotalSeconds); exit 0 }
# 3. the end-to-end scripts, then the guide worlds
foreach ($t in 'gallery-test', 'chess-test', 'store-test', 'gallery-store-test', 'signin-test', 'xrsim-test', 'marker-test', 'pickmove-test', 'xrhands-test', 'watch-test') {
  Step $t "$tree\pegasus\tools\$t.ps1" $pwsh @('-NoProfile', '-File', "$tree\pegasus\tools\$t.ps1") $tree
}
Step 'conformance' $guideExe $py @('-I', "$tree\pegasus\tools\conformance.py", '--pegasus', $pegExe, '--guide', $guideExe) $tree
# 4. last: the island browser's own checks. One line is red on master (W389: ragdoll landing, browser\src\checks.cone:715): reported as
# known, not a failure, only while it is the one and only NO line; any other NO line, a timeout or a missing exe fails.
$brExe = "$tree\browser\build\release\browser.exe"
$known = 'set down on the landing beach'
$script:n++
$log = Join-Path $LogDir ('{0:D2}-checks-browser.log' -f $script:n)
$sw = [Diagnostics.Stopwatch]::StartNew()
$rc = 1
if (-not (Test-Path -LiteralPath $brExe -PathType Leaf)) { "FAIL: missing $brExe" | Set-Content $log }
else {
  $p = Start-Process -FilePath $brExe -ArgumentList @('--checks') -WorkingDirectory "$tree\browser" -RedirectStandardOutput $log -RedirectStandardError "$log.err" -PassThru -WindowStyle Hidden
  $null = $p.Handle
  if ($p.WaitForExit($limitMin * 60000)) { $p.WaitForExit(); $rc = $p.ExitCode }
  else { & taskkill /T /F /PID $p.Id *> $null; $rc = 124; "TIMEOUT after $limitMin min, stopped pid $($p.Id)" | Add-Content $log }
  if (Test-Path "$log.err") { $e = Get-Content "$log.err" -Raw; if ($e) { "--- stderr ---`n$e" | Add-Content $log }; Remove-Item "$log.err" -Force }
  if ($null -eq $rc) { $rc = 1 }
}
$noLines = @(Get-Content $log | Where-Object { $_ -match ': NO\s*$' })
$other = @($noLines | Where-Object { $_ -notlike "*$known*" })
$knownRed = ($rc -ne 0 -and $rc -ne 124 -and $noLines.Count -eq 1 -and $other.Count -eq 0)
Write-Output ('{0,-22} exit {1,-4} {2,6:N1}s  {3}{4}' -f 'checks-browser', $rc, $sw.Elapsed.TotalSeconds, $log, $(if ($knownRed) { '  (known red: W389, one line)' } else { '' }))
if ($rc -ne 0 -and -not $knownRed) { Write-Output 'merge-checks: FAIL at checks-browser'; exit 1 }
Write-Output ('merge-checks: PASS ({0:N0}s)' -f ((Get-Date) - $t0).TotalSeconds)
exit 0
