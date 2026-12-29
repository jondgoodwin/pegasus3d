# Tests of tools\full-checks.ps1 (merge-checks.ps1 -Full): a scratch tree holding these scripts, stub builds (a stand-in Cone tree
# whose congo.py puts one tiny program where each build would) and stub test scripts. Nothing of the real tree is built or run.
#   pwsh -NoProfile -File tools\full-checks-test.ps1      (needs the .NET Framework's csc.exe; exit 0 = every case does as it says)
$ErrorActionPreference = 'Stop'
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
# a stub test script: notes that it ran and where its LOCALAPPDATA was, then does $Body
function Write-Script([string]$Name, [string]$Body = 'exit 0', [string]$Head = '# a stub') {
  Write-File "$tree\$Name" "$Head`n`"`$([IO.Path]::GetFileNameWithoutExtension(`$PSCommandPath)) `$env:LOCALAPPDATA`" | Add-Content `"`$env:FC_STUB\ran.txt`"`n$Body"
}

$before = @{}
foreach ($k in 'CONE_ROOT', 'FC_STUB', 'GUIDE_EXE') { $before[$k] = [Environment]::GetEnvironmentVariable($k) }
try {
  New-Item -ItemType Directory -Force $flags | Out-Null
  $env:CONE_ROOT = $cone; $env:FC_STUB = $flags; $env:GUIDE_EXE = $null

  # the one program every stub build makes: it says a world opened cleanly, and ends 0
  Write-File "$dir\stub.cs" 'class S { static void Main() { System.Console.WriteLine(" 0 problems, 0 parts dropped"); System.Console.WriteLine("after the builds: 0 parts left out, 0 refusals"); } }'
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
'@

  foreach ($f in 'merge-checks', 'full-checks', 'opened', 'coneenv', 'pick-checks') {
    New-Item -ItemType Directory -Force "$tree\tools" | Out-Null; Copy-Item "$here\tools\$f.ps1" "$tree\tools"
  }
  foreach ($p in 'pegasus', 'pegasusserver', 'accountservice', 'browser') { New-Item -ItemType Directory -Force "$tree\$p" | Out-Null }
  Write-File "$tree\guidebrowser\cef\bin\stubshim.lib" ''
  Write-File "$tree\guidebrowser\shim\out\stubshim.lib" ''
  Write-File "$tree\worldlint\test.ps1" 'exit 0'
  Write-File "$tree\somelib\test.ps1" 'exit 0'
  Write-File "$tree\pegasus\tools\conformance.py" 'print("stub conformance")'
  Write-File "$tree\pegasus\worlds\one.ddd" 'world one { }'
  Write-Script 'pegasus\tools\good-test.ps1'
  Write-Script 'pegasus\tools\bad-test.ps1' 'exit 1'
  Write-Script 'pegasus\tools\byhand-test.ps1' 'exit 1' '# By hand: it asks a person'
  Write-Script 'pegasus\tools\quiet-test.ps1' 'exit 0' '# Alone: it measures'
  Write-Script 'tools\flaky-test.ps1' 'if (Test-Path "$env:FC_STUB\flaky") { exit 0 }; New-Item "$env:FC_STUB\flaky" | Out-Null; exit 1'

  # ---- everything passes but what is meant to
  Remove-Item "$tree\pegasus\tools\bad-test.ps1"
  Invoke-Full
  Check 'all good: PASS, exit 0, as many ran as were planned' ($code -eq 0 -and $said[-1] -eq 'merge-checks: PASS' -and ($said -match '^checks planned: (\d+), ran: \1, not run: 0$'))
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
} finally {
  foreach ($k in $before.Keys) { [Environment]::SetEnvironmentVariable($k, $before[$k]) }
  Remove-Item -Recurse -Force $dir -ErrorAction SilentlyContinue
}
if ($script:bad) { "full-checks-test: $($script:bad) FAILED"; exit 1 }
'full-checks-test: PASS'
exit 0
