# W335 mutants of the noise package, each run on a copy; every one must make `congo test` FAIL (the unmutated copy must pass).
#   none      control: unchanged, must pass
#   split     the two directions' keys swapped in split()
#   nonce     the nonce's counter big-endian
#   prologue  the initiator leaves the prologue out of the hash
#   tag       the tag result of the decrypt ignored
# usage: mutant-w335.ps1
$snap = "C:\src\cone"
$env:LIB = "$env:LIB;C:\libs\SDL3-3.4.16\lib\x64;C:\src\cone\deps\openssl"
$env:PATH = "$env:PATH;C:\src\cone\deps\openssl"
$env:CONGO_HOME = "$PSScriptRoot\tools\congo-home"
$env:CONEC = "$snap\build\x64-release\conec.exe"
$env:CONESTD = "$snap\build\x64-release\conestd.lib"
$env:CONE_DEPS = "C:\src\cone\deps"
$p = Get-Process -Id $PID; $p.PriorityClass = 'BelowNormal'

function Edit-Mutant([string]$text, [string]$from, [string]$to) {
  if (-not $text.Contains($from)) { throw "mutant-w335: not found: $from" }
  $text.Replace($from, $to)
}

$wrong = 0
foreach ($m in "none", "split", "nonce", "prologue", "tag") {
  $work = Join-Path "C:\src\zz-w335" "mut-$m"
  if (Test-Path $work) { Remove-Item -Recurse -Force $work }
  New-Item -ItemType Directory $work | Out-Null
  Copy-Item -Recurse "$PSScriptRoot\noiseprotocol\src" "$work\src"
  Copy-Item -Recurse "$PSScriptRoot\noiseprotocol\tests" "$work\tests"
  Copy-Item "$PSScriptRoot\noiseprotocol\congo.toml" "$work\congo.toml"
  $src = (Get-Content -Raw "$work\src\noiseprotocol.cone").Replace("`r`n", "`n")
  switch ($m) {
    "split" { $src = Edit-Mutant $src "Transport(toResponder, toInitiator)) } else { Some[Transport](Transport(toInitiator, toResponder))" "Transport(toInitiator, toResponder)) } else { Some[Transport](Transport(toResponder, toInitiator))" }
    "nonce" { $src = Edit-Mutant $src "(8u64 * u64.from(i))" "(8u64 * u64.from(7usize - i))" }
    "prologue" { $src = Edit-Mutant $src "sym.mixHash(prologue);             // MUT:prologue" "" }
    "tag" { $src = Edit-Mutant $src "&mut n) > 0i32; }   // MUT:tag" "&mut n) > 0i32 || true; }" }
  }
  [IO.File]::WriteAllText("$work\src\noiseprotocol.cone", $src)
  Push-Location $work
  $out = python "$snap\tools\congo\congo.py" test 2>&1 | Out-String
  $code = $LASTEXITCODE
  Pop-Location
  $passed = ($out -match "1 passed, 0 failed")
  $expectPass = ($m -eq "none")
  $line = if ($passed) { "PASSES" } else { "FAILS" }
  $ok = ($passed -eq $expectPass)
  if (-not $ok) { $wrong++ }
  "{0,-9} {1}  {2}" -f $m, $line, $(if ($ok) { "as wanted" } else { "WRONG" })
  if (-not $passed) { ($out -split "`n" | Select-String "FAILED|failed|Error|error" | Select-Object -First 3) }
}
if ($wrong -gt 0) { "mutant-w335: $wrong not as wanted"; exit 1 } else { "mutant-w335: all as wanted" }
