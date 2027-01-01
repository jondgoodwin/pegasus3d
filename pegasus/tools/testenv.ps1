# W408: the one place every test script shares (dot-source it before starting pegasus.exe or guidebrowser.exe).
# PEGASUS_TEST_WINDOW=away: the test's window never reaches the person's screen, takes focus or holds the real pointer
# (pegasus\src\awaywindow.cone). window-away-check.ps1 fails a script that starts Pegasus without dot-sourcing this.
$env:PEGASUS_TEST_WINDOW = 'away'
# Vulkan's validation layer is off in Pegasus unless asked for; a test asks, so that its "Vulkan error" checks check something.
$env:PEGASUS_VALIDATE = '1'
# Sim prints each value a formula works out, as it changes, only when asked; the test scripts read those lines.
$env:PEGASUS_TRACE_VALUES = '1'
# Which Cone tree and libraries the test runs with (tools\coneenv.ps1).
. "$PSScriptRoot\..\..\tools\coneenv.ps1"
# W479: a test never reads or writes the person's own history and bookmarks (.pegasus\person-default.txt in their home folder). Until
# 15 Dec the tests did, and a test's `home` line or a rolled-over history would have moved the person's Home (W490: Home is its own line).
if (-not $env:PEGASUS_BROWSER_FILE) { $env:PEGASUS_BROWSER_FILE = Join-Path $env:TEMP "pegasus-test-person-$PID.txt" }
