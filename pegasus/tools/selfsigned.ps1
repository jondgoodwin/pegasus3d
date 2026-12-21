# Make a self-signed certificate for 127.0.0.1 and localhost, for the loopback tests of worlds over https (a TEST thing: pegasus
# trusts it only when PEGASUS_TEST_TRUST_CA names the PEM file). Run: pwsh tools\selfsigned.ps1 OUTDIR
# Writes OUTDIR\cert.pem and OUTDIR\key.pem (and OUTDIR\other.pem: a second certificate, for the test of a certificate that is
# not the one trusted). Needs openssl: on PATH, else Git for Windows' own (the factory's merge runs have no openssl on PATH).
param([Parameter(Mandatory)][string]$OutDir)
$openssl = (Get-Command openssl -ErrorAction SilentlyContinue).Source
if (-not $openssl) {
  $openssl = @("$env:ProgramFiles\Git\mingw64\bin\openssl.exe", "$env:ProgramFiles\Git\usr\bin\openssl.exe") |
    Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
}
if (-not $openssl) { Write-Error "selfsigned: no openssl on PATH or in Git for Windows"; exit 1 }
New-Item -ItemType Directory -Force $OutDir | Out-Null
$ext = "subjectAltName=DNS:localhost,IP:127.0.0.1"
foreach ($pair in @(@('cert', 'key'), @('other', 'otherkey'))) {
  & $openssl req -x509 -newkey rsa:2048 -nodes -days 30 -subj "/CN=localhost" -addext $ext `
    -keyout (Join-Path $OutDir "$($pair[1]).pem") -out (Join-Path $OutDir "$($pair[0]).pem") 2>&1 | Out-Null
}
Get-ChildItem $OutDir | Select-Object Name
