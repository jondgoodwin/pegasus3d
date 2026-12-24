# Which checks a change needs. Get-CheckPicks takes the changed paths (relative to the tree, either slash) and the tree's root, reads the
# tree's files and returns what to run; it runs nothing. Dot-sourced by merge-checks.ps1 (-Since) and pick-checks-test.ps1.
# No list of worlds or tests is kept: the paths say what a file is, and the files say the rest. A line in a script's first 10 lines:
#   # Covers: <path>, <path>   the script tests these files (a path may use *); they pick it
#   # By hand: <why>           the script is never run from here (a *live-test* needs no such line)
# A kind of file not named below picks the whole default merge check, so a new kind is one more branch in Get-CheckPicks.
function Get-CheckPicks([string[]]$Changed, [string]$Root) {
  $new = { , [Collections.Generic.SortedSet[string]]::new([StringComparer]::OrdinalIgnoreCase) }
  # Whole: today's default merge check. Worlds: pegasus\worlds names to open. Conformance: guidebrowser\worlds names to compare.
  # Tests: scripts to run. ByHand: scripts a person runs. Checks: programs whose --checks to run. Build: the programs to build.
  # Why: the lines to print.
  $picks = [pscustomobject]@{ Whole = $false; Worlds = & $new; Conformance = & $new; Tests = & $new; ByHand = & $new; Checks = & $new
    Build = & $new; Why = [Collections.Generic.List[string]]::new() }

  # the programs by folder, and what checks each
  $programs = @{ pegasus = 'pegasus'; pegasusserver = 'server'; accountservice = 'accountservice'; guidebrowser = 'guide'; browser = 'browser' }
  # (door-mail-test.ps1 takes over a minute: it runs only when it or its fake relay changes)
  $accountTests = 'approved', 'device', 'register' | ForEach-Object { "accountservice/$_-live-test.ps1" }
  function Add-Program([string]$key) {
    [void]$picks.Build.Add($key)
    if ($key -eq 'guide') { [void]$picks.Tests.Add('tools/checkhashes.py') }
    elseif ($key -eq 'accountservice') { $accountTests | ForEach-Object { [void]$picks.Tests.Add($_) } }
    else { [void]$picks.Checks.Add($key) }
  }

  $scripts = @(Get-ChildItem -LiteralPath "$Root/pegasus/tools" -File -ErrorAction SilentlyContinue | Where-Object Extension -in '.ps1', '.py', '.bat' | ForEach-Object {
      $head = @(Get-Content -LiteralPath $_.FullName -TotalCount 10)
      $covers = @($head | ForEach-Object { if ($_ -match '^\s*#\s*Covers:\s*(.+)$') { $Matches[1] -split ',' | ForEach-Object { $_.Trim().Replace('\', '/') } } })
      [pscustomobject]@{ Path = "pegasus/tools/$($_.Name)"; Covers = $covers
        IsTest = $_.Name -match '-(test|check)\.(ps1|py|bat)$' -or $covers.Count -gt 0
        ByHand = $_.Name -like '*live-test*' -or @($head -match '^\s*#\s*By hand:').Count -gt 0
        Text = [string](Get-Content -LiteralPath $_.FullName -Raw) }
    })
  $tests = @($scripts | Where-Object IsTest)
  $worlds = @{}   # world name -> the text of its file
  Get-ChildItem -LiteralPath "$Root/pegasus/worlds" -Filter *.ddd -ErrorAction SilentlyContinue | Where-Object Name -notlike '*.state.ddd' |
    ForEach-Object { $worlds[$_.BaseName] = [string](Get-Content -LiteralPath $_.FullName -Raw) }

  # the tests whose text names this file (a fixture in a folder of its own: or the folder)
  function Get-Naming([string]$p) {
    $names = @(($p -split '/')[-1]) + @(if ($p -match '^pegasus/tools/fixtures/([^/]+)/') { $Matches[1] })
    $rx = '(?<![\w.-])(' + (($names | ForEach-Object { [regex]::Escape($_) }) -join '|') + ')(?![\w-])'
    $tests | Where-Object { $_.Path -ne $p -and $_.Text -match $rx }
  }

  $machinery = 'tools/merge-checks.ps1', 'tools/pick-checks.ps1', 'tools/coneenv.ps1', 'pegasus/tools/testenv.ps1'
  foreach ($p in @($Changed | Where-Object { $_ } | ForEach-Object { $_.Replace('\', '/') } | Sort-Object -Unique)) {
    if ($p -match '\.md$|(^|/)doc/|^examples/|(^|/)(COPYRIGHT|LICENSE)$') { $picks.Why.Add("${p}: a document: nothing to run"); continue }
    $there = Test-Path -LiteralPath "$Root/$p" -PathType Leaf
    $mine = @($tests | Where-Object { $c = $_.Covers; @($c | Where-Object { $p -like $_ }).Count })   # this path's test scripts
    $what = @()
    $top, $rest = $p -split '/', 2
    $plain = $false   # a rule that says all there is to say: no "no test of its own"
    if ($p -like 'pegasus/tools/*') { [void]$picks.Tests.Add('pegasus/tools/window-away-check.ps1') }
    if ($p -in $machinery -or $p -eq 'tools/pick-checks-test.ps1') {
      $picks.Whole = $true; $what += 'the check machinery: the whole default check'
      if ($p -like 'tools/pick-checks*') { [void]$picks.Tests.Add('tools/pick-checks-test.ps1'); $what += 'tools/pick-checks-test.ps1' }
    } elseif ($p -like 'pegasus/worlds/*') {
      $rel = $p.Substring('pegasus/worlds/'.Length)
      $open = @()
      if ($rel -match '^([^/]+?)(\.state)?\.ddd$|^([^/]+)\.preview\.png$') { $base = "$($Matches[1])$($Matches[3])"; if ($worlds.ContainsKey($base)) { $open += $base } }
      $rx = '"(worlds/)?' + [regex]::Escape($rel) + '"'
      $open += @($worlds.Keys | Where-Object { $_ -ne ($rel -replace '\.ddd$') -and $worlds[$_] -match $rx })
      $open = @($open | Sort-Object -Unique)
      foreach ($w in $open) { [void]$picks.Worlds.Add($w); $mine += @($tests | Where-Object { $c = $_.Covers; @($c | Where-Object { "pegasus/worlds/$w.ddd" -like $_ }).Count }) }
      if (-not $there) { $mine += @(Get-Naming $p) }
      if ($open) { $what += "open $($open -join ', ')" }
      elseif ($rel -match '\.ddd$' -and -not $there) { $what += 'deleted: no world to open' }
      else { $picks.Whole = $true; $what += 'no world names it: the whole default check' }
    } elseif ($p -like 'guidebrowser/worlds/*.ddd' -or $p -like 'tools/mesh-hashes/*.txt') {   # (the guide's saved shapes: their world)
      if ($there) { $n = [IO.Path]::GetFileNameWithoutExtension($p); [void]$picks.Conformance.Add($n); $what += "a guide world: conformance of $n" }
      else { $mine += @(Get-Naming $p); $what += 'a guide world, deleted: nothing to compare' }
    } elseif ($p -like 'pegasus/tools/*') {
      $self = @($tests | Where-Object Path -eq $p)
      if ($self) { $mine += $self; $what += 'a test script' } else { $mine += @(Get-Naming $p); $what += 'a tool or fixture' }
      if (-not $there) { $what += 'deleted' }
    } elseif ($programs.ContainsKey("$top") -and $rest -match '^((src|data|fonts|shaders|gpu)/|(congo\.toml|build\.ps1)$)') {
      Add-Program $programs[$top]; $plain = $true; $what += "$top's own source: build it and run its checks"
    } elseif ($top -eq 'guidebrowser' -and $rest -match '^(cef|shim)/') {
      Add-Program 'guide'; $plain = $true; $what += 'a shim of the guide browser, built by hand: its checks run with the shim already built'
    } elseif ($p -match '^accountservice/([^/]+-test\.ps1|tools/fake-smtp\.py)$') {
      $plain = $true; $t = if ($p -like '*.py') { 'accountservice/door-mail-test.ps1' } else { $p }
      if (Test-Path -LiteralPath "$Root/$t") { [void]$picks.Build.Add('accountservice'); [void]$picks.Tests.Add($t); $what += "tests: $t" }
      else { Add-Program 'accountservice'; $what += "no such test: the account service's checks" }
    } else {
      $picks.Whole = $true; $what += 'the whole default check'
    }
    $names = @()
    foreach ($t in @($mine | Sort-Object Path -Unique)) {
      if ($t.ByHand) { [void]$picks.ByHand.Add($t.Path); $names += "$($t.Path) (by hand)" }
      else { [void]$picks.Tests.Add($t.Path); $names += $t.Path }
    }
    if (-not $plain -and $p -like '*live-test*' -and -not $names) { [void]$picks.ByHand.Add($p); $names += "$p (by hand)" }
    if ($names) { $what += "tests: $($names -join ', ')" } elseif (-not $plain -and $p -ne 'tools/pick-checks.ps1') { $what += 'no test of its own' }
    $picks.Why.Add("${p}: $($what -join '; ')")
  }
  if ($picks.Tests.Contains('pegasus/tools/window-away-check.ps1')) { $picks.Why.Add('a change under pegasus/tools: pegasus/tools/window-away-check.ps1') }

  if ($picks.Worlds.Count -or $picks.Conformance.Count) { [void]$picks.Build.Add('pegasus') }
  if ($picks.Conformance.Count) { [void]$picks.Build.Add('guide') }
  if ($picks.Whole) {
    'pegasus', 'server', 'accountservice' | ForEach-Object { [void]$picks.Build.Add($_) }
    'pegasus', 'server' | ForEach-Object { [void]$picks.Checks.Add($_) }
  }
  foreach ($t in $scripts | Where-Object { $picks.Tests.Contains($_.Path) -and $_.Path -match '\.ps1$' -and $_.Path -notmatch '-check\.' }) {
    if ($t.Text -match 'pegasus\.exe') { [void]$picks.Build.Add('pegasus') }
    if ($t.Text -match 'pegasusserver\.exe|pegasus-server') { [void]$picks.Build.Add('server') }
    if ($t.Text -match 'accountservice') { [void]$picks.Build.Add('accountservice') }
  }
  $picks
}
