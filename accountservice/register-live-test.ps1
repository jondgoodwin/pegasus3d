# Live test of registering in one step (W421) against the built account service: /code takes a name and a date of birth, answers the
# same for an existing and a new address, /verify makes the account from them, /profiles shows the band and never the date, bad dates are
# 400 {"error":"birth"}, an old-style registration (no name, no birth) still works, and with --approved-only the new account is not_ready.
# usage: register-live-test.ps1        (build first: accountservice, debug)
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$root = Split-Path -Parent $here
$exe = Join-Path $here "build\debug\accountservice.exe"
if (-not (Test-Path -LiteralPath $exe)) { Write-Output "FAIL: no $exe (build accountservice first)"; exit 1 }
$env:PATH = "$env:PATH;C:\libs\SDL3-3.4.16\lib\x64;C:\src\cone\deps\openssl"
$out = Join-Path $root "build\run-register-live"
New-Item -ItemType Directory -Force $out | Out-Null
Remove-Item "$out\*" -Recurse -Force -ErrorAction SilentlyContinue
$script:failed = 0
function Check($what, $ok) { if ($ok) { Write-Output "ok   $what" } else { Write-Output "FAIL $what"; $script:failed++ } }
function Call($method, $path, $obj, $token) {
  $h = @{}; if ($token) { $h["Authorization"] = "Bearer $token" }
  $a = @{ Uri = "$url$path"; Method = $method; Headers = $h; UseBasicParsing = $true }
  if ($method -eq "POST") { $a["Body"] = ($obj | ConvertTo-Json -Compress); $a["ContentType"] = "application/json" }
  try { $r = Invoke-WebRequest @a; $c = $r.Content; if ($c -is [byte[]]) { $c = [Text.Encoding]::UTF8.GetString($c) }; $j = $null; try { $j = $c | ConvertFrom-Json } catch {}; @{ code = [int]$r.StatusCode; json = $j; text = $c } }
  catch { $resp = $_.Exception.Response; $t = ""; if ($resp) { $t = $_.ErrorDetails.Message }; $j = $null; try { $j = $t | ConvertFrom-Json } catch {}; @{ code = $(if ($resp) { [int]$resp.StatusCode } else { 0 }); json = $j; text = $t } }
}
# the code the service printed for this address, the n-th time (the dev mail sink is its console)
function CodeFor($email, $nth) {
  $deadline = (Get-Date).AddSeconds(20)
  while ((Get-Date) -lt $deadline) {
    $m = @(Select-String -Path "$out\account.log" -Pattern "the code for $([regex]::Escape($email)) is (\d{6})" -ErrorAction SilentlyContinue)
    if ($m.Count -ge $nth) { return $m[$nth - 1].Matches[0].Groups[1].Value }
    Start-Sleep -Milliseconds 300
  }
  $null
}
function Verify($email, $nth) { (Call "POST" "/verify" @{ email = $email; code = (CodeFor $email $nth) } $null) }
function Start-Service($extra) {
  $args = @("0", "$out\accounts.db") + $extra
  $script:p = Start-Process -FilePath $exe -ArgumentList $args -WorkingDirectory $here -RedirectStandardOutput "$out\account.log" -RedirectStandardError "$out\account.err" -PassThru -WindowStyle Hidden
  # the port the service bound, from its ready line; 0 if it exits or says nothing in 60 s
  $script:aport = 0
  $until = (Get-Date).AddSeconds(60)
  while ((Get-Date) -lt $until -and $script:aport -eq 0 -and -not $script:p.HasExited) {
    if (Test-Path "$out\account.log") { $m = [regex]::Match([string](Get-Content "$out\account.log" -Raw), 'listening on 127\.0\.0\.1:(\d+)'); if ($m.Success) { $script:aport = [int]$m.Groups[1].Value } }
    if ($script:aport -eq 0) { Start-Sleep -Milliseconds 100 }
  }
  if ($script:aport -eq 0) { Write-Output "FAIL: the account service did not start"; exit 1 }
  $script:url = "http://127.0.0.1:$script:aport"
  $end = (Get-Date).AddSeconds(20)
  while ((Get-Date) -lt $end) { try { $null = Invoke-WebRequest -Uri "$script:url/activate" -UseBasicParsing; break } catch { Start-Sleep -Milliseconds 300 } }
}
$today = [DateTime]::UtcNow.Date
function Born($years, $extraDays) { $today.AddYears(-$years).AddDays($extraDays).ToString("yyyy-MM-dd") }
Start-Service @()
try {
  # a new address, with a name and a birth 10 years back
  $b10 = Born 10 0
  $c1 = Call "POST" "/code" @{ email = "kid@reg.test"; name = "Kiddo"; birth = $b10 } $null
  Check "/code with a name and a birth answers 200 sent" ($c1.code -eq 200 -and $c1.json.sent -eq $true)
  $v1 = Verify "kid@reg.test" 1
  Check "/verify makes the account (new: true)" ($v1.code -eq 200 -and $v1.json.new -eq $true -and $v1.json.access)
  $pr = Call "GET" "/profiles" $null $v1.json.access
  Check "/profiles: alias is the name given" ($pr.code -eq 200 -and $pr.json.profiles[0].alias -eq "Kiddo")
  Check "/profiles: the band is under13" ($pr.json.profiles[0].ageBand -eq "under13")
  Check "/profiles never carries the date" (-not ($pr.text -match "birth") -and -not ($pr.text.Contains($b10)) -and -not ($pr.text -match "\d{4}-\d{2}-\d{2}"))
  $st = Call "POST" "/statement" @{ world = "w1"; nonce = "n" } $v1.json.access
  Check "its statement is issued" ($st.code -eq 200 -and $st.json.statement)
  Check "the statement never carries the date" (-not ($st.text.Contains($b10)))
  # the same address again, with another name and birth: signs in, nothing changes
  $c2 = Call "POST" "/code" @{ email = "kid@reg.test"; name = "Other"; birth = (Born 40 0) } $null
  # the answer is the same for an existing and a new address
  $cn = Call "POST" "/code" @{ email = "fresh@reg.test"; name = "Fresh"; birth = (Born 30 0) } $null
  Check "the /code answer is byte-identical for an existing and a new address" ($c2.code -eq $cn.code -and $c2.text -ceq $cn.text -and $c2.text.Length -gt 0)
  $v2 = Verify "kid@reg.test" 2
  Check "an existing address signs in (not new)" ($v2.code -eq 200 -and $v2.json.new -ne $true)
  $pr2 = Call "GET" "/profiles" $null $v2.json.access
  Check "neither alias nor band changed" ($pr2.json.profiles[0].alias -eq "Kiddo" -and $pr2.json.profiles[0].ageBand -eq "under13")
  # a teen and an adult
  $null = Call "POST" "/code" @{ email = "teen@reg.test"; name = "Teen"; birth = (Born 15 0) } $null
  $vt = Verify "teen@reg.test" 1
  Check "15 years old is 13to17" ((Call "GET" "/profiles" $null $vt.json.access).json.profiles[0].ageBand -eq "13to17")
  $vf = Verify "fresh@reg.test" 1
  Check "30 years old is adult" ((Call "GET" "/profiles" $null $vf.json.access).json.profiles[0].ageBand -eq "adult")
  # a person turning 13 today is 13to17, one turning 13 tomorrow is under13
  $null = Call "POST" "/code" @{ email = "t13@reg.test"; name = "Thirteen"; birth = (Born 13 0) } $null
  $null = Call "POST" "/code" @{ email = "t12@reg.test"; name = "Twelve"; birth = (Born 13 1) } $null
  Check "13 today is 13to17" ((Call "GET" "/profiles" $null (Verify "t13@reg.test" 1).json.access).json.profiles[0].ageBand -eq "13to17")
  Check "13 tomorrow is under13" ((Call "GET" "/profiles" $null (Verify "t12@reg.test" 1).json.access).json.profiles[0].ageBand -eq "under13")
  # bad dates
  $tom = $today.AddDays(1).ToString("yyyy-MM-dd")
  foreach ($bad in @("2026-02-30", $tom, "1890-01-01", "2020-6-5", "not a date")) {
    $r = Call "POST" "/code" @{ email = "bad@reg.test"; name = "Bad"; birth = $bad } $null
    Check "birth '$bad' is 400 birth" ($r.code -eq 400 -and $r.json.error -eq "birth")
  }
  $r = Call "POST" "/code" @{ email = "kid@reg.test"; name = "Bad"; birth = $tom } $null
  Check "a bad date is refused the same for an existing address" ($r.code -eq 400 -and $r.json.error -eq "birth")
  # the old way: no name, no birth
  $null = Call "POST" "/code" @{ email = "old@reg.test" } $null
  $vo = Verify "old@reg.test" 1
  Check "an old-style registration still works (new, a session)" ($vo.code -eq 200 -and $vo.json.new -eq $true -and $vo.json.access)
  Check "its alias comes from the address" ((Call "GET" "/profiles" $null $vo.json.access).json.profiles[0].alias -eq "old")
  Check "which the later name step sets" ((Call "POST" "/profiles/update" @{ profile = (Call "GET" "/profiles" $null $vo.json.access).json.profiles[0].profile; alias = "Oldie"; ageBand = "adult" } $vo.json.access).code -eq 200)
  Check "with its band" ((Call "GET" "/profiles" $null $vo.json.access).json.profiles[0].ageBand -eq "adult")
} finally {
  if ($p -and -not $p.HasExited) { Stop-Process -Id $p.Id -Force }
}
# the closed door with the one-step path: a new account still gets not_ready
Remove-Item "$out\accounts.db*" -Force -ErrorAction SilentlyContinue
Start-Service @("--approved-only", "--owner", "boss@reg.test")
try {
  $null = Call "POST" "/code" @{ email = "new@reg.test"; name = "Newbie"; birth = (Born 30 0) } $null
  $vn = Verify "new@reg.test" 1
  $sn = Call "POST" "/statement" @{ world = "w1"; nonce = "n" } $vn.json.access
  Check "closed door: a one-step account gets 403 not_ready" ($sn.code -eq 403 -and $sn.json.error -eq "not_ready")
} finally {
  if ($p -and -not $p.HasExited) { Stop-Process -Id $p.Id -Force }
}
if ($script:failed -eq 0) { Write-Output "REGISTER LIVE TEST PASSED" } else { Write-Output "REGISTER LIVE TEST FAILED ($($script:failed))"; exit 1 }
