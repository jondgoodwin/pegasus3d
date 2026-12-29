# What is wrong with a world's opening, and with the list of worlds; and the surfaces a change has laid in the same place.
# Dot-sourced by merge-checks.ps1 and world.ps1 (and, for Read-Place, by pegasus\tools\worlds-samesurface-test.ps1).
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

# A line of `tools\samesurface --places`: the two parts and the way their faces look (an axis, or `sloped`). Any other line: nothing.
function Read-Place([string]$Line) {
  if ($Line -notmatch '^\s+([\d.]+) cm2\s+gap ([\d.]+) mm\s+at \(([^)]*)\)\s+facing (.*?)  (\S+) / (\S+)$') { return }
  $m = $Matches
  [pscustomobject]@{ Area = [double]$m[1]; Gap = [double]$m[2]; At = [double[]]($m[3] -split ','); A = $m[5]; B = $m[6]
    Way = if ($m[4] -match '^[+-][xyz]$') { $m[4] } else { 'sloped' } }
}

# A line for each pair of parts, and way they face, that lies in the same place in a world of $Tree and did not in $Ref's version of
# it (worlds-and-scenes.md, "Nothing lies in the same place"). $Worlds are paths from pegasus\. A line in the world's own file,
# `// Hidden: partA / partB, why`, lets a pair through. What keeps the check from being made is said here, and is not a failure.
function Find-Flicker([string[]]$Worlds, [string]$Tree, [string]$Ref, [string]$Hub) {
  $exe = "$Hub\samesurface.exe", "$Tree\tools\samesurface\build\release\samesurface.exe" | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
  if (-not $exe) { Write-Host 'flicker: not checked, no samesurface.exe (tools\update.ps1 installs it)'; return }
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
    $runs = @(foreach ($w in $Worlds) {
        [pscustomobject]@{ World = $w; Old = $false; File = "$Tree\pegasus\$w" }
        if (Test-Path -LiteralPath "$old\pegasus\$w") { [pscustomobject]@{ World = $w; Old = $true; File = "$old\pegasus\$w" } }
      })
    $done = @($runs | ForEach-Object -ThrottleLimit 4 -Parallel {
        $out = @(& $using:exe --gap 1 --places $_.File 2>$null)
        [pscustomobject]@{ World = $_.World; Old = $_.Old; Code = $LASTEXITCODE; Out = $out }
      })
    foreach ($w in $Worlds) {
      $mine = @($done | Where-Object World -eq $w | Sort-Object Old -Descending)   # the ref's first
      if ($mine | Where-Object Code -ne 0) { Write-Host "flicker: $w not checked, samesurface could not read it"; continue }
      $hidden = @([regex]::Matches((Get-Content -Raw -LiteralPath "$Tree\pegasus\$w"), '//\s*Hidden:\s*([^\s,]+)\s*/\s*([^\s,]+)') |
          ForEach-Object { ($_.Groups[1].Value, $_.Groups[2].Value | Sort-Object) -join ' / ' })
      $seen = [Collections.Generic.HashSet[string]]::new()
      foreach ($run in $mine) {
        foreach ($p in $run.Out | ForEach-Object { Read-Place $_ }) {
          $pair = ($p.A, $p.B | Sort-Object) -join ' / '
          if (-not $seen.Add("$pair | $($p.Way)") -or $run.Old -or $pair -in $hidden) { continue }
          $way = if ($p.Way -eq 'sloped') { 'sloped' } else { "facing $($p.Way)" }
          'flicker: {0} / {1}, both {2}, {3:0.0} mm apart, {4:0} cm2 at ({5:0.0}, {6:0.0}, {7:0.0}) in {8}: make one stand 5 mm to 2 cm proud of the other, or end it inside' -f `
            $p.A, $p.B, $way, $p.Gap, $p.Area, $p.At[0], $p.At[1], $p.At[2], $w
        }
      }
    }
  } catch { Write-Host "flicker: not checked: $($_.Exception.Message)" }
  finally { Remove-Item -LiteralPath $old -Recurse -Force -ErrorAction SilentlyContinue }
}
