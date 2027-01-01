# Tests of tools\full-checks.ps1 (merge-checks.ps1 -Full) and of how merge-checks.ps1 -Since runs the picked scripts: a scratch tree holding these scripts, stub builds (a stand-in Cone tree
# whose congo.py puts one tiny program where each build would) and stub test scripts. Nothing of the real tree is built or run.
#   pwsh -NoProfile -File tools\full-checks-test.ps1      (needs the .NET Framework's csc.exe; exit 0 = every case does as it says)
$ErrorActionPreference = 'Stop'
$env:BROWSER_TURN = '1'   # its Pegasus is a stand-in, so no wait for memory (waitmemory.ps1)
$here = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$dir = (New-Item -ItemType Directory -Force (Join-Path $env:TEMP "full-checks-test-$PID")).FullName
$tree = "$dir\tree"; $cone = "$dir\cone"; $flags = "$dir\flags"
$script:bad = 0
function Write-File([string]$Path, [string]$Text) { New-Item -ItemType Directory -Force (Split-Path $Path) | Out-Null; Set-Content -LiteralPath $Path $Text }
function Invoke-Full([string[]]$A) {
  Remove-Item "$flags\ran.txt", "$flags\flaky" -ErrorAction SilentlyContinue
  $script:said = @(& (Get-Process -Id $PID).Path -NoProfile -File "$tree\tools\merge-checks.ps1" -Full @A 2>&1 | ForEach-Object { "$_" })
  $script:code = $LASTEXITCODE
  $script:ranScripts = @(if (Test-Path "$flags\ran.txt") { Get-Content "$flags\ran.txt" })
}
function Check([string]$Name, [bool]$Ok) {
  if ($Ok) { "ok    $Name" } else { "FAIL  $Name (exit $script:code)"; $script:said | Select-Object -Last 40 | ForEach-Object { "        $_" }; $script:bad++ }
}
function Get-Failed { @($script:said -match '^FAILED ' | ForEach-Object { ($_ -split ' ')[1] } | Sort-Object) -join ',' }
# appends a line to a file of the flags folder, waiting out another script that is writing it (they run together)
$note = 'function Note($f, $line) { foreach ($i in 1..100) { try { [IO.File]::AppendAllText("$env:FC_STUB\$f", "$line`n"); return } catch { Start-Sleep -Milliseconds 20 } } }'
# a stub test script: notes that it ran and where its LOCALAPPDATA was, then does $Body
function Write-Script([string]$Name, [string]$Body = 'exit 0', [string]$Head = '# a stub') {
  Write-File "$tree\$Name" "$Head`n$note`nNote 'ran.txt' `"`$([IO.Path]::GetFileNameWithoutExtension(`$PSCommandPath)) `$env:LOCALAPPDATA`"`n$Body"
}

