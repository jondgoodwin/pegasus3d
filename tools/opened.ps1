# What is wrong with a world's opening, and with the list of worlds; and the surfaces a change has laid in the same place.
# Dot-sourced by merge-checks.ps1 and world.ps1.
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

# Each line of worlds\directory.txt (title | address | one line | picture) names a world file that is there, and a picture that is;
# its one `[Home] ADDRESS` line, if any, a world file that is there too.
function Test-Directory([string]$Pegasus) {
  $list = "$Pegasus\worlds\directory.txt"
  if (-not (Test-Path -LiteralPath $list)) { return 'worlds\directory.txt is missing' }
  $homes = 0
  foreach ($line in Get-Content -LiteralPath $list) {
    if ($line -cmatch '^\s*\[Home\]([^|]*)$') {   # (a [Home] line with no address names no home, as the browser reads it)
      $at = $Matches[1].Trim()
      if (-not $at) { continue }
      if ($homes++) { "directory.txt: a second [Home] line: $line"; continue }
      $file = if ([IO.Path]::IsPathRooted($at)) { $at } else { "$Pegasus\$at" }
      if ($at -notmatch '://' -and -not (Test-Path -LiteralPath $file -PathType Leaf)) { "directory.txt: no world $at" }
      continue
    }
    if ($line -match '^\s*(#|$|\[[^|]*$)') { continue }   # ([Showcase] and the like head a list's part)
    $f =@($line -split '\|' | ForEach-Object { $_.Trim() })
    if ($f.Count -lt 2 -or -not $f[1]) { "directory.txt: no address: $line"; continue }
    # (a whole path is another repository's world on this laptop, such as C:/src/island-worlds/...)
    $file = if ([IO.Path]::IsPathRooted($f[1])) { $f[1] } else { "$Pegasus\$($f[1])" }
    if ($f[1] -notmatch '://' -and -not (Test-Path -LiteralPath $file -PathType Leaf)) { "directory.txt: no world $($f[1])" }
    if ($f[3] -and $f[3] -notmatch '://' -and -not (Test-Path -LiteralPath "$Pegasus\worlds\$($f[3])" -PathType Leaf)) { "directory.txt: no picture $($f[3])" }
  }
}

# worldlint's flicker lines for each world of $Tree: the pairs of parts that lie in the same place and did not in $Ref's version of
# it (worlds-and-scenes.md, "Nothing lies in the same place"). $Worlds are paths from pegasus\. The linter does the comparing and
# reads the `// Hidden:` lines; the old worlds are taken out of git here, since it knows nothing of git. What keeps the check from
# being made is said here, and is not a failure.
function Find-Flicker([string[]]$Worlds, [string]$Tree, [string]$Ref, [string]$Hub) {
  $exe = "$Hub\worldlint.exe", "$Tree\worldlint\build\release\worldlint.exe" | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
  if (-not $exe) { Write-Host 'flicker: not checked, no worldlint.exe (tools\update.ps1 installs it)'; return }
  $old = Join-Path $env:TEMP "flicker-$PID"
  try {
    New-Item -ItemType Directory -Force $old | Out-Null
    $there = @(& git -C $Tree ls-tree --name-only $Ref -- pegasus/worlds pegasus/marketplace)
    if ($LASTEXITCODE) { throw "git could not read $Ref" }
    if ($there) {
      & git -C $Tree archive --format=zip -o "$old\ref.zip" $Ref -- @there
      if ($LASTEXITCODE) { throw "git could not read $Ref" }
      [IO.Compression.ZipFile]::ExtractToDirectory("$old\ref.zip", $old)
    }
    $done = @($Worlds | ForEach-Object -ThrottleLimit 4 -Parallel {
        Set-Location -LiteralPath "$using:Tree\pegasus"   # so the linter names the world's files from pegasus\
        $since = @(if (Test-Path -LiteralPath "$using:old\pegasus\$_") { '--since'; "$using:old\pegasus\$_" })
        $out = @(& $using:exe @since $_ 2>$null)
        [pscustomobject]@{ World = $_; Code = $LASTEXITCODE; Out = $out }
      })
    foreach ($w in $Worlds) {
      $run = $done | Where-Object World -eq $w
      # 0 clean, 1 mistakes (opening the world tells those), 3 flicker; else it could not read the world or the old one
      if ($run.Code -notin 0, 1, 3) { Write-Host "flicker: $w not checked, worldlint could not read it"; continue }
      foreach ($line in @($run.Out) -match ':\d+:\d+: flicker: ') {
        # (the first part may be written in a file the world imports: then the world is named too)
        if ($line.StartsWith("${w}:")) { $line } else { "$line (in $w)" }
      }
    }
  } catch { Write-Host "flicker: not checked: $($_.Exception.Message)" }
  finally { Remove-Item -LiteralPath $old -Recurse -Force -ErrorAction SilentlyContinue }
}
