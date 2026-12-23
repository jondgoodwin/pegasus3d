# Builds worldjournal and runs its test (the one-way reader of an old journal, W387) against the fixtures in pegasus\tools\fixtures.
$snap = if ($env:CONE_ROOT) { $env:CONE_ROOT } else { 'C:\src\cone' }
$env:CONGO_HOME = "$PSScriptRoot\..\tools\congo-home"
$env:CONEC = "$snap\build\x64-release\conec.exe"
$env:CONESTD = "$snap\build\x64-release\conestd.lib"
$env:JOURNAL_FIXTURES = (Resolve-Path "$PSScriptRoot\..\pegasus\tools\fixtures").Path
Push-Location $PSScriptRoot
python "$snap\tools\congo\congo.py" test --release 2>&1 | Select-Object -Last 40
$code = $LASTEXITCODE
Pop-Location
exit $code