$before = @{}
foreach ($k in 'CONE_ROOT', 'FC_STUB', 'GUIDE_EXE') { $before[$k] = [Environment]::GetEnvironmentVariable($k) }
try {
  New-Item -ItemType Directory -Force $flags | Out-Null
  $env:CONE_ROOT = $cone; $env:FC_STUB = $flags; $env:GUIDE_EXE = $null

  # the one program every stub build makes: it says a world opened cleanly, and ends 0, except when asked for a server's key,
  # where it ends 1 as the real server does after a driven run that nobody joined
  Write-File "$dir\stub.cs" 'class S { static int Main(string[] a) { System.Console.WriteLine(" 0 problems, 0 parts dropped"); System.Console.WriteLine("after the builds: 0 parts left out, 0 refusals"); if (System.Array.IndexOf(a, "--key-dir") < 0) return 0; System.Console.WriteLine("the server''s key"); return 1; } }'
  & "$env:windir\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /nologo "/out:$flags\stub.exe" "$dir\stub.cs" | Out-Null
  if (-not (Test-Path "$flags\stub.exe")) { 'FAIL csc.exe made no stub'; exit 1 }
  Write-File "$cone\tools\congo\congo.py" @'
import os, shutil, sys
package = os.path.basename(os.getcwd())
flags = os.environ['FC_STUB']
if os.path.exists(os.path.join(flags, 'fail-' + package)):
    print('stub: the build of ' + package + ' fails')
    sys.exit(1)
if sys.argv[1] == 'build':
    out = os.path.join('build', 'release' if '--release' in sys.argv else 'debug')
    os.makedirs(out, exist_ok=True)
    shutil.copy(os.path.join(flags, 'stub.exe'), os.path.join(out, package + '.exe'))
    if package == 'pegasus':
        open(os.path.join(flags, 'own-build'), 'w').close()
'@

  foreach ($f in 'merge-checks', 'full-checks', 'opened', 'coneenv', 'pick-checks', 'waitmemory') {
    New-Item -ItemType Directory -Force "$tree\tools" | Out-Null; Copy-Item "$here\tools\$f.ps1" "$tree\tools"
  }
  foreach ($p in 'pegasus', 'pegasusserver', 'accountservice', 'browser') { New-Item -ItemType Directory -Force "$tree\$p" | Out-Null }
  Write-File "$tree\guidebrowser\cef\bin\stubshim.lib" ''
  Write-File "$tree\guidebrowser\shim\out\stubshim.lib" ''
  Write-File "$tree\worldlint\test.ps1" 'exit 0'
  Write-File "$tree\somelib\test.ps1" 'exit 0'
  Write-File "$tree\pegasus\tools\conformance.py" 'print("stub conformance")'
  Write-File "$tree\pegasus\worlds\one.ddd" 'world one { }'
  Write-File "$tree\pegasus\worlds\figure.ddd" 'template figure { }'
  Write-Script 'pegasus\tools\good-test.ps1'
  Write-Script 'pegasus\tools\bad-test.ps1' 'exit 1'
  Write-Script 'pegasus\tools\byhand-test.ps1' 'exit 1' '# By hand: it asks a person'
  Write-Script 'pegasus\tools\quiet-test.ps1' 'exit 0' '# Alone: it measures'
  Write-Script 'tools\flaky-test.ps1' 'if (Test-Path "$env:FC_STUB\flaky") { exit 0 }; New-Item "$env:FC_STUB\flaky" | Out-Null; exit 1'

  # ---- everything passes but what is meant to
  Remove-Item "$tree\pegasus\tools\bad-test.ps1"
  Invoke-Full
  Check 'all good: PASS, exit 0, as many ran as were planned' ($code -eq 0 -and $said[-1] -eq 'merge-checks: PASS' -and ($said -match '^checks planned: (\d+), ran: \1, not run: 0$'))
  Check 'a template file among the worlds is neither opened nor linted' (-not ($said -match '^(open|lint)-figure '))
  Check 'a script marked By hand is left out, with its reason' (($said -match '^by hand, left out: pegasus\\tools\\byhand-test\.ps1: it asks a person$') -and -not ($ranScripts -match '^byhand-test '))
  Check 'a script that fails once and passes alone is shown, not failed' (($said -match '^PASSED ALONE flaky-test: failed in .*, passed in ') -and @($ranScripts -match '^flaky-test ').Count -eq 2)
  Check 'the scripts get a LOCALAPPDATA of the run''s own' ($ranScripts.Count -and @($ranScripts -match [regex]::Escape("$tree\build\merge-checks\appdata")).Count -eq $ranScripts.Count)

  # ---- a failing script, and a failed build
  Write-Script 'pegasus\tools\bad-test.ps1' 'exit 1'
  New-Item "$flags\fail-worldlint" | Out-Null
  Invoke-Full
  Remove-Item "$flags\fail-worldlint"
  Check 'a failing script is named with its command, and the rest still runs' ($code -eq 1 -and
    ($said -contains 'FAILED bad-test :: pwsh -NoProfile -File tools\merge-checks.ps1 -Full -Only bad-test') -and
    ($ranScripts -match '^good-test ') -and ($ranScripts -match '^quiet-test ') -and ($said -match '^open-one +exit 0 '))
  Check 'a failed build: what needs it is NOT RUN, without a FAILED line, and counted' (($said -contains 'NOT RUN lint-one: build-worldlint failed') -and
    ($said -contains 'NOT RUN test-worldlint: build-worldlint failed') -and (Get-Failed) -eq 'bad-test,build-worldlint' -and
    ($said -match '^checks planned: \d+, ran: \d+, not run: 2$') -and $said[-1] -eq 'merge-checks: FAIL (4 failed)')

  # ---- -Only
  Invoke-Full '-Only', 'good-test'
  Check '-Only runs that one check and the build it needs' ($code -eq 0 -and $said[-1] -eq 'merge-checks: PASS' -and
    ($said -contains 'checks planned: 2, ran: 2, not run: 0') -and ($said -match '^build-pegasus +exit 0 ') -and @($ranScripts).Count -eq 1 -and $ranScripts[0] -like 'good-test *')
  Invoke-Full '-Only', 'no-such'
  Check '-Only with a name nothing has fails' ($code -eq 1 -and $said[-1] -like 'merge-checks: FAIL*')

  # ---- an empty list
  Remove-Item "$tree\pegasus\worlds\one.ddd"
  Invoke-Full '-Only', 'good-test'
  Check 'a list that comes out empty fails' ($code -eq 1 -and (Get-Failed) -eq 'list-lint,list-world' -and $said[-1] -eq 'merge-checks: FAIL (2 failed)')

  # ---- -Since: the picked scripts, three at once, then the Alone ones one at a time. The hub is a scratch folder.
  $hub = "$dir\hub"
  Write-File "$tree\tools\merge-checks.ps1" ((Get-Content -Raw "$here\tools\merge-checks.ps1").Replace("'C:\src\pegasus-hub'", "'$hub'"))
  Write-File "$tree\pegasus\worlds\one.ddd" 'world one { }'
  Write-File "$tree\pegasus\tools\testenv.ps1" ''
  Write-File "$tree\.gitignore" "build/`nserverkey/"
  Remove-Item "$tree\pegasus\tools\bad-test.ps1", "$tree\pegasus\tools\good-test.ps1", "$tree\pegasus\tools\byhand-test.ps1"
  # each script notes how many are running as it starts; a, b and c end well only if all three are there together
  $mark = 'New-Item "$env:FC_STUB\run-$PID" | Out-Null; Note "at-once.txt" @(Get-ChildItem "$env:FC_STUB\run-*").Count'
  $unmark = 'Remove-Item "$env:FC_STUB\run-$PID"'
  $meet = $mark, 'New-Item -Force "$env:FC_STUB\seen-$([IO.Path]::GetFileNameWithoutExtension($PSCommandPath))" | Out-Null',
    '$end = (Get-Date).AddSeconds(30); while (@(Get-ChildItem "$env:FC_STUB\seen-*").Count -lt 3 -and (Get-Date) -lt $end) { Start-Sleep -Milliseconds 100 }',
    '$met = @(Get-ChildItem "$env:FC_STUB\seen-*").Count -ge 3; Start-Sleep 1', $unmark, 'if ($met) { exit 0 } else { exit 1 }' -join "`n"
  $quiet = $mark, '$n = @(Get-ChildItem "$env:FC_STUB\run-*").Count; Start-Sleep 2; $m = @(Get-ChildItem "$env:FC_STUB\run-*").Count', $unmark,
    'if ($n -ne 1 -or $m -ne 1) { exit 1 }' -join "`n"
  $three = 'a-test', 'b-test', 'c-test'
  $all = $three + 'd-test', 'quiet-test'
  foreach ($n in $three) { Write-Script "pegasus\tools\$n.ps1" $meet }
  Write-Script 'pegasus\tools\d-test.ps1' "$mark; Start-Sleep 1; $unmark"
  Write-Script 'pegasus\tools\quiet-test.ps1' $quiet '# Alone: it measures'
  Write-Script 'pegasus\tools\window-away-check.ps1'
  $git = { $null = & git -C $tree -c user.name=t -c user.email=t@example.invalid -c core.autocrlf=false @args 2>&1 }
  & $git init -q; & $git add -A; & $git commit -q -m base
  function Invoke-Since {
    Remove-Item "$flags\ran.txt", "$flags\run-*", "$flags\seen-*", "$flags\at-once.txt" -ErrorAction SilentlyContinue
    $script:said = @(& (Get-Process -Id $PID).Path -NoProfile -File "$tree\tools\merge-checks.ps1" -Since HEAD 2>&1 | ForEach-Object { "$_" })
    $script:code = $LASTEXITCODE
    $script:ranScripts = @(if (Test-Path "$flags\ran.txt") { Get-Content "$flags\ran.txt" })
  }
  foreach ($n in $all) { Add-Content "$tree\pegasus\tools\$n.ps1" '# changed' }
  Invoke-Since
  Check '-Since: three picked scripts run together, and never four' ($code -eq 0 -and $said[-1] -like 'merge-checks: PASS*' -and
    (@(Get-Content "$flags\at-once.txt" | ForEach-Object { [int]$_ }) | Measure-Object -Maximum).Maximum -eq 3)
  Check '-Since: an Alone script runs after the others, with none beside it' ($code -eq 0 -and $ranScripts.Count -eq 6 -and $ranScripts[-1] -like 'quiet-test *')

  Write-Script 'pegasus\tools\b-test.ps1' 'exit 1'
  Write-Script 'pegasus\tools\c-test.ps1' 'if (Test-Path "$env:FC_STUB\c-once") { exit 0 }; New-Item "$env:FC_STUB\c-once" | Out-Null; exit 1'
  Write-Script 'pegasus\tools\a-test.ps1' 'Start-Sleep 1'
  Invoke-Since
  Check '-Since: a failing script stops no other, runs once more, and is named' ($code -eq 1 -and $said[-1] -eq 'merge-checks: FAIL at b-test' -and
    ($said -match '^a-test +exit 0 ') -and ($said -match '^d-test +exit 0 ') -and @($ranScripts -match '^quiet-test ').Count -eq 1 -and @($ranScripts -match '^b-test ').Count -eq 2)
  Check '-Since: one that fails and then passes by itself is named unreliable' (@($ranScripts -match '^c-test ').Count -eq 2 -and ($said -match '^UNRELIABLE: c-test '))
  Write-Script 'pegasus\tools\b-test.ps1' 'exit 0'
  Remove-Item "$flags\c-once"
  Invoke-Since
  Check '-Since: and doesn''t fail the run' ($code -eq 0 -and $said[-1] -like 'merge-checks: PASS*' -and ($said -match '^UNRELIABLE: c-test '))

  # ---- -Since, world files only: what fails with the installed Pegasus is tried again with the tree's own build
  & $git checkout -q -- .
  New-Item -ItemType Directory -Force $hub | Out-Null; Copy-Item "$flags\stub.exe" "$hub\pegasus.exe"
  Remove-Item -Recurse -Force "$tree\pegasus\build" -ErrorAction SilentlyContinue
  Remove-Item "$flags\own-build" -ErrorAction SilentlyContinue
  $covers = '# Covers: pegasus/worlds/one.ddd'
  Write-Script 'pegasus\tools\u-test.ps1' 'if (Test-Path "$env:FC_STUB\own-build") { exit 0 }; exit 1   # pegasus.exe' $covers
  Write-Script 'pegasus\tools\v-test.ps1' 'exit 0   # pegasus.exe' "# Alone: it measures`n$covers"
  & $git add -A; & $git commit -q -m uses
  Add-Content "$tree\pegasus\worlds\one.ddd" '// changed'
  Invoke-Since
  Check '-Since, world files: a script that fails with the installed Pegasus passes with the tree''s own build' ($code -eq 0 -and
    ($said -match '^u-test failed with the installed Pegasus') -and ($said -match '^build-pegasus +exit 0 ') -and
    @($ranScripts -match '^u-test ').Count -eq 2 -and @($ranScripts -match '^v-test ').Count -eq 1)
} finally {
  foreach ($k in $before.Keys) { [Environment]::SetEnvironmentVariable($k, $before[$k]) }
  Remove-Item -Recurse -Force $dir -ErrorAction SilentlyContinue
}
if ($script:bad) { "full-checks-test: $($script:bad) FAILED"; exit 1 }
'full-checks-test: PASS'
exit 0
