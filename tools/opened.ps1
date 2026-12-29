# What is wrong with a world's opening, and with the list of worlds. Dot-sourced by merge-checks.ps1 and world.ps1.
# A world that is broken on purpose says in its first 10 lines what opening it gives, anything it does not name being 0:
#   Opens with: <n> problems, <n> parts dropped, <n> parts left out, <n> refusals, <n> unread pictures

# What is wrong with a world's opening (nothing: it is clean, or as the world says it opens). $World is the world's file.
function Test-Opened([string]$World, [string]$Log, [int]$Rc) {
  $head = (Get-Content -LiteralPath $World -TotalCount 10) -join "`n"
  $said = if ($head -match 'Opens with:(.*)') { $Matches[1] } else { '' }
  $text = @(Get-Content -LiteralPath $Log)
  $all = $text -join "`n"
  $got = @{ 'unread pictures' = @($text -match '^loader: imageFile: ').Count }
  if ($all -match ' (\d+) problems, (\d+) parts dropped') { $got['problems'] = [int]$Matches[1]; $got['parts dropped'] = [int]$Matches[2] }
  if ($all -match 'after the builds: (\d+) parts left out, (\d+) refusals') { $got['parts left out'] = [int]$Matches[1]; $got['refusals'] = [int]$Matches[2] }
  $wrong = @()
  foreach ($k in 'problems', 'parts dropped', 'parts left out', 'refusals', 'unread pictures') {
    $want = if ($said -match "(\d+) $k") { [int]$Matches[1] } else { 0 }
    if (-not $got.ContainsKey($k)) { $wrong += "the log has no count of $k" } elseif ($got[$k] -ne $want) { $wrong += "${k}: $($got[$k]), expected $want" }
  }
  # parts left out fail the program's own checks, so it then ends with 1
  $wantRc = if ($said -match '[1-9]\d* parts left out') { 1 } else { 0 }
  if ($Rc -ne $wantRc) { $wrong += "pegasus exited $Rc, expected $wantRc" }
  # other files it could not read (a portal card's missing preview picture is only noted: the card still works)
  if ($said -notmatch '[1-9]\d* unread pictures') { $wrong += @($text -match '^loader: .*( cannot be opened| is not a WAV file)' -notmatch '\.preview\.png cannot') }
  if ($wrong) { $wrong += @($text -match '^[^\s:][^:]*\.ddd:\d+:\d+: |^loader: imageFile: ') }
  $text -match '\.preview\.png cannot be opened' | ForEach-Object { "note: $_" } | Write-Host
  $wrong
}

# Each line of worlds\directory.txt (title | address | one line | picture) names a world file that is there, and a picture that is.
function Test-Directory([string]$Pegasus) {
  $list = "$Pegasus\worlds\directory.txt"
  if (-not (Test-Path -LiteralPath $list)) { return 'worlds\directory.txt is missing' }
  foreach ($line in Get-Content -LiteralPath $list) {
    if ($line -match '^\s*(#|$)') { continue }
    $f = @($line -split '\|' | ForEach-Object { $_.Trim() })
    if ($f.Count -lt 2 -or -not $f[1]) { "directory.txt: no address: $line"; continue }
    if ($f[1] -notmatch '://' -and -not (Test-Path -LiteralPath "$Pegasus\$($f[1])" -PathType Leaf)) { "directory.txt: no world $($f[1])" }
    if ($f[3] -and $f[3] -notmatch '://' -and -not (Test-Path -LiteralPath "$Pegasus\worlds\$($f[3])" -PathType Leaf)) { "directory.txt: no picture $($f[3])" }
  }
}
