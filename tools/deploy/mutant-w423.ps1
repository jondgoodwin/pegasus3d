# W423 mutant: runs test-deploy.ps1 against a copy of deploy-lib.ps1 with one rule broken; the test must FAIL.
#   prune-current   pruning no longer spares the protected (current) tree
# usage: mutant-w423.ps1   Exit 0 if every mutant was caught.
$lib = Get-Content -Raw "$PSScriptRoot\deploy-lib.ps1"
$mutants = [ordered]@{
  'prune-current' = @('if ($Protect -contains $sorted[$i].Name) { continue } # CHECK:protect', '# (protect removed)', 'prune: the current tree is kept though oldest')
}
$bad = 0
foreach ($k in $mutants.Keys) {
  $from, $to, $named = $mutants[$k]
  if (-not $lib.Contains($from)) { throw "mutant $k : text not found" }
  $tmp = Join-Path ([IO.Path]::GetTempPath()) "deploy-lib-mutant-$k.ps1"
  Set-Content $tmp ($lib.Replace($from, $to))
  $out = & pwsh -NoProfile -File "$PSScriptRoot\test-deploy.ps1" -Lib $tmp 2>&1
  $code = $LASTEXITCODE
  Remove-Item $tmp
  if ($code -ne 0 -and ($out -join "`n") -match [regex]::Escape("FAIL $named")) { Write-Host "mutant $k : caught by '$named'" }
  else { Write-Host "mutant $k : SURVIVED or failed on another check (exit $code)"; $bad++ }
}
exit $(if ($bad) { 1 } else { 0 })
