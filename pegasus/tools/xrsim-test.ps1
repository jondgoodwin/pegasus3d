# W433: the headset's sign-in driven with no headset (PEGASUS_XR_SIM, src\xrsim.cone). Scripted controller rays and trigger pulls reach
# Player's real headset path (chromeStep, sheetStep, xsPixel, the keyboard) in an away window, against a local account service and a
# server that takes guests: Menu, "Sign in", the register sheet (name and email typed on the keyboard with the beam, the date picked from
# the drop-downs with the stick), Continue, the code (typed on the keyboard), the signed-in toast.
# Covers: pegasus/src/xrpanel.cone, pegasus/src/xrscreens.cone, pegasus/src/xrsim.cone, pegasus/data/xrpanel.slang, pegasus/data/xrpanel.spv, pegasus/src/signin.cone, pegasus/src/sheet.cone, pegasus/src/playeractor.cone, accountservice/src/accountservice.cone, accounts/src/*.cone, pegasus/tools/fixtures/first.ddd
# Run from the pegasus folder:  pwsh -NoProfile -File tools\xrsim-test.ps1
# Cases: the sign-in, and the mutant xs-pixel-offset (xsPixel lands 40 px off) which must make the run FAIL.
# -Mutants adds that run, which the test must see. A merge does not run it: whoever changes this test runs it once with -Mutants and puts the
# log in their report.
param([switch]$Mutants)
$here = Split-Path -Parent $PSCommandPath
$pg = Split-Path -Parent $here
$root = Split-Path -Parent $pg
. (Join-Path $here 'testenv.ps1')
$exe = Join-Path $pg 'build\release\pegasus.exe'
$out = Join-Path $pg 'build\drive'
New-Item -ItemType Directory -Force $out | Out-Null
$fail = 0
function Check($what, $ok) { if ($ok) { Write-Host "ok   $what" } else { Write-Host "FAIL $what"; $script:fail++ } }
function Lines($log, $pat) { @(Select-String -Path $log -Pattern $pat | ForEach-Object { $_.Line }) }
$exeRoot = $root       # the server and the account service come from this checkout, else from the main one (a worktree builds only pegasus)
foreach ($need in 'pegasusserver\build\release\pegasusserver.exe', 'accountservice\build\debug\accountservice.exe') {
  if (-not (Test-Path -LiteralPath (Join-Path $root $need) -PathType Leaf)) { $exeRoot = 'C:\src\pegasus3d' }
}
$root = $exeRoot
foreach ($need in 'pegasusserver\build\release\pegasusserver.exe', 'accountservice\build\debug\accountservice.exe') {
  if (-not (Test-Path -LiteralPath (Join-Path $root $need) -PathType Leaf)) { Write-Output "FAIL: no exe: looked for $(Join-Path $root $need) (build it)"; exit 1 }
}
$script:procs = @()
function Start-P($st, $name, $file, $argv) {
  $p = Start-Process -FilePath $file -ArgumentList $argv -WorkingDirectory $pg -RedirectStandardOutput "$st\$name.log" -RedirectStandardError "$st\$name.err" -PassThru -WindowStyle Hidden
  $script:procs += $p; $p
}
function Start-Stack($tag) {
  $aport = Get-Random -Minimum 8500 -Maximum 8900
  $port = Get-Random -Minimum 47200 -Maximum 48900
  $st = Join-Path $out "xrsim-$tag"
  Remove-Item $st -Recurse -Force -ErrorAction SilentlyContinue
  New-Item -ItemType Directory -Force $st | Out-Null
  Set-Content "$st\first-party.txt" @('test-world')
  $null = Start-P $st 'account' (Join-Path $root 'accountservice\build\debug\accountservice.exe') @("$aport", "$st\accounts.db", '--first-party', "$st\first-party.txt")
  $url = "http://127.0.0.1:$aport"
  $end = (Get-Date).AddSeconds(60)
  do { Start-Sleep -Milliseconds 500; try { Invoke-WebRequest "$url/jwks.json" -OutFile "$st\jwks.json" -UseBasicParsing } catch {} } until ((Test-Path "$st\jwks.json") -or (Get-Date) -gt $end)
  $null = Start-P $st 'server' (Join-Path $root 'pegasusserver\build\release\pegasusserver.exe') @('--port', "$port", '--loopback', '--world', 'tools\fixtures\first.ddd', '--world-id', 'test-world', '--account-keys', "$st\jwks.json", '--allow-guests', '--steps', '9000')
  $end = (Get-Date).AddSeconds(60)
  while ((Get-Date) -lt $end -and -not ((Test-Path "$st\server.log") -and (Select-String -Path "$st\server.log" -Pattern 'Serving on UDP port' -Quiet))) { Start-Sleep -Milliseconds 200 }
  @{ st = $st; url = $url; port = $port }
}
# The script the headset's person is made to follow. `more` is the file the test writes once the account service has mailed the code.
function Write-Script($path, $moreFile) {
  Set-Content $path @(
    '# the headset sign-in: Menu, Sign in, name, email, date of birth, Continue, the code',
    'wait 3000', 'menu', 'expect menu',
    'aim menu You', 'pull', 'wait 500', 'aim menu Sign in', 'pull', 'wait 500', 'expect sheet register',
    'aim sheet name', 'pull', 'type Ada',
    'aim sheet email', 'pull', 'type ada@example.org',
    'aim sheet month', 'pull', 'expect dropdown open', 'scrollrow December down', 'aim row December', 'pull', 'expect dropdown shut',
    'aim sheet day', 'pull', 'scrollrow 10 down', 'aim row 10', 'pull',
    'aim sheet year', 'pull', 'scrollrow 1990 down', 'aim row 1990', 'pull',
    'expect dob 12 10 1990', 'expect name Ada', 'expect email ada@example.org',
    'aim sheet continue', 'pull', 'wait 3000', 'expect sheet code',
    "more $moreFile",
    'wait 4000', 'expect closed', 'say end')
}
function Run-Flow($tag, $mutant) {
  $stk = Start-Stack $tag
  $st = $stk.st
  $log = Join-Path $out "xrsim-$tag.log"
  $more = Join-Path $out "xrsim-$tag-more.txt"
  $sc = Join-Path $out "xrsim-$tag.txt"
  Remove-Item $more -ErrorAction SilentlyContinue
  Write-Script $sc $more
  if ($mutant) { $env:PEGASUS_MUTANT = $mutant }
  $env:PEGASUS_XR_SIM = $sc
  $env:PEGASUS_MESH_CACHE = Join-Path $env:TEMP "xrsim-cache-$PID"
  $p = Start-Process -NoNewWindow $exe -ArgumentList @('--no-audio', '--join', "127.0.0.1:$($stk.port)", '--world', 'tools\fixtures\first.ddd', '--world-id', 'test-world', '--account-url', $stk.url, '--signin-dir', "$st\dir") `
    -WorkingDirectory $pg -RedirectStandardOutput $log -RedirectStandardError "$log.err" -PassThru
  $script:procs += $p
  Remove-Item Env:PEGASUS_XR_SIM
  if ($mutant) { Remove-Item Env:PEGASUS_MUTANT }
  $end = (Get-Date).AddSeconds(100)
  $code = $null
  while ((Get-Date) -lt $end -and -not $p.HasExited -and -not $code) {
    $m = if (Test-Path "$st\account.log") { @(Select-String -Path "$st\account.log" -Pattern 'the code for ada@example.org is (\d{6})') } else { @() }
    if ($m.Count -gt 0) { $code = $m[$m.Count - 1].Matches[0].Groups[1].Value } else { Start-Sleep -Milliseconds 200 }
  }
  if ($code) { Set-Content $more @("type $code", 'aim key Enter', 'pull') }
  if (-not $p.WaitForExit(120000)) { Stop-Process -Id $p.Id -Force; Write-Host "TIMEOUT: $tag" }
  @{ log = $log; code = $code; exit = $p.ExitCode; ok = ((Select-String -Path $log -Pattern 'xrsim: done' -Quiet) -and -not (Select-String -Path $log -Pattern 'xrsim: FAIL' -Quiet) -and $p.ExitCode -eq 0) }
}
try {
  $r = Run-Flow 'main' $null
  Check 'headset sign-in: the script ran to its end with every step and expect ok' $r.ok
  Check 'headset sign-in: the register sheet reached the code screen (the service mailed a code)' ($null -ne $r.code)
  Check 'headset sign-in: the code typed on the keyboard signed in (the headset has no toast: the signer says so)' ((Lines $r.log 'signin: signed in as Ada').Count -ge 1)
  Check 'headset sign-in: no Vulkan validation error' (-not (Select-String -Path "$($r.log).err" -Pattern 'Vulkan error' -Quiet))
  # W678: Render steers the headset's sticks, so it must be told the choice, and that an open menu holds them
  Check 'walking: Render is told the way, free before the menu opens and held while it is open' (((Lines $r.log '^walking: way \d turning \d held 0').Count -ge 1) -and ((Lines $r.log '^walking: way \d turning \d held 1').Count -ge 1))
  if (-not $r.ok) { Get-Content $r.log | Select-String 'xrsim' | Select-Object -Last 12 | ForEach-Object { Write-Host "  $_" } }
  if ($Mutants) {
    $m = Run-Flow 'mutant' 'xs-pixel-offset'
    Check 'headset sign-in: with the xs-pixel-offset mutant the script FAILS' (-not $m.ok)
    $m = Run-Flow 'walk' 'walk-not-told'
    Check 'walking: with the walk-not-told mutant Render is told nothing' ((Lines $m.log '^walking: way').Count -eq 0)
  }
} catch { Write-Host "ERROR: $_"; $fail++ } finally {
  foreach ($q in $script:procs) { if (-not $q.HasExited) { Stop-Process -Id $q.Id -Force } }
}
if ($fail -gt 0) { Write-Host "$fail failed"; exit 1 }
Write-Host 'all ok'
