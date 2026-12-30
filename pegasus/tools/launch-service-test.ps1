# Covers: pegasus/src/launch.cone, accountservice/src/accountservice.cone, pegasus/tools/fixtures/portala.ddd, pegasus/tools/worldserve.py
# Launch-file `service` directive test (W406): pegasus --launch with a file server, a server and a `service` line that runs the
# account service on 127.0.0.1:18480. Cases:
#   A  the service answers GET / while pegasus runs, and none of ours is left after pegasus ends (--steps)
#   B  the same, with pegasus killed: none left
#   C  an account service already on the port: no second one is started, the first is left running (the test stops it)
# Build first: pegasus (release), pegasusserver (release), accountservice (debug). Needs the OpenSSL of Git for Windows and python.
param([int]$Port = 18480)
$pg = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$root = Split-Path -Parent $pg
. (Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'testenv.ps1')   # W408: the test window stays off the screen
$exe = Join-Path $pg "build\release\pegasus.exe"
$srv = Join-Path $root "pegasusserver\build\release\pegasusserver.exe"
$acc = Join-Path $root "accountservice\build\debug\accountservice.exe"
foreach ($f in @($exe, $srv, $acc)) { if (-not (Test-Path -LiteralPath $f -PathType Leaf)) { Write-Output "FAIL: no $f (build it)"; exit 1 } }
$env:PEGASUS_MESH_CACHE = Join-Path $env:TEMP "launch-service-cache-$PID"
$out = Join-Path $pg "build\run-launch-service"
New-Item -ItemType Directory -Force $out | Out-Null
Remove-Item "$out\*" -Recurse -Force -ErrorAction SilentlyContinue
$fail = 0
function Check($what, $ok) { if ($ok) { Write-Host "ok   $what" } else { Write-Host "FAIL $what"; $script:fail++ } }
function Get-Ours { @(Get-Process -Name accountservice -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $acc }) }
function Test-Answers { try { $null = Invoke-WebRequest -Uri "http://127.0.0.1:$Port/" -UseBasicParsing -TimeoutSec 2; $true } catch { [bool]$_.Exception.Response } }
if (Get-Ours) { Write-Output "FAIL: an accountservice of this build is already running; stop it first"; exit 1 }

$launch = "$out\test.launch"
$lines = @(
  "log $out\logs", "path C:\libs\SDL3-3.4.16\lib\x64",
  "certificate $out\certs `"C:\Program Files\Git\usr\bin\openssl.exe`"",
  "worlds $pg\tools\fixtures", "fileserver python -u $pg\tools\worldserve.py",
  "server $srv port=17788 world=portala.ddd host=localhost --loopback --dev-names --allow-guests",
  "service $acc port=$Port log=account $Port $out\accounts.db",
  "browser --no-audio --world https://127.0.0.1:@FILEPORT@/portala.ddd")
Set-Content $launch $lines

function Start-Pegasus($name) {
  Start-Process -FilePath $exe -ArgumentList @("--launch", $launch, "--steps", "300") -WorkingDirectory $pg -RedirectStandardOutput "$out\$name.log" -RedirectStandardError "$out\$name.err" -PassThru -WindowStyle Hidden
}
# Poll until the service answers, or pegasus ends, or 90 s
function Wait-Answer($p) {
  $until = (Get-Date).AddSeconds(90)
  while ((Get-Date) -lt $until) { if (Test-Answers) { return $true }; if ($p.HasExited) { return $false }; Start-Sleep -Milliseconds 200 }
  $false
}
function Wait-None { $until = (Get-Date).AddSeconds(15); while ((Get-Date) -lt $until -and (Get-Ours)) { Start-Sleep -Milliseconds 200 } }

# A
$p = Start-Pegasus "a"
$answered = Wait-Answer $p
Check "A: the service answered while pegasus ran" $answered
if (-not $p.WaitForExit(120000)) { Write-Host "TIMEOUT: pid $($p.Id)"; Stop-Process -Id $p.Id -Force }
Wait-None
Check "A: no accountservice left after pegasus ended" (-not (Get-Ours))
Check "A: pegasus said it started the service" ([bool](Select-String -Path "$out\a.log" -Pattern "account started, process" -Quiet))

# B
$p = Start-Pegasus "b"
$answered = Wait-Answer $p
Check "B: the service answered while pegasus ran" $answered
Stop-Process -Id $p.Id -Force
Wait-None
Check "B: no accountservice left after pegasus was killed" (-not (Get-Ours))
# a server the kill came too early to end (started, not yet in pegasus's job): only this pegasus's own, never another test's
Get-CimInstance Win32_Process -Filter "ParentProcessId=$($p.Id) AND Name='pegasusserver.exe'" | Where-Object { $_.ExecutablePath -eq $srv } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }

# C
$first = Start-Process -FilePath $acc -ArgumentList @("$Port", "$out\first.db") -PassThru -WindowStyle Hidden -RedirectStandardOutput "$out\first.log" -RedirectStandardError "$out\first.err"
$t = (Get-Date).AddSeconds(15); while ((Get-Date) -lt $t -and -not (Test-Answers)) { Start-Sleep -Milliseconds 200 }
Check "C: the first service answers" (Test-Answers)
$p = Start-Pegasus "c"
if (-not $p.WaitForExit(120000)) { Write-Host "TIMEOUT: pid $($p.Id)"; Stop-Process -Id $p.Id -Force }
Check "C: pegasus said the service was already running" ([bool](Select-String -Path "$out\c.log" -Pattern "service on port $Port already running; not started" -Quiet))
Check "C: no second service was started" ((Get-Ours).Count -eq 1)
Check "C: the first was left running" ((-not $first.HasExited) -and (Test-Answers))
Stop-Process -Id $first.Id -Force -ErrorAction SilentlyContinue
Wait-None
Check "C: stopped by the test" (-not (Get-Ours))

if ($fail -eq 0) { Write-Host "launch-service-test: all ok" } else { Write-Host "launch-service-test: $fail FAILED" }
exit $fail
