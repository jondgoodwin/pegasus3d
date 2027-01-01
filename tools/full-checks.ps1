# merge-checks.ps1 -Full: everything there is to check, fit for a night with nobody there. Dot-sourced by merge-checks.ps1, whose
# step functions it uses; it ends the run.
# Every list is made from what is on the disk: the builds, each program's --checks, each library's tests, every *-test.ps1 and
# *-test.py of pegasus\tools and tools, tools\checkhashes.py, conformance, and every world opened and linted. A script is left out
# only by a line `# By hand: <reason>` in its first 15 lines. A script that measures time or needs the machine quiet says
# `# Alone: <reason>` there, and runs by itself after the others.
# A failure does not stop the run. Each prints `FAILED <name> :: <command>`; what needs a failed build prints NOT RUN. A test script
# that fails is run once more, alone. -Only <name> runs that one check, building first what it needs. -List prints the plan.
# Silent and unseen: SDL's audio is the dummy driver for every process, Pegasus's windows are kept away, crash dialogs are off, and
# what a check starts gets a LOCALAPPDATA of its own, so that the person's sign-in is never read or sent.
$command = 'pwsh -NoProfile -File tools\merge-checks.ps1 -Full'
$appData = Join-Path $LogDir 'appdata'
$personDir = Join-Path $LogDir 'person'

# The builds a script needs, read from its text (comments apart) and that of the helpers it uses. One too many costs time; one
# too few would let a script take another tree's program.
function Get-ScriptNeeds([IO.FileInfo]$File) {
  $text = @(Get-Content -LiteralPath $File.FullName) -notmatch '^\s*#' -join "`n"
  foreach ($helper in 'drive-lib.ps1', 'hub-refresh.ps1') {
    if ($text.Contains($helper) -and $File.Name -ne $helper) { $text += "`n" + (@(Get-Content -LiteralPath "$tree\pegasus\tools\$helper") -notmatch '^\s*#' -join "`n") }
  }
  $inPegasus = $File.Directory.FullName -eq "$tree\pegasus\tools"
  # (a script of tools\ may name programs in a scratch tree of stubs: only a built program's path counts there)
  $uses = { param($package, $exe) if ($inPegasus) { $text -match $exe } else { $text -match "(?<![\w-])$package\\build\\(release|debug)\\" } }
  if (($inPegasus -and $File.Extension -eq '.ps1') -or (& $uses 'pegasus' 'pegasus\.exe')) { 'build-pegasus' }
  if (& $uses 'pegasusserver' 'pegasusserver|pegasus-server\.exe') { 'build-server' }
  if (& $uses 'accountservice' 'accountservice') { 'build-accountservice' }
  if (& $uses 'worldlint' 'worldlint') { 'build-worldlint' }
  if (& $uses 'browser' '(?<![\w-])browser\.exe|(?<![\w-])browser\\build') { 'build-browser' }
  if ((& $uses 'guidebrowser' 'guidebrowser\.exe|guidebrowser\\build') -or $File.Name -eq 'checkhashes.py') { 'build-guide' }
}

$plan = [Collections.Generic.List[object]]::new()
function Add-Check([string]$Name, [string]$Kind, [string]$Prog, [string[]]$ArgList, [string]$Cwd, [string[]]$Needs = @(), [string]$File = '', [string]$World = '') {
  $plan.Add([pscustomobject]@{ Name = $Name; Kind = $Kind; Prog = $Prog; ArgList = $ArgList; Cwd = $Cwd; Needs = $Needs
      File = $(if ($File) { $File } elseif ($Kind -in 'build', 'library') { '' } else { $Prog }); World = $World; FirstLog = '' })
}

# ---- the plan
$congoBuild = { param($name, $package, [string[]]$more) Add-Check $name 'build' $py (@($congo, 'build') + $more) "$tree\$package" }
& $congoBuild 'build-pegasus' 'pegasus' @('--release')
& $congoBuild 'build-server' 'pegasusserver' @('--release')
& $congoBuild 'build-accountservice' 'accountservice' @()      # debug: signin-test starts build\debug\accountservice.exe
& $congoBuild 'build-worldlint' 'worldlint' @('--release')
& $congoBuild 'build-browser' 'browser' @('--release')
& $congoBuild 'build-guide' 'guidebrowser' @('--release')

