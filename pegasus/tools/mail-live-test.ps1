# By hand: it sends a real email.
# One live code mail (W303): the account service started with --smtp FILE sends ONE sign-in code to the address given (default
# jondgoodwin@gmail.com, Jon's own). Passes when the service's log says the relay accepted the message (its 250 after DATA).
# Usage: mail-live-test.ps1 [-Smtp C:\Users\jondg\.secrets\pegasus-smtp.env] [-To jondgoodwin@gmail.com]
# The settings file is passed by path only; this script never reads, prints or copies it. Delivery to the inbox is for a person to confirm.
param([string]$Smtp = "C:\Users\jondg\.secrets\pegasus-smtp.env", [string]$To = "jondgoodwin@gmail.com")
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$root = Split-Path -Parent (Split-Path -Parent $here)
$accExe = Join-Path $root "accountservice\build\debug\accountservice.exe"
$out = Join-Path $here "..\build\run-maillive"
New-Item -ItemType Directory -Force $out | Out-Null
Remove-Item "$out\*" -Recurse -Force -ErrorAction SilentlyContinue
. "$PSScriptRoot\..\..\tools\coneenv.ps1"
$aport = Get-Random -Minimum 8500 -Maximum 8900
$p = Start-Process -FilePath $accExe -ArgumentList @("$aport", "$out\accounts.db", "--smtp", $Smtp) -RedirectStandardOutput "$out\account.log" -RedirectStandardError "$out\account.err" -PassThru -WindowStyle Hidden
$ok = $false
try {
  Start-Sleep -Seconds 2
  $body = '{"email":"' + $To + '"}'
  try {
    $r = Invoke-WebRequest "http://127.0.0.1:$aport/code" -Method Post -Body $body -ContentType "application/json" -UseBasicParsing
  } catch { $r = [pscustomobject]@{ StatusCode = [int]$_.Exception.Response.StatusCode; Content = "(an error status)" } }
  Write-Host "service answered $($r.StatusCode): $($r.Content)"
  Start-Sleep -Seconds 1
  $log = Get-Content "$out\account.log" -Raw
  Write-Host $log
  $ok = ($r.StatusCode -eq 200) -and ($log -match "a code was mailed")
} finally {
  if ($p -and -not $p.HasExited) { Stop-Process -Id $p.Id -Force }
}
if ($ok) { Write-Host "MAIL LIVE TEST PASSED: the relay accepted one message for $To" } else { Write-Host "MAIL LIVE TEST FAILED" ; exit 1 }
