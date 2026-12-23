# W527: the changing window that capture-test.ps1 captures. A console of its own (titled PegasusCaptureCounter) that changes every 100 ms:
# a line of text with the count, and under it a row of coloured cells the capture's proof decodes (src\panelcapture.cone): two red cells,
# then 16 cells white (1) or black (0), the count's bits most significant first, then one red cell. Each cell is 4 characters wide and 3 rows tall.
# Each time the count is drawn, "COUNT UNIXMS" is appended to the -Log file (the time the drawing ended).
# Run from a console of its own:  conhost.exe pwsh -NoProfile -File capture-counter.ps1 -Log counter.log -Seconds 60
param([string]$Log, [int]$Seconds = 60)
$ErrorActionPreference = 'Stop'
$Host.UI.RawUI.WindowTitle = 'PegasusCaptureCounter'
try { cmd /c 'mode con: cols=100 lines=30' | Out-Null } catch {}
[Console]::CursorVisible = $false
[Console]::BackgroundColor = 'Black'; [Console]::ForegroundColor = 'Gray'
Clear-Host
$writer = New-Object IO.StreamWriter($Log, $false)
$writer.AutoFlush = $true
$start = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
$n = 0
while ($true) {
  $due = $start + 100L * $n
  $wait = $due - [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
  if ($wait -gt 0) { Start-Sleep -Milliseconds $wait }
  if ($n -gt $Seconds * 10) { break }
  [Console]::SetCursorPosition(0, 0)
  [Console]::BackgroundColor = 'Black'; [Console]::ForegroundColor = 'Gray'
  [Console]::Write(('PEGASUS CAPTURE COUNTER   count {0:D5}' -f $n).PadRight(98))
  for ($row = 0; $row -lt 3; $row++) {
    [Console]::SetCursorPosition(0, 2 + $row)
    [Console]::BackgroundColor = 'Red'; [Console]::Write('        ')
    for ($bit = 15; $bit -ge 0; $bit--) {
      [Console]::BackgroundColor = if (($n -shr $bit) -band 1) { 'White' } else { 'Black' }
      [Console]::Write('    ')
    }
    [Console]::BackgroundColor = 'Red'; [Console]::Write('    ')
    [Console]::BackgroundColor = 'Black'
  }
  [Console]::SetCursorPosition(0, 6)
  [Console]::ForegroundColor = 'Gray'
  [Console]::Write('every 100 ms; the cells above are the count in binary'.PadRight(98))
  $writer.WriteLine(('{0} {1}' -f $n, [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()))
  $n++
}
$writer.Close()
