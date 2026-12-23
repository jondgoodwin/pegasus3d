# Builds codegen and runs its tests with the Cone compiler that CONE_ROOT names (default C:\src\cone), then checks every encoding against LLVM.
# The LLVM check is a testing tool only (C:\LLVM\23\bin\llvm-mc.exe); nothing in codegen depends on it.
$snap = if ($env:CONE_ROOT) { $env:CONE_ROOT } else { 'C:\src\cone' }
$env:CONGO_HOME = "$PSScriptRoot\..\tools\congo-home"
$env:CONEC = "$snap\build\x64-release\conec.exe"
$env:CONESTD = "$snap\build\x64-release\conestd.lib"
Push-Location $PSScriptRoot
$failed = 0       # the script's exit code: 1 when anything failed (the mutants' own exit codes are not it)
python "$snap\tools\congo\congo.py" test --release 2>&1 | Select-Object -Last 40
if ($LASTEXITCODE -ne 0) { "FAILED: congo test (exit $LASTEXITCODE)"; $failed = 1 }
python "$PSScriptRoot\tests\check_encodings.py"
if ($LASTEXITCODE -ne 0) { "FAILED: check_encodings (exit $LASTEXITCODE)"; $failed = 1 }
# The mutants that crash the process: the test binary run under each must fail (a nonzero exit; a crash is one)
#   CODEGEN_MUTANT=no-trap-switch   a trap's unwind leaves rsp on the native stack: the first trap (the gate refusing) crashes
#   CODEGEN_MUTANT=gg               no gate thunk: the gate runs on the native stack, and a 64 KiB import at depth 1023 runs out of it
$exe = "$PSScriptRoot\build\release\tests\native\native.exe"
foreach ($m in @("no-trap-switch", "gg")) {
  $env:CODEGEN_MUTANT = $m
  & $exe 2>&1 | Select-Object -Last 2 | Out-Null
  $code = $LASTEXITCODE
  Remove-Item Env:CODEGEN_MUTANT
  if ($code -ne 0 -and (Test-Path $exe)) { "mutant ${m}: the test binary fails (exit $code), as it must" } else { "MUTANT ${m} NOT CAUGHT"; $failed = 1 }
}
# NB9, the TEB's stack limits (Windows):
#   teb  CODEGEN_MUTANT=no-teb-trap-restore  a trap's unwind leaves the native stack's limits in the TEB: the host recursing deep
#                                            on a thread of its own, after a run that traps, must fail (it crashes or finds no frames)
#   dump CODEGEN_MUTANT=no-teb-swap          the stub and thunk leave the TEB alone: the dump of a crash in generated code lacks the
#                                            native stack, and the checks on it fail
# W217, the gate thunk and the host stack's limits (tests\thunk.cone):
#   thunk CODEGEN_MUTANT=no-teb-resave   the thunk keeps the StackLimit from before the gate: the growth case's checks fail
#   thunk CODEGEN_MUTANT=teb-host-late   the thunk sets the host's limits after its pushes: the first touch of the guard page by
#                                        a push kills the process (0x80000001)
# W226, native code entered again from inside a gate (tests\reentry.cone):
#   reentry CODEGEN_MUTANT=no-gate-fuel   the thunk leaves ctx.fuel stale at a gate: the fuel checks fail
#   reentry CODEGEN_MUTANT=no-teb-resave  the outer thunk puts back a StackLimit from before the inner gate grew the stack
# W226, the leaf call (tests\leaf.cone):
#   leaf CODEGEN_MUTANT=no-leaf-gate      a helper's 0 is ignored: no gate call, so no result from it and no trap
#   leaf CODEGEN_MUTANT=no-leaf-stack     no room is kept for a helper: stackNeed lacks it, and helpers run too near the limit
foreach ($pair in @(@("teb", "no-teb-trap-restore"), @("dump", "no-teb-swap"), @("thunk", "no-teb-resave"), @("thunk", "teb-host-late"),
                    @("reentry", "no-gate-fuel"), @("reentry", "no-teb-resave"), @("leaf", "no-leaf-gate"), @("leaf", "no-leaf-stack"))) {
  $exe2 = "$PSScriptRoot\build\release\tests\$($pair[0])\$($pair[0]).exe"
  $env:CODEGEN_MUTANT = $pair[1]
  & $exe2 2>&1 | Select-Object -Last 2 | Out-Null
  $code = $LASTEXITCODE
  Remove-Item Env:CODEGEN_MUTANT
  if ($code -ne 0 -and (Test-Path $exe2)) { "mutant $($pair[1]): the $($pair[0]) test binary fails (exit $code), as it must" } else { "MUTANT $($pair[1]) NOT CAUGHT"; $failed = 1 }
}
Pop-Location
if ($failed) { "codegen tests: FAILED" } else { "codegen tests: all passed" }
exit $failed
