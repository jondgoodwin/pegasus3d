# W408: the one place every test script shares (dot-source it before starting pegasus.exe or guidebrowser.exe).
# PEGASUS_TEST_WINDOW=away: the test's window never reaches the person's screen, takes focus or holds the real pointer
# (pegasus\src\awaywindow.cone). window-away-check.ps1 fails a script that starts Pegasus without dot-sourcing this.
$env:PEGASUS_TEST_WINDOW = 'away'