Add-Check 'checks-pegasus' 'checks' $pegExe @('--checks', '--no-audio') "$tree\pegasus" @('build-pegasus')
Add-Check 'checks-server' 'checks' $srvExe @('--checks') "$tree\pegasusserver" @('build-server')
$brExe = "$tree\browser\build\release\browser.exe"
Add-Check 'checks-browser' 'checks' $brExe @('--checks') "$tree\browser" @('build-browser')

foreach ($d in @(Get-ChildItem -LiteralPath $tree -Directory | Sort-Object Name)) {
  if (-not (Test-PackageTests $tree $d.Name)) { continue }
  $f = "$($d.FullName)\test.ps1"
  $needs = @(); $more = @()
  # (worldlint's test builds it: after build-worldlint it is told not to, so that two builds never share a folder)
  if ($d.Name -eq 'worldlint') { $needs = @('build-worldlint'); $more = @('-NoBuild') }
  if (Test-Path -LiteralPath $f) { Add-Check "test-$($d.Name)" 'library' $pwsh (@('-NoProfile', '-File', "`"$f`"") + $more) $d.FullName $needs $f }
  else { Add-Check "test-$($d.Name)" 'library' $py @($congo, 'test', '--release') $d.FullName }
}

$leftOut = [Collections.Generic.List[string]]::new()
$scripts = @(foreach ($dir in 'pegasus\tools', 'tools') {
    Get-ChildItem -LiteralPath "$tree\$dir" -File -ErrorAction SilentlyContinue |
      Where-Object { $_.Name -match '-test\.(ps1|py)$' -or ($dir -eq 'tools' -and $_.Name -eq 'checkhashes.py') } | Sort-Object Name
  })
foreach ($f in $scripts) {
  $why = Get-Mark $f.FullName 'By hand'
  if ($why) { $leftOut.Add("$($f.FullName.Substring($tree.Length + 1)): $why"); continue }
  $name = $f.BaseName
  if (@($scripts | Where-Object BaseName -eq $name).Count -gt 1 -and $f.Extension -eq '.py') { $name += '-py' }
  $kind = if (Get-Mark $f.FullName 'Alone') { 'alone' } else { 'script' }
  if ($f.Extension -eq '.py') { $prog = $py; $a = @("`"$($f.FullName)`"") } else { $prog = $pwsh; $a = @('-NoProfile', '-File', "`"$($f.FullName)`"") }
  Add-Check $name $kind $prog $a $tree @(Get-ScriptNeeds $f) $f.FullName
}

Add-Check 'conformance' 'conformance' $py @('-I', "`"$tree\pegasus\tools\conformance.py`"", '--pegasus', "`"$pegExe`"", '--guide', "`"$guideExe`"") $tree @('build-pegasus', 'build-guide') $guideExe

# every world: under pegasus\worlds, what has a `world` block or stands where a world stands; of the marketplace, the try-it
# worlds. State files are not worlds, nor are template files (Pegasus refuses to open one; the worlds that import it open it).
$pg = "$tree\pegasus"
$worlds = @(
  Get-ChildItem -LiteralPath "$pg\worlds", "$pg\marketplace" -Filter *.ddd -Recurse -File -ErrorAction SilentlyContinue | ForEach-Object {
    $rel = $_.FullName.Substring($pg.Length + 1).Replace('\', '/')
    if ($rel -like '*.state.ddd') { return }
    if ($rel -like 'marketplace/*') { if ($rel -like '*/try/try.ddd') { $rel } }
    else {
      $text = [IO.File]::ReadAllText($_.FullName)
      if ($text -match '(?m)^\s*world\s+\w' -or ($rel -match '^worlds/[^/]+$' -and $text -notmatch '(?m)^template\s+\w')) { $rel }
    }
  } | Sort-Object)
$lintExe = "$tree\worldlint\build\release\worldlint.exe"
foreach ($w in $worlds) {
  $name = $w -replace '^worlds/|\.ddd$' -replace '[\\/]', '-'
  Add-Check "open-$name" 'world' $pegExe @('--world', $w, '--shot', "`"$(Join-Path $LogDir "open-$name.bmp")`"", '--no-audio') $pg @('build-pegasus') '' $w
}
foreach ($w in $worlds) {
  $name = $w -replace '^worlds/|\.ddd$' -replace '[\\/]', '-'
  Add-Check "lint-$name" 'lint' $lintExe @($w) $pg @('build-worldlint') '' $w
}

$failed = [Collections.Generic.List[string]]::new()
function Add-Failure([string]$Name, [string]$Only = $Name) {
  $failed.Add($Name)
  Write-Host "FAILED $Name :: $command$(if ($Only) { " -Only $Only" })"
}
# a list that comes out empty is a failure
foreach ($kind in @('build'), @('checks'), @('library'), @('script', 'alone'), @('conformance'), @('world'), @('lint')) {
  if (-not @($plan | Where-Object Kind -in $kind).Count) { Write-Host "no check of kind '$($kind[0])' was found"; Add-Failure "list-$($kind[0])" '' }
}
$twice = @($plan | Group-Object Name | Where-Object Count -gt 1 | ForEach-Object Name)
if ($twice) { Write-Host "two checks have one name: $($twice -join ', ')"; Add-Failure 'list-names' '' }

$run = @($plan)
if ($Only) {
  $want = @($plan | Where-Object Name -eq $Only)
  if (-not $want) { Write-Host "no check is called '$Only' (-List prints them)"; Add-Failure $Only }
  $names = [Collections.Generic.HashSet[string]]::new([string[]]@($want | ForEach-Object { $_.Name; $_.Needs }))
  $run = @($plan | Where-Object { $names.Contains($_.Name) })
}

if ($List) {
  foreach ($c in $run) { "{0,-40} {1,-11} {2}" -f $c.Name, $c.Kind, ($c.Needs -join ' ') }
  foreach ($l in $leftOut) { "by hand, left out: $l" }
  "planned: $($run.Count) checks; each runs alone with: $command -Only <name>"
  if ($failed.Count) { "merge-checks: FAIL ($($failed.Count) failed)"; return }
  $fullRc = 0; return
}
foreach ($l in $leftOut) { "by hand, left out: $l" }

# ---- the run
$env:SDL_AUDIODRIVER = 'dummy'; $env:SDL_AUDIO_DRIVER = 'dummy'   # (SDL3's name, and the one the audiodevice package gives)
$env:PEGASUS_TEST_WINDOW = 'away'
# congo's downloaded native libraries are under LOCALAPPDATA: a check that builds keeps using them, not a new download of its own
if (-not $env:CONGO_NATIVE_CACHE -and $env:LOCALAPPDATA) { $env:CONGO_NATIVE_CACHE = Join-Path $env:LOCALAPPDATA 'congo\native' }
Remove-Item Env:PEGASUS_MUTANT -ErrorAction SilentlyContinue
# no "stopped working" box, and no sound of one: inherited by everything started from here
Add-Type -Namespace FullChecks -Name Native -MemberDefinition '[DllImport("kernel32.dll")] public static extern uint SetErrorMode(uint mode);'
$null = [FullChecks.Native]::SetErrorMode(0x8003)
New-Item -ItemType Directory -Force $appData, $personDir | Out-Null

$broken = [Collections.Generic.HashSet[string]]::new()    # builds that failed
$retry = [Collections.Generic.List[object]]::new()
$started = @{}                                            # pid of a step -> when it started
$script:ran = 0; $script:notRun = 0; $script:flicker = 0

function Start-Check($c) {
  $s = New-Step $c.Name $c.File $c.Prog $c.ArgList $c.Cwd $null
  if ($c.Kind -ne 'build') {   # (a library's tests are checks too: none of them reads it)
    $vars = @{ LOCALAPPDATA = $appData; PEGASUS_BROWSER_FILE = $(if ($c.Kind -in 'script', 'alone') { $null } else { "$personDir\$($c.Name).txt" }) }
  } else { $vars = @{} }
  $before = @{}
  foreach ($k in $vars.Keys) { $before[$k] = [Environment]::GetEnvironmentVariable($k); [Environment]::SetEnvironmentVariable($k, $vars[$k]) }
  try { Start-Step $s }
  catch { "FAIL: could not start: $($_.Exception.Message)" | Set-Content $s.Log }
  finally { foreach ($k in $before.Keys) { [Environment]::SetEnvironmentVariable($k, $before[$k]) } }
  if (-not $s.Sw) { $s.Sw = [Diagnostics.Stopwatch]::StartNew() }
  if ($s.P) { $started[$s.P.Id] = Get-Date }
  $s
}

# what is wrong with an ended check (nothing: it passed)
function Get-Wrong($c, $s) {
  switch ($c.Kind) {
    'world' { if (-not $s.P) { "exit $($s.Rc)" } else { Test-Opened "$pg\$($c.World)" $s.Log $s.Rc } }
    'lint' {
      if (@(Get-Content -LiteralPath $s.Log) -match ':\d+:\d+: flicker: ') { $script:flicker++ }
      # 0 clean, 3 flicker only; 1 and 2 are mistakes, which a world broken on purpose may have
      $onPurpose = ((Get-Content -LiteralPath "$pg\$($c.World)" -TotalCount 10) -join "`n") -match 'Opens with:'
      if ($s.Rc -notin 0, 3 -and -not ($onPurpose -and $s.Rc -in 1, 2)) { "exit $($s.Rc)" }
    }
    default { if ($s.Rc -ne 0) { "exit $($s.Rc)" } }
  }
}

function Complete-Check($c, $s, [switch]$Again) {
  Complete-Step $s
  $wrong = @(Get-Wrong $c $s)
  if ($c.Kind -eq 'world') { Remove-Item -LiteralPath (Join-Path $LogDir "$($c.Name).bmp") -ErrorAction SilentlyContinue }
  if (-not $wrong) {
    if ($Again) { "PASSED ALONE $($c.Name): failed in $($c.FirstLog), passed in $($s.Log)" }
    if ($c.Name -eq 'build-pegasus') { Add-Loader }
    if ($c.Name -eq 'build-server' -and (Test-Path $srvExe)) { Copy-Item $srvExe "$tree\pegasusserver\build\release\pegasus-server.exe" -Force }
    return
  }
  $wrong | ForEach-Object { "  $_" }
  if ($c.Kind -in 'script', 'alone' -and -not $Again) { "  $($c.Name) failed: it runs once more, alone, after the others"; $c.FirstLog = $s.Log; $retry.Add($c); return }
  if ($Again) { "  logs: $($c.FirstLog) and $($s.Log)" }
  if ($c.Kind -eq 'build') { [void]$broken.Add($c.Name) }
  @(Get-Content -LiteralPath $s.Log -Tail 8 -ErrorAction SilentlyContinue) | ForEach-Object { "  | $_" }
  Add-Failure $c.Name
}

# Runs the checks in the order given, at most $AtOnce together, and goes on whatever fails
function Invoke-Checks([object[]]$Checks, [int]$AtOnce, [switch]$Again) {
  if (-not $Checks) { return }
  $waiting = [Collections.Generic.List[object]]::new($Checks); $running = [Collections.Generic.List[object]]::new()
  try {
    while ($waiting.Count -or $running.Count) {
      while ($waiting.Count -and $running.Count -lt $AtOnce) {
        $c = $waiting[0]; $waiting.RemoveAt(0)
        $need = @($c.Needs | Where-Object { $broken.Contains($_) })
        if ($need) { "NOT RUN $($c.Name): $($need -join ', ') failed"; $script:notRun++; continue }
        if (-not $Again) { $script:ran++ }
        $running.Add([pscustomobject]@{ Check = $c; Step = Start-Check $c })
      }
      foreach ($r in @($running)) {
        if (-not (Test-Ended $r.Step)) { continue }
        Complete-Check $r.Check $r.Step -Again:$Again
        $null = $running.Remove($r)
      }
      if ($running.Count) { Start-Sleep -Milliseconds 100 }
    }
  } finally { foreach ($r in $running) { if ($r.Step.P -and -not $r.Step.P.HasExited) { Stop-Step $r.Step } } }
}

function Invoke-Stage([string]$Stage, [scriptblock]$Body) {
  $sw = [Diagnostics.Stopwatch]::StartNew()
  . $Body
  "stage ${Stage}: $([int]$sw.Elapsed.TotalSeconds) s"
}

try {
  if ('build-guide' -in $run.Name) { Add-GuideShims }
  # builds and library tests together, half the cores; what needs a build (worldlint's test) after them
  Invoke-Stage 'builds and library tests' {
    $first = @($run | Where-Object { $_.Kind -in 'build', 'library' -and -not ($_.Kind -eq 'library' -and $_.Needs) })
    # when more than one builds at once, Pegasus's build, the longest, starts first
if ('build-pegasus' -in $first.Name) { Wait-PegasusMemory }   # waitmemory.ps1, loaded by merge-checks.ps1
    Invoke-Checks @(@($first | Where-Object Name -eq 'build-pegasus') + @($first | Where-Object Name -ne 'build-pegasus')) $buildsAtOnce
    Invoke-Checks @($run | Where-Object { $_.Kind -eq 'library' -and $_.Needs }) $buildsAtOnce
  }
  Invoke-Stage 'programs'' checks' { Invoke-Checks @($run | Where-Object Kind -eq 'checks') 1 }
  Invoke-Stage 'test scripts' {
    if (@($run | Where-Object Kind -eq 'script').Count -gt 1 -and -not $broken.Contains('build-server')) {
      $person = $env:LOCALAPPDATA; $env:LOCALAPPDATA = $appData
      try { New-ServerKeys } finally { $env:LOCALAPPDATA = $person }
    }
    Invoke-Checks @($run | Where-Object Kind -eq 'script') 3
  }
  Invoke-Stage 'test scripts that need the machine quiet' { Invoke-Checks @($run | Where-Object Kind -eq 'alone') 1 }
  Invoke-Stage 'failed scripts again, alone' { Invoke-Checks @($retry) 1 -Again }
  Invoke-Stage 'conformance' { Invoke-Checks @($run | Where-Object Kind -eq 'conformance') 1 }
  Invoke-Stage 'worlds opened' { Invoke-Checks @($run | Where-Object Kind -eq 'world') 3 }
  Invoke-Stage 'worlds linted' { Invoke-Checks @($run | Where-Object Kind -eq 'lint') $buildsAtOnce }
  if (@($run | Where-Object Kind -eq 'lint').Count) { "worlds with flicker (no failure): $($script:flicker)" }
} catch {
  Write-Host "the run broke off: $($_.Exception.Message) ($($_.InvocationInfo.PositionMessage))"
  Add-Failure 'the-run' ''
}

# ---- nothing left behind: what runs from this tree, or was started by a step, and is still there
$all = @(Get-CimInstance Win32_Process -ErrorAction SilentlyContinue | Sort-Object CreationDate)
$byId = @{}; foreach ($p in $all) { $byId[[int]$p.ProcessId] = $p }
$mine = [Collections.Generic.HashSet[int]]::new(); $up = $PID
while ($up -and $byId[[int]$up] -and $mine.Add([int]$up)) { $up = $byId[[int]$up].ParentProcessId }
$ours = @{}; foreach ($k in $started.Keys) { $ours[[int]$k] = $started[$k] }
$left = @(foreach ($p in $all) {
    $id = [int]$p.ProcessId
    if ($mine.Contains($id) -or $p.CreationDate -lt $t0) { continue }
    $child = $ours.ContainsKey([int]$p.ParentProcessId) -and $p.CreationDate -ge $ours[[int]$p.ParentProcessId].AddSeconds(-2)
    if ($child) { $ours[$id] = $p.CreationDate }
    $fromTree = "$($p.ExecutablePath)".StartsWith("$tree\", [StringComparison]::OrdinalIgnoreCase) -or "$($p.CommandLine)".IndexOf("$tree\", [StringComparison]::OrdinalIgnoreCase) -ge 0
    if ($child -or $fromTree) { [pscustomobject]@{ Id = $id; Name = $p.Name; Line = $p.CommandLine; Child = $child } }
  })
if ($left) {
  foreach ($p in $left) {
    Write-Host "  still running: $($p.Name) pid $($p.Id)$(if ($p.Child) { ' (started by this run: stopped)' }): $($p.Line)"
    if ($p.Child) { & taskkill /F /PID $p.Id *> $null }
  }
  Add-Failure 'left-running' ''
}

"checks planned: $($run.Count), ran: $($script:ran), not run: $($script:notRun)"
if ($script:ran + $script:notRun -ne $run.Count) { Add-Failure 'count' '' }
"took $([int]((Get-Date) - $t0).TotalSeconds) s; logs in $LogDir"
$total = $failed.Count + $script:notRun
if ($total -or -not $script:ran) { "merge-checks: FAIL ($total failed)"; return }
'merge-checks: PASS'
$fullRc = 0
