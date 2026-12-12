# The door's mails against a fake SMTP relay (W396 round 2): a registration notice is marked sent only after SMTP accepts it.
#  1. the relay refuses "New registration" mails: the notice stays pending, one log line per failure, nothing accepted;
#  2. the relay then works: the same notice is mailed (exactly one) on a later pump, and not again;
#  3. with a https public URL the owner's admin cookie is Secure (approved-live-test.ps1 checks that with http it is not).
# usage: door-mail-test.ps1        (build first: accountservice, debug)
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$root = Split-Path -Parent $here
$exe = Join-Path $here "build\debug\accountservice.exe"
if (-not (Test-Path -LiteralPath $exe)) { Write-Output "FAIL: no $exe (build accountservice first)"; exit 1 }
$env:PATH = "$env:PATH;C:\libs\SDL3-3.4.16\lib\x64;C:\src\cone\deps\openssl"
$out = Join-Path $root "build\run-door-mail"
New-Item -ItemType Directory -Force $out | Out-Null
Remove-Item "$out\*" -Recurse -Force -ErrorAction SilentlyContinue
$script:failed = 0
function Check($what, $ok) { if ($ok) { Write-Output "ok   $what" } else { Write-Output "FAIL $what"; $script:failed++ } }
function Call($method, $path, $obj, $token) {
  $h = @{}; if ($token) { $h["Authorization"] = "Bearer $token" }
  $a = @{ Uri = "$url$path"; Method = $method; Headers = $h; UseBasicParsing = $true }
  if ($method -eq "POST") { $a["Body"] = ($obj | ConvertTo-Json -Compress); $a["ContentType"] = "application/json" }
  try { $r = Invoke-WebRequest @a; $c = $r.Content; if ($c -is [byte[]]) { $c = [Text.Encoding]::UTF8.GetString($c) }; $j = $null; try { $j = $c | ConvertFrom-Json } catch {}; @{ code = [int]$r.StatusCode; json = $j; headers = $r.Headers } }
  catch { $resp = $_.Exception.Response; @{ code = $(if ($resp) { [int]$resp.StatusCode } else { 0 }); json = $null; headers = @{} } }
}
# the sign-in code is in the mail the relay got: the last mail that is not a door mail and has six digits
function SignIn($email) {
  $seen = @(Get-Content "$out\relay.txt" -ErrorAction SilentlyContinue).Count
  $null = Call "POST" "/code" @{ email = $email } $null
  $deadline = (Get-Date).AddSeconds(15); $code = $null
  while ((Get-Date) -lt $deadline -and -not $code) {
    $lines = @(Get-Content "$out\relay.txt" -ErrorAction SilentlyContinue)
    if ($lines.Count -gt $seen) { $m = [regex]::Match($lines[-1], '\b(\d{6})\b'); if ($m.Success) { $code = $m.Groups[1].Value } }
    if (-not $code) { Start-Sleep -Milliseconds 300 }
  }
  (Call "POST" "/verify" @{ email = $email; code = $code } $null).json
}
function Registrations { @(Get-Content "$out\relay.txt" -ErrorAction SilentlyContinue | Where-Object { $_ -like "New registration: newbie@door.test*" }).Count }
function Failures { @(Select-String -Path "$out\account.log" -Pattern "a door mail failed" -ErrorAction SilentlyContinue).Count }
$owner = "boss@door.test"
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
Set-Content "$out\mode.txt" "fail"
$relay = Start-Process -FilePath "python" -ArgumentList @("-u", "-I", "$here\tools\fake-smtp.py", "0", "$out\mode.txt", "$out\relay.txt") -RedirectStandardOutput "$out\relay.out" -RedirectStandardError "$out\relay.err" -PassThru -WindowStyle Hidden
$p = $null
try {
  $sport = Bound-Port $relay "$out\relay.out" 'fake-smtp: listening on 127\.0\.0\.1:(\d+)'
  if ($sport -eq 0) { Write-Output "FAIL: the fake relay did not start"; exit 1 }
  Set-Content "$out\smtp.env" "SMTP_HOST=127.0.0.1`nSMTP_PORT=$sport`nSMTP_USER=u`nSMTP_PASS=p`nSMTP_FROM=door@door.test"
  $p = Start-Process -FilePath $exe -ArgumentList @("0", "$out\accounts.db", "--approved-only", "--owner", $owner, "--smtp", "$out\smtp.env", "--smtp-plain-for-test", "127.0.0.1", "--public-url", "https://door.test") -WorkingDirectory $here -RedirectStandardOutput "$out\account.log" -RedirectStandardError "$out\account.err" -PassThru -WindowStyle Hidden
  $aport = Bound-Port $p "$out\account.log" 'listening on 127\.0\.0\.1:(\d+)'
  if ($aport -eq 0) { Write-Output "FAIL: the account service did not start"; exit 1 }
  $url = "http://127.0.0.1:$aport"
  $end = (Get-Date).AddSeconds(20)
  while ((Get-Date) -lt $end) { try { $null = Invoke-WebRequest -Uri "$url/activate" -UseBasicParsing; break } catch { Start-Sleep -Milliseconds 300 } }
  $o = SignIn $owner
  Check "the owner signs in (codes reach the fake relay)" ([bool]$o.access)
  $ck = Call "POST" "/admin/session" $null $o.access
  Check "with a https public URL the admin cookie is Secure" ($ck.code -eq 200 -and ($ck.headers["Set-Cookie"] -match "pgadmin=.*HttpOnly.*SameSite=Strict.*Secure"))
  $n = SignIn "newbie@door.test"
  Check "a new address registers" ([bool]$n.access)
  $deadline = (Get-Date).AddSeconds(15)
  while ((Get-Date) -lt $deadline -and (Failures) -lt 1) { Start-Sleep -Milliseconds 300 }
  Check "the refused notice logs a failure" ((Failures) -ge 1)
  Check "the relay accepted no registration mail" ((Registrations) -eq 0)
  Set-Content "$out\mode.txt" "ok"
  $deadline = (Get-Date).AddSeconds(60)
  while ((Get-Date) -lt $deadline -and (Registrations) -lt 1) { Start-Sleep -Milliseconds 500 }
  Check "once the relay works the same notice is sent" ((Registrations) -eq 1)
  Start-Sleep -Seconds 45
  Check "and it is sent exactly once" ((Registrations) -eq 1)
} finally {
  if ($p -and -not $p.HasExited) { Stop-Process -Id $p.Id -Force }
  if ($relay -and -not $relay.HasExited) { Stop-Process -Id $relay.Id -Force }
}
if ($script:failed -eq 0) { Write-Output "DOOR MAIL TEST PASSED" } else { Write-Output "DOOR MAIL TEST FAILED ($($script:failed))"; exit 1 }
