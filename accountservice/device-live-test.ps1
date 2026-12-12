# Live test of the device grant against the built account service (W393): a headset begins, the person signs in by emailed code, is shown
# the device's kind, address and time (/device/lookup), confirms, and the headset's poll gets tokens. Also: the page carries the warning,
# a device is shown only to someone signed in, the device code lives 300 s, a code answered once cannot be answered again.
# usage: device-live-test.ps1        (build first: accountservice, debug; needs sqlite3.lib at run time only through the build)
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$root = Split-Path -Parent $here
$exe = Join-Path $here "build\debug\accountservice.exe"
if (-not (Test-Path -LiteralPath $exe)) { Write-Output "FAIL: no $exe (build accountservice first)"; exit 1 }
$env:PATH = "$env:PATH;C:\libs\SDL3-3.4.16\lib\x64;C:\src\cone\deps\openssl"
$out = Join-Path $root "build\run-device-live"
New-Item -ItemType Directory -Force $out | Out-Null
Remove-Item "$out\*" -Recurse -Force -ErrorAction SilentlyContinue
$script:failed = 0
function Check($what, $ok) { if ($ok) { Write-Output "ok   $what" } else { Write-Output "FAIL $what"; $script:failed++ } }
function Post($path, $obj, $token) {
  $h = @{}; if ($token) { $h["Authorization"] = "Bearer $token" }
  # the service sends no content type on its JSON, so PowerShell hands the body back as bytes
  try { $r = Invoke-WebRequest -Uri "$url$path" -Method Post -Body ($obj | ConvertTo-Json -Compress) -ContentType "application/json" -Headers $h -UseBasicParsing; $c = $r.Content; if ($c -is [byte[]]) { $c = [Text.Encoding]::UTF8.GetString($c) }; @{ code = [int]$r.StatusCode; json = ($c | ConvertFrom-Json) } }
  catch { $resp = $_.Exception.Response; $t = ""; if ($resp) { $t = $_.ErrorDetails.Message }; $j = $null; try { $j = $t | ConvertFrom-Json } catch {}; @{ code = $(if ($resp) { [int]$resp.StatusCode } else { 0 }); json = $j } }
}
# The port a program bound (started with port 0), from its ready line (the regex's first group); 0 if it exits or says nothing in 60 s
function Bound-Port($proc, $file, $pattern) {
  $end = (Get-Date).AddSeconds(60)
  while ((Get-Date) -lt $end) {
    if (Test-Path $file) { $m = [regex]::Match([string](Get-Content $file -Raw), $pattern); if ($m.Success) { return [int]$m.Groups[1].Value } }
    if ($proc.HasExited) { return 0 }
    Start-Sleep -Milliseconds 100
  }
  0
}
$p = Start-Process -FilePath $exe -ArgumentList @("0", "$out\accounts.db") -WorkingDirectory $here -RedirectStandardOutput "$out\account.log" -RedirectStandardError "$out\account.err" -PassThru -WindowStyle Hidden
$aport = Bound-Port $p "$out\account.log" 'listening on 127\.0\.0\.1:(\d+)'
if ($aport -eq 0) { Write-Output "FAIL: the account service did not start"; exit 1 }
$url = "http://127.0.0.1:$aport"
try {
  $end = (Get-Date).AddSeconds(20)
  while ((Get-Date) -lt $end) { try { $null = Invoke-WebRequest -Uri "$url/activate" -UseBasicParsing; break } catch { Start-Sleep -Milliseconds 300 } }
  $page = (Invoke-WebRequest -Uri "$url/activate" -UseBasicParsing).Content
  Check "the page says to confirm only when holding the device" ($page.Contains("Only confirm if you are holding that device now"))
  Check "the page shows the device's kind, address and time" ($page.Contains("dkind") -and $page.Contains("dfrom") -and $page.Contains("dwhen"))
  # the headset begins, naming its kind; markup in it is cut away
  $d = Post "/device" @{ kind = "Quest 3 <script>" } $null
  Check "a headset begins a device grant" ($d.code -eq 200 -and $d.json.user_code.Length -eq 9)
  Check "its code lives 300 seconds" ($d.json.expires_in -eq 300)
  # a person signs in by emailed code (the service prints it on its console)
  $null = Post "/code" @{ email = "live@example.org" } $null
  $deadline = (Get-Date).AddSeconds(20); $code = $null
  while ((Get-Date) -lt $deadline -and -not $code) {
    $m = Select-String -Path "$out\account.log" -Pattern "the code for live@example.org is (\d{6})" -ErrorAction SilentlyContinue
    if ($m) { $code = $m.Matches[0].Groups[1].Value } else { Start-Sleep -Milliseconds 300 }
  }
  Check "a code was mailed" ([bool]$code)
  $v = Post "/verify" @{ email = "live@example.org"; code = $code } $null
  Check "the person signed in" ($v.code -eq 200 -and $v.json.access)
  $tok = $v.json.access
  $pr = Invoke-WebRequest -Uri "$url/profiles" -Headers @{ Authorization = "Bearer $tok" } -UseBasicParsing
  $pc = $pr.Content; if ($pc -is [byte[]]) { $pc = [Text.Encoding]::UTF8.GetString($pc) }
  $own = ($pc | ConvertFrom-Json).profiles[0].profile
  # shown before confirming
  $np = Post "/device/lookup" @{ user_code = $d.json.user_code } $null
  Check "a device is not shown without a sign-in" ($np.code -ge 400)
  $l = Post "/device/lookup" @{ user_code = $d.json.user_code } $tok
  Check "the signed-in person is shown the device's kind (cut to safe characters)" ($l.code -eq 200 -and $l.json.kind -eq "Quest 3 script")
  Check "and the address it asked from" ($l.json.from -eq "127.0.0.1")
  Check "and when it asked (within a minute of now)" ([math]::Abs($l.json.asked - [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()) -lt 60 -and $l.json.expires - $l.json.asked -eq 300)
  # the headset polls before the answer
  $pend = Post "/device/token" @{ device_code = $d.json.device_code } $null
  Check "before the answer the headset is told to wait" ($pend.code -eq 400 -and $pend.json.error -eq "authorization_pending")
  # confirm; the person has no profile code yet, so the own profile is allowed
  $ap = Post "/device/approve" @{ user_code = $d.json.user_code; profile = $own; lock = ""; approve = $true } $tok
  Check "the person confirms" ($ap.code -eq 200 -and $ap.json.approved -eq $true)
  Start-Sleep -Seconds 6
  $t = Post "/device/token" @{ device_code = $d.json.device_code } $null
  Check "the headset's poll gets tokens" ($t.code -eq 200 -and $t.json.access -and $t.json.refresh)
  $again = Post "/device/token" @{ device_code = $d.json.device_code } $null
  Check "and only once" ($again.code -eq 400 -and $again.json.error -eq "invalid_grant")
  $re = Post "/device/lookup" @{ user_code = $d.json.user_code } $tok
  Check "an answered code is shown no more" ($re.code -eq 400)
  $bad = Post "/device/lookup" @{ user_code = "BCDF-GHJK" } $tok
  Check "a wrong code shows nothing" ($bad.code -eq 400 -and $bad.json.error -like "*not known*")
} finally {
  if ($p -and -not $p.HasExited) { Stop-Process -Id $p.Id -Force }
}
if ($failed -eq 0) { Write-Output "DEVICE LIVE TEST PASSED"; exit 0 }
Write-Output "DEVICE LIVE TEST FAILED: $failed"; exit 1
