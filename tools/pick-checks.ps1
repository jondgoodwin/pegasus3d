# Which checks a change needs. Get-CheckPicks takes the changed paths (relative to the tree, either slash) and the tree's root, reads the
# tree's files and returns what to run; it runs nothing. Dot-sourced by merge-checks.ps1 (-Since) and pick-checks-test.ps1.
# No list of worlds or tests is kept: the paths say what a file is, and the files say the rest. A line in a script's first 10 lines:
#   # Covers: <path>, <path>   the script tests these files (a path may use *); they pick it
#   # By hand: <why>           the script is never run from here (a *live-test* needs no such line)
# A kind of file not named below picks the whole default merge check, so a new kind is one more branch in Get-CheckPicks.
function Get-CheckPicks([string[]]$Changed, [string]$Root) {
  $new = { , [Collections.Generic.SortedSet[string]]::new([StringComparer]::OrdinalIgnoreCase) }
  # Whole: today's default merge check. Worlds: pegasus\worlds names to open. Conformance: guidebrowser\worlds names to compare.
  # Tests: scripts to run. ByHand: scripts a person runs. Libs: libraries whose own tests to run. Checks: programs whose --checks
  # to run. Build: the programs to build. Why: the lines to print.
  $picks = [pscustomobject]@{ Whole = $false; Worlds = & $new; Conformance = & $new; Tests = & $new; ByHand = & $new; Libs = & $new
    Checks = & $new; Build = & $new; Why =[Collections.Generic.List[string]]::new() }

  # the programs by folder, and what checks each
  $programs = @{ pegasus = 'pegasus'; pegasusserver = 'server'; accountservice = 'accountservice'; guidebrowser = 'guide'; browser = 'browser' }
  # a package is a folder at the root with a congo.toml; true: a library
  $library = @{}
  Get-ChildItem -LiteralPath $Root -Directory | Where-Object { Test-Path -LiteralPath "$($_.FullName)/congo.toml" } | ForEach-Object {
    $library[$_.Name] = [string](Get-Content -LiteralPath "$($_.FullName)/congo.toml" -Raw) -match '(?m)^\s*output\s*=\s*"library"' }
  # the packages that use this one, directly or through another, by the import lines of each one's src (tests\ do not count); '?' if any
  # package's cannot be read. The island browser is left out: only its own changes build it (-Full covers the rest).
  $graph = @{}   # package -> the packages it imports
  function Get-Users([string]$name) {
    if (-not $graph.Count) {
      foreach ($k in @($library.Keys) -ne 'browser') {
        $graph[$k] = @(@(try {
              $files = @(Get-ChildItem -LiteralPath "$Root/$k/src" -Filter *.cone -Recurse -File -ErrorAction Stop)
              if (-not $files) { '?' }
              foreach ($f in $files) {
                foreach ($m in [regex]::Matches([IO.File]::ReadAllText($f.FullName), '(?m)(^|;)[ \t]*(?:pub[ \t]+)?import\b[ \t]*([A-Za-z_]\w*)?')) {
                  $w = $m.Groups[2].Value
                  if (-not $w) { if ($m.Groups[1].Value -ne ';') { '?' } } elseif ($library.ContainsKey($w) -and $w -ne $k) { $w }
                }
              }
            } catch { '?' }) | Sort-Object -Unique)
      }
    }
    if (@($graph.Values | Where-Object { $_ -contains '?' }).Count) { return '?' }
    $reach = @($name)
    do {
      $more = @($graph.Keys | Where-Object { $_ -notin $reach -and @($graph[$_] | Where-Object { $_ -in $reach }).Count })
      $reach += $more
    } while ($more)
    $reach | Where-Object { $_ -ne $name } | Sort-Object
  }
  function Test-HasTests([string]$lib) { (Test-Path -LiteralPath "$Root/$lib/test.ps1") -or (Test-Path -LiteralPath "$Root/$lib/tests") }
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

  $machinery = 'tools/merge-checks.ps1', 'tools/pick-checks.ps1', 'tools/coneenv.ps1', 'pegasus/tools/testenv.ps1', 'tools/checkhashes.py',
    'tools/timedrun.py'
  # paths nothing builds or tests: the old C++ program and its files, lanes' own scripts, benches and tools run by hand
  $untested = '^(src/|(build-w\d+|mutant-(lib|w\d+))\.ps1$|pegasus3d\.(vcxproj|conf)$|resources\.rc$|pegicon2\.ico$|\.git(ignore|attributes)$)',
    '^(guidebrowser/(tools|testdocs|webdocs)|browser/(server|shots|tools)|tools/(release|interpbench|meshhash|meshprobe|samesurface|scryptbench|nativecheck))/',
    '^(browser/\.git|tools/behaviour-logs\.py$)' -join '|'
  foreach ($p in @($Changed | Where-Object { $_ } | ForEach-Object { $_.Replace('\', '/') } | Sort-Object -Unique)) {
    if ($p -match '\.md$|(^|/)doc/|^examples/|(^|/)(COPYRIGHT|LICENSE|ICONS-CREDIT\.txt)$') { $picks.Why.Add("${p}: a document: nothing to run"); continue }
    $there = Test-Path -LiteralPath "$Root/$p" -PathType Leaf
    $mine = @($tests | Where-Object { $c = $_.Covers; @($c | Where-Object { $p -like $_ }).Count })   # this path's test scripts
    $what = @()
    $top, $rest = $p -split '/', 2
    $plain = $false   # a rule that says all there is to say: no "no test of its own"
    if ($p -like 'pegasus/tools/*') { [void]$picks.Tests.Add('pegasus/tools/window-away-check.ps1') }
    if ($p -in $machinery -or $p -eq 'tools/pick-checks-test.ps1') {
      $picks.Whole = $true; $what += 'the check machinery: the whole default check'
      if ($p -like 'tools/pick-checks*') { [void]$picks.Tests.Add('tools/pick-checks-test.ps1'); $what += 'tools/pick-checks-test.ps1' }
      if ($p -in 'tools/checkhashes.py', 'tools/timedrun.py') { Add-Program 'guide'; $plain = $true; $what += "the guide browser's checks" }
    } elseif ($p -like 'pegasus/marketplace/*' -or $p -like 'pegasus/worlds/island/*') {
      $plain = $true   # (items and the island made of them: the test whose Covers line names them opens them)
      if (-not $mine) { $picks.Whole = $true; $what += 'no test covers it: the whole default check' }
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
    } elseif ($p -like 'guidebrowser/worlds/*.ddd' -or
        $p -match '^tools/(mesh-hashes|checkworlds-expected)/[^/]+\.txt$|^tools/behaviour-baseline/[^/]+\.log$') {   # (saved results: their world)
      $n = [IO.Path]::GetFileNameWithoutExtension($p)
      if (-not $there) { $mine += @(Get-Naming $p); $what += 'a guide world, deleted: nothing to compare' }
      elseif (Test-Path -LiteralPath "$Root/guidebrowser/worlds/$n.ddd") { [void]$picks.Conformance.Add($n); $what += "a guide world: conformance of $n" }
      else { $what += 'no guide world of that name: nothing to compare' }
    } elseif ($p -eq 'pegasus/tools/conformance.py' -and $there) {
      Get-ChildItem -LiteralPath "$Root/guidebrowser/worlds" -Filter *.ddd -File | ForEach-Object { [void]$picks.Conformance.Add($_.BaseName) }
      $plain = $true; $what += 'the guide browser comparison: every guide world'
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
    } elseif ($library["$top"] -and $rest) {
      $plain = $true
      if ($rest -eq '.gitignore' -or $rest -like 'examples/*') { $what += 'nothing builds or tests this' }
      elseif ($rest -eq 'killtest.ps1') { [void]$picks.ByHand.Add($p); $what += 'a test run by hand' }
      else {
        if (Test-HasTests $top) {
          [void]$picks.Libs.Add($top); $what += "$top's tests"
        } else { $what += "$top has no tests of its own" }
        if ($rest -notmatch '^(tests/|test\.ps1$)') {
          $users = @(Get-Users $top)
          $unknown = @($users | Where-Object { $_ -eq '?' -or (-not $library[$_] -and -not $programs.ContainsKey($_)) })
          if ($unknown) { $picks.Whole = $true; $what += "who uses $top cannot be told (imports, or a program with no checks): the whole default check" }
          else {
            $used = @($users | Where-Object { $programs.ContainsKey($_) })
            foreach ($u in $used) { Add-Program $programs[$u] }
            $what += if ($used) { "used by $($used -join ', '): build and check" } else { 'no program uses it' }
            # a library that uses this one can break with it, and building the programs does not run its tests
            $tested = @($users | Where-Object { $library[$_] -and (Test-HasTests $_) })
            if ($tested) { foreach ($u in $tested) { [void]$picks.Libs.Add($u) }; $what += "tests of the libraries that use it: $($tested -join ', ')" }
          }
        }
      }
    } elseif ($p -eq 'build.ps1') {
      Add-Program 'guide'; $plain = $true; $what += "the guide browser's build script: its checks"
    } elseif ($p -like 'tools/mesh-hashes-pegasus/*') {
      Add-Program 'guide'; $plain = $true; $what += "saved shapes checkhashes.py reads: the guide browser's checks"
    } elseif ($p -eq 'tools/checkworlds.py') {
      [void]$picks.Build.Add('guide'); [void]$picks.Tests.Add($p); $plain = $true; $what += 'a check of the guide browser: run it'
    } elseif ($p -eq 'tools/check-reference-local.ps1' -or $p -like 'tools/deploy/*') {
      $t = if ($p -like 'tools/deploy/*') { 'tools/deploy/test-deploy.ps1' } else { $p }
      [void]$picks.Tests.Add($t); $plain = $true; $what += "tests: $t"
    } elseif ($p -eq 'pegasus/strip-test.ps1') {
      $plain = $true
      if ($there) {
        [void]$picks.Build.Add('pegasus'); $what += 'a test script'
        $p, 'pegasus/tools/window-away-check.ps1' | ForEach-Object { [void]$picks.Tests.Add($_) }
      } else { $what += 'deleted' }
    } elseif ($p -match $untested) {
      $plain = $true; $what += 'nothing builds or tests this'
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
