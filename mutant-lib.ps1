# Shared by the mutant-w*.ps1 scripts (dot-source it). A mutant is CAUGHT only when it compiled, the test run ended in its own
# "test <pkg> ... FAILED" line within the time allowed, and (when given) a named check was among the failures. Anything else is told
# apart: "did not compile", "timed out", "test failed with no named check" (a failure that is not the one the mutant should cause),
# "survived" (the tests passed) or "did not run".

# Runs congo test in $dir with a time limit. Returns @{ Out; TimedOut }
function Invoke-MutantTest([string]$dir, [string]$snap, [int]$limitSec = 900) {
  # a loaded machine can need longer: MUTANT_LIMIT_SEC overrides the time allowed (a run past it is reported "timed out", never "caught")
  if ($env:MUTANT_LIMIT_SEC) { $limitSec = [int]$env:MUTANT_LIMIT_SEC }
  $log = Join-Path $dir "congo-out.txt"
  $err = Join-Path $dir "congo-err.txt"
  $proc = Start-Process -FilePath python -ArgumentList "`"$snap\tools\congo\congo.py`"", "test" -WorkingDirectory $dir -NoNewWindow -PassThru -RedirectStandardOutput $log -RedirectStandardError $err
  $done = $proc.WaitForExit($limitSec * 1000)
  if (-not $done) { & taskkill /PID $proc.Id /T /F | Out-Null }
  $text = ((Get-Content -Raw $log -ErrorAction SilentlyContinue) + (Get-Content -Raw $err -ErrorAction SilentlyContinue))
  @{ Out = $text; TimedOut = (-not $done) }
}

# The verdict word for one run. $pkg is the package whose test must fail; $named is a regex of check texts, any one of which must
# appear among the failure lines (or $null when the script only knows that the test must fail).
function Get-MutantVerdict($run, [string]$pkg, [string]$named) {
  if ($run.TimedOut) { return "timed out" }
  $out = $run.Out
  if ($out -match "test $pkg \.\.\. ok") { return "survived" }
  if ($out -match "test $pkg \.\.\. FAILED") {
    if ($named -and $out -notmatch $named) { return "failed, but no named check" }
    return "caught"
  }
  if ($out -match 'could not compile|error\[|error:|Error') { return "did not compile" }
  "did not run"
}
