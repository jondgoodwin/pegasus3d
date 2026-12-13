# Live test of the closed door (W396) against the built account service started with --approved-only --owner: a new address registers and gets
# not_ready; the owner is mailed once (the dev mail sink is the service's console, as W303's); /admin/pending answers 404 to everyone but the
# owner; approving needs the page's token; after approval the statement is issued and the person is mailed once; sign out of the other devices;
# the approvals command. The owner's address here is a made-up one, never a real one.
# usage: approved-live-test.ps1        (build first: accountservice, debug)
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$root = Split-Path -Parent $here
$exe = Join-Path $here "build\debug\accountservice.exe"
if (-not (Test-Path -LiteralPath $exe)) { Write-Output "FAIL: no $exe (build accountservice first)"; exit 1 }
$env:PATH = "$env:PATH;C:\libs\SDL3-3.4.16\lib\x64;C:\src\cone\deps\openssl"
$out = Join-Path $root "build\run-approved-live"
New-Item -ItemType Directory -Force $out | Out-Null
Remove-Item "$out\*" -Recurse -Force -ErrorAction SilentlyContinue
$script:failed = 0
function Check($what, $ok) { if ($ok) { Write-Output "ok   $what" } else { Write-Output "FAIL $what"; $script:failed++ } }
function Call($method, $path, $obj, $token, $cookie) {
  $h = @{}; if ($token) { $h["Authorization"] = "Bearer $token" }; if ($cookie) { $h["Cookie"] = $cookie }
  $args = @{ Uri = "$url$path"; Method = $method; Headers = $h; UseBasicParsing = $true }
  if ($method -eq "POST") { $args["Body"] = ($obj | ConvertTo-Json -Compress); $args["ContentType"] = "application/json" }
  try { $r = Invoke-WebRequest @args; $c = $r.Content; if ($c -is [byte[]]) { $c = [Text.Encoding]::UTF8.GetString($c) }; $j = $null; try { $j = $c | ConvertFrom-Json } catch {}; @{ code = [int]$r.StatusCode; json = $j; text = $c; headers = $r.Headers } }
  catch { $resp = $_.Exception.Response; $t = ""; if ($resp) { $t = $_.ErrorDetails.Message }; $j = $null; try { $j = $t | ConvertFrom-Json } catch {}; @{ code = $(if ($resp) { [int]$resp.StatusCode } else { 0 }); json = $j; text = $t; headers = @{} } }
}
function SignIn($email) {
  $pat = "the code for $([regex]::Escape($email)) is (\d{6})"
  $before = @(Select-String -Path "$out\account.log" -Pattern $pat -ErrorAction SilentlyContinue).Count      # W436: the new code, not an earlier one
  $null = Call "POST" "/code" @{ email = $email } $null $null
  $deadline = (Get-Date).AddSeconds(20); $code = $null
  while ((Get-Date) -lt $deadline -and -not $code) {
    $all = @(Select-String -Path "$out\account.log" -Pattern $pat -ErrorAction SilentlyContinue)
    if ($all.Count -gt $before) { $code = $all[-1].Matches[0].Groups[1].Value } else { Start-Sleep -Milliseconds 300 }
  }
  (Call "POST" "/verify" @{ email = $email; code = $code } $null $null).json
}
function MailCount($pattern) { @(Select-String -Path "$out\account.log" -Pattern $pattern -ErrorAction SilentlyContinue).Count }
# polls up to 10 s for the mail, then the count is what is there: the caller requires exactly one
function WaitMail($pattern) { $end = (Get-Date).AddSeconds(10); while ((Get-Date) -lt $end -and (MailCount $pattern) -lt 1) { Start-Sleep -Milliseconds 200 }; MailCount $pattern }
$owner = "boss@door.test"
# The port a program bound (started with port 0), from its ready line (the regex's first group); 0 if it exits or says nothing in 60 s
function Bound-Port($proc, $file, $pattern) {
  $end = (Get-Date).AddSeconds(60)
  while ((Get-Date) -lt $end) {
    if (Test-Path $file) { $m = [regex]::Match("$(Get-Content $file -Raw)", $pattern); if ($m.Success) { return [int]$m.Groups[1].Value } }
    if ($proc.HasExited) { return 0 }
    Start-Sleep -Milliseconds 100
  }
  0
}
$db = "$out\accounts.db"
$p = Start-Process -FilePath $exe -ArgumentList @("0", $db, "--approved-only", "--owner", $owner) -WorkingDirectory $here -RedirectStandardOutput "$out\account.log" -RedirectStandardError "$out\account.err" -PassThru -WindowStyle Hidden
$aport = Bound-Port $p "$out\account.log" 'listening on 127\.0\.0\.1:(\d+)'
if ($aport -eq 0) { Write-Output "FAIL: the account service did not start"; exit 1 }
$url = "http://127.0.0.1:$aport"
try {
  $end = (Get-Date).AddSeconds(20)
  while ((Get-Date) -lt $end) { try { $null = Invoke-WebRequest -Uri "$url/activate" -UseBasicParsing; break } catch { Start-Sleep -Milliseconds 300 } }
  $o = SignIn $owner
  $st = Call "POST" "/statement" @{ world = "w1"; nonce = "n" } $o.access $null
  Check "the owner's own account gets a statement" ($st.code -eq 200 -and $st.json.statement)
  $n = SignIn "newbie@door.test"
  Check "a new address registers (a session)" ([bool]$n.access)
  $ns = Call "POST" "/statement" @{ world = "w1"; nonce = "n" } $n.access $null
  Check "its statement is refused 403 not_ready" ($ns.code -eq 403 -and $ns.json.error -eq "not_ready")
  Check "the owner got exactly one mail for it" ((WaitMail "door mail to $([regex]::Escape($owner)): New registration: newbie@door.test") -eq 1)
  # the owner's page
  Check "no session: /admin/pending is 404" ((Call "GET" "/admin/pending" $null $null $null).code -eq 404)
  Check "another account's session: 404" ((Call "GET" "/admin/pending" $null $n.access $null).code -eq 404)
  $pg = Call "GET" "/admin/pending" $null $o.access $null
  Check "the owner's session lists the address" ($pg.code -eq 200 -and $pg.text.Contains("newbie@door.test"))
  $csrf = [regex]::Match($pg.text, "data-csrf='([^']+)'").Groups[1].Value
  Check "the page carries a token" ($csrf.Length -gt 20)
  Check "a link in a mail cannot approve: GET /admin/approve is 404" ((Call "GET" "/admin/approve?email=newbie@door.test" $null $o.access $null).code -eq 404)
  Check "approving by another account is 404" ((Call "POST" "/admin/approve" @{ email = "newbie@door.test"; csrf = $csrf } $n.access $null).code -eq 404)
  Check "approving without the token is refused" ((Call "POST" "/admin/approve" @{ email = "newbie@door.test" } $o.access $null).code -eq 403)
  Check "still not ready" ((Call "POST" "/statement" @{ world = "w1"; nonce = "n" } $n.access $null).code -eq 403)
  $ck = Call "POST" "/admin/session" $null $o.access $null
  Check "the owner's sign-in page gets a session cookie" ($ck.code -eq 200 -and ($ck.headers["Set-Cookie"] -match "pgadmin=.*HttpOnly.*SameSite=Strict"))
  Check "with a http public URL the cookie is not marked Secure (door-mail-test.ps1 checks https)" (-not ($ck.headers["Set-Cookie"] -match "Secure"))
  Check "another account gets no cookie" ((Call "POST" "/admin/session" $null $n.access $null).code -eq 404)
  $ap = Call "POST" "/admin/approve" @{ email = "newbie@door.test"; csrf = $csrf } $null "pgadmin=$($o.access)"
  Check "approving with the token (by the cookie session) works" ($ap.code -eq 200 -and $ap.json.changed -eq $true)
  $ns2 = Call "POST" "/statement" @{ world = "w1"; nonce = "n" } $n.access $null
  Check "after it the statement is issued" ($ns2.code -eq 200 -and $ns2.json.statement)
  Check "the person was mailed once" ((WaitMail "door mail to newbie@door.test: You can come in now") -eq 1)
  # sign out my other devices: owner on two devices
  $a = SignIn $owner; $b = SignIn $owner
  Check "signing out the others needs a session" ((Call "POST" "/signout-others" @{ refresh = $a.refresh } "bad.token" $null).code -ge 400)
  Check "A signs out the other devices" ((Call "POST" "/signout-others" @{ refresh = $a.refresh } $a.access $null).code -eq 200)
  Check "B's refresh is refused" ((Call "POST" "/refresh" @{ refresh = $b.refresh } $null $null).code -eq 401)
  $a2 = Call "POST" "/refresh" @{ refresh = $a.refresh } $null $null
  Check "A's still works" ($a2.code -eq 200)
  # W436: sign out this device: its refresh token is ended, the other device's is not
  $c = SignIn "device@door.test"      # another address: the owner's three codes a minute are used up above
  Check "signing out an unknown token is 401" ((Call "POST" "/signout" @{ refresh = "nonsense" } $null $null).code -eq 401)
  Check "a device signs out" ((Call "POST" "/signout" @{ refresh = $c.refresh } $null $null).code -eq 200)
  Check "its refresh is then refused" ((Call "POST" "/refresh" @{ refresh = $c.refresh } $null $null).code -eq 401)
  Check "A's rotated token still works after C signed out" ((Call "POST" "/refresh" @{ refresh = $a2.json.refresh } $null $null).code -eq 200)
  # the command, run beside the service
  $list = & $exe approvals list $db
  Check "the command lists the accounts" (($list -join "`n") -match "approved\s+\S+\s+newbie@door.test")
  $r = & $exe approvals refuse newbie@door.test $db
  Check "the command refuses an account" ($r -match "done")
  Check "and its next statement fails" ((Call "POST" "/statement" @{ world = "w1"; nonce = "n" } (Call "POST" "/refresh" @{ refresh = $n.refresh } $null $null).json.access $null).code -eq 403)
} finally {
  if ($p -and -not $p.HasExited) { Stop-Process -Id $p.Id -Force }
}
if ($script:failed -eq 0) { Write-Output "APPROVED LIVE TEST PASSED" } else { Write-Output "APPROVED LIVE TEST FAILED ($($script:failed))"; exit 1 }
