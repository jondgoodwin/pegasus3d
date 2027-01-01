# Which checks a change needs. Get-CheckPicks takes the changed paths (relative to the tree, either slash) and the tree's root, reads the
# tree's files and returns what to run; it runs nothing. Dot-sourced by merge-checks.ps1 (-Since) and pick-checks-test.ps1.
# A merge runs what is close to the change; the full run (-Full) runs everything. So a file that many scripts cover ($wide or more: the
# simulation, the renderer) picks none of them, or nearly every change would run nearly every script; and a library's change runs its
# own tests and builds the programs people run, not the tests of the libraries that use it, the linter's or the guide browser.
# No list of worlds or tests is kept: the paths say what a file is, and the files say the rest. A line in a script's first 10 lines:
#   # Covers: <path>, <path>   the script tests these files (a path may use *); they pick it
#   # By hand: <why>           the script is never run from here (a *live-test* needs no such line)
# A kind of file not named below picks the whole default merge check, so a new kind is one more branch in Get-CheckPicks.
# A world file (pegasus\worlds, pegasus\marketplace) picks the worlds that use it, directly or through another file, and never the
# whole check. A change of world files only compiles no Pegasus: the installed program opens them (merge-checks.ps1).
# Has this package tests of its own? (merge-checks.ps1 -Full asks too)
function Test-PackageTests([string]$Root, [string]$lib) { (Test-Path -LiteralPath "$Root/$lib/test.ps1") -or (Test-Path -LiteralPath "$Root/$lib/tests") }
function Get-CheckPicks([string[]]$Changed, [string]$Root) {
  function Test-HasTests([string]$lib) { Test-PackageTests $Root $lib }
  $new = { , [Collections.Generic.SortedSet[string]]::new([StringComparer]::OrdinalIgnoreCase) }
  # Whole: today's default merge check. Worlds: world files to open (from pegasus\). Conformance: guidebrowser\worlds names to compare.
  # Installed: only world files changed. Directory: check worlds\directory.txt. Uses: the picked scripts that run pegasus.exe.
  # Tests: scripts to run. ByHand: scripts a person runs. Libs: libraries whose own tests to run. Checks: programs whose --checks
  # to run. Build: the programs to build. Why: the lines to print.
  $picks = [pscustomobject]@{ Whole = $false; Worlds = & $new; Conformance = & $new; Tests = & $new; ByHand = & $new; Libs = & $new
    Checks = & $new; Build = & $new; Uses = & $new; Installed = $false; Directory = $false; Why =[Collections.Generic.List[string]]::new() }
  $paths = @($Changed | Where-Object { $_ } | ForEach-Object { $_.Replace('\', '/') } | Sort-Object -Unique)
  $picks.Installed = $paths.Count -gt 0 -and -not @($paths -notmatch '^pegasus/(worlds|marketplace)/').Count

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
  $wide = 4   # a file this many scripts cover picks none of them
  # Which world files use which, paths from pegasus\. A path a world file writes starts at that file's own folder, ".ddd" added when
  # it has no ending (conescript\src\imports.cone). Any quoted text that could be such a path counts, in comments too: one world too
  # many costs seconds, a missed one merges unopened.
  $users = @{}; $texts = @{}   # file -> the files that name it; .ddd file -> its text
  $mapped = @{ done = $false }
  function Resolve-Place([string]$folder, [string]$written) {
    $out = [Collections.Generic.List[string]]::new()
    foreach ($s in "$folder/$written" -split '[\\/]') {
      if ($s -eq '..') { if (-not $out.Count) { return }; $out.RemoveAt($out.Count - 1) } elseif ($s -and $s -ne '.') { $out.Add($s) }
    }
    if ($out.Count) { $place = $out -join '/'; if ($out[$out.Count - 1].Contains('.')) { $place } else { "$place.ddd" } }
  }
  # the worlds to open for a changed file (a path from pegasus\), itself among them when it is one
  function Get-Worlds([string]$rel) {
    if (-not $mapped.done) {
      $mapped.done = $true
      $base = (Get-Item -LiteralPath "$Root/pegasus").FullName
      foreach ($f in @(Get-ChildItem -LiteralPath "$base/worlds", "$base/marketplace" -Filter *.ddd -Recurse -File -ErrorAction SilentlyContinue)) {
        $from = $f.FullName.Substring($base.Length + 1).Replace('\', '/')
        $texts[$from] = [IO.File]::ReadAllText($f.FullName)
        foreach ($m in [regex]::Matches($texts[$from], '"([^"\r\n]+)"')) {
          $w = $m.Groups[1].Value
          if ($w.Contains(':')) { continue }
          # (from its own folder, or written from pegasus\)
          foreach ($to in (Resolve-Place ($from -replace '/[^/]*$') $w), (Resolve-Place '' $w)) {
            if ($to) { if (-not $users[$to]) { $users[$to] = @{} }; $users[$to][$from] = $true }
          }
        }
      }
    }
    $reach = [Collections.Generic.List[string]]::new(); $reach.Add($rel)
    # uses no file writes: a state file goes by its world's name; the program itself reads sounds\ beside a world whose pieces glide
    if ($rel -match '^(.+)\.state\.ddd$') { $reach.Add("$($Matches[1]).ddd") }
    if ($rel -like 'worlds/sounds/*') { $texts.Keys | Where-Object { $texts[$_] -match 'worldState\(' } | ForEach-Object { $reach.Add($_) } }
    for ($i = 0; $i -lt $reach.Count; $i++) {
      if ($users[$reach[$i]]) { foreach ($u in $users[$reach[$i]].Keys) { if ($reach -notcontains $u) { $reach.Add($u) } } }
    }
    # a world says so; one broken so that it no longer does is still known by where it is. A template file is not a world
    # (Pegasus refuses to open one): the worlds that import it open it
    $reach | Where-Object { $texts.ContainsKey($_) -and $_ -notlike '*.state.ddd' -and
      ($texts[$_] -match '(?m)^\s*world\s+\w' -or
        ($_ -match '^worlds/[^/]+$|^worlds/(.+/)?([^/]+)/\2\.ddd$|/try/try\.ddd$' -and $texts[$_] -notmatch '(?m)^template\s+\w')) } | Sort-Object
  }

  # the tests whose text names this file (a fixture in a folder of its own: or the folder)
  function Get-Naming([string]$p) {
    $names = @(($p -split '/')[-1]) + @(if ($p -match '^pegasus/tools/fixtures/([^/]+)/') { $Matches[1] })
    $rx = '(?<![\w.-])(' + (($names | ForEach-Object { [regex]::Escape($_) }) -join '|') + ')(?![\w-])'
    $tests | Where-Object { $_.Path -ne $p -and $_.Text -match $rx }
  }

  $machinery = 'tools/merge-checks.ps1', 'tools/pick-checks.ps1', 'tools/opened.ps1','tools/coneenv.ps1', 'pegasus/tools/testenv.ps1', 'tools/checkhashes.py',
    'tools/timedrun.py'
  # paths nothing builds or tests: the old C++ program and its files, lanes' own scripts, benches and tools run by hand
  $untested = '^(src/|(build-w\d+|mutant-(lib|w\d+))\.ps1$|pegasus3d\.(vcxproj|conf)$|resources\.rc$|pegicon2\.ico$|\.git(ignore|attributes)$)',
    '^(guidebrowser/(tools|testdocs|webdocs)|browser/(server|shots|tools)|tools/(release|interpbench|meshhash|meshprobe|scryptbench|nativecheck))/',
    '^(browser/\.git|tools/behaviour-logs\.py$)' -join '|'
  foreach ($p in $paths) {
    if ($p -match '\.md$|(^|/)doc/|^examples/|(^|/)(COPYRIGHT|LICENSE|ICONS-CREDIT\.txt)$') { $picks.Why.Add("${p}: a document: nothing to run"); continue }
    $there = Test-Path -LiteralPath "$Root/$p" -PathType Leaf
    $mine = @($tests | Where-Object { $c = $_.Covers; @($c | Where-Object { $p -like $_ }).Count })   # this path's test scripts
    $what = @()
    if ($mine.Count -ge $wide -and $p -notmatch '^pegasus/(worlds|marketplace)/') {
      $what += "$($mine.Count) scripts cover it: left to the full run"; $mine = @()
    }
    $top, $rest = $p -split '/', 2
    $plain = $false   # a rule that says all there is to say: no "no test of its own"
    if ($p -like 'pegasus/tools/*') { [void]$picks.Tests.Add('pegasus/tools/window-away-check.ps1') }
    if ($p -in $machinery -or $p -eq 'tools/pick-checks-test.ps1') {
      $picks.Whole = $true; $what += 'the check machinery: the whole default check'
      if ($p -like 'tools/pick-checks*') { [void]$picks.Tests.Add('tools/pick-checks-test.ps1'); $what += 'tools/pick-checks-test.ps1' }
      if ($p -in 'tools/checkhashes.py', 'tools/timedrun.py') { Add-Program 'guide'; $plain = $true; $what += "the guide browser's checks" }
    } elseif ($p -match '^pegasus/(worlds|marketplace)/') {
      $plain = $true
      $open = @(Get-Worlds $p.Substring('pegasus/'.Length))
      # directory.txt and the pictures it shows: its lines are checked, and no test of the file's own is run
      $list = $p -eq 'pegasus/worlds/directory.txt' -or $p -like 'pegasus/worlds/*.preview.png'
      if ($list) { $picks.Directory = $true; $mine = @(); $what += 'check worlds/directory.txt' }
      elseif ($p -like 'pegasus/worlds/*' -and $p -notlike '*.ddd' -and -not $open) {
        $mine = @($mine | Where-Object { $_.Covers -contains $p })   # nothing uses it: a test of pegasus/worlds/* has nothing to read
      }
      foreach ($w in $open) { [void]$picks.Worlds.Add($w); $mine += @($tests | Where-Object { $c = $_.Covers; @($c | Where-Object { "pegasus/$w" -like $_ }).Count }) }
      if (-not $there -and -not $list) { $mine += @(Get-Naming $p) }
      if ($open) { $what += "open $(@($open -replace '^worlds/|\.ddd$') -join ', ')" }
      elseif (-not $there) { $what += 'deleted: no world to open' }
      elseif (-not $list -and -not $mine) { $what += 'no world uses it: nothing to run' }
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
    } elseif ($top -eq 'worldlint') {
      $plain = $true; [void]$picks.Tests.Add('worldlint/test.ps1'); $what += 'tests: worldlint/test.ps1'
    } elseif ($library["$top"] -and $rest) {
      $plain = $true
      if ($rest -eq '.gitignore' -or $rest -like 'examples/*') { $what += 'nothing builds or tests this' }
      elseif ($rest -eq 'killtest.ps1') { [void]$picks.ByHand.Add($p); $what += 'a test run by hand' }
      else {
        if (Test-HasTests $top) {
          [void]$picks.Libs.Add($top); $what += "$top's tests"
        } else { $what += "$top has no tests of its own" }
        if ($rest -notmatch '^(tests/|test\.ps1$)') {
          $packages = @(Get-Users $top)   # (not $users: that is which file uses which world)
          $unknown = @($packages | Where-Object { $_ -eq '?' -or (-not $library[$_] -and -not $programs.ContainsKey($_) -and $_ -ne 'worldlint') })
          if ($unknown) { $picks.Whole = $true; $what += "who uses $top cannot be told (imports, or a program with no checks): the whole default check" }
          else {
            $used = @($packages | Where-Object { $programs.ContainsKey($_) })
            $built = @($used | Where-Object { $_ -ne 'guidebrowser' })
            foreach ($u in $built) { Add-Program $programs[$u] }
            $what += if ($built) { "used by $($built -join ', '): build and check" } else { 'no program people run uses it' }
          }
        }
      }
    } elseif ($p -eq 'build.ps1') {
      Add-Program 'guide'; $plain = $true; $what += "the guide browser's build script: its checks"
    } elseif ($p -like 'tools/mesh-hashes-pegasus/*') {
      Add-Program 'guide'; $plain = $true; $what += "saved shapes checkhashes.py reads: the guide browser's checks"
    } elseif ($p -eq 'tools/checkworlds.py') {
      [void]$picks.Build.Add('guide'); [void]$picks.Tests.Add($p); $plain = $true; $what += 'a check of the guide browser: run it'
    } elseif ($p -in 'tools/world.ps1', 'tools/world-test.ps1') {
      [void]$picks.Tests.Add('tools/world-test.ps1'); $plain = $true; $what += 'tests: tools/world-test.ps1'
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

  if ($picks.Worlds.Count -and -not $picks.Installed -or $picks.Conformance.Count) { [void]$picks.Build.Add('pegasus') }
  if ($picks.Conformance.Count) { [void]$picks.Build.Add('guide') }
  if ($picks.Whole) {
    'pegasus', 'server', 'accountservice' | ForEach-Object { [void]$picks.Build.Add($_) }
    'pegasus', 'server' | ForEach-Object { [void]$picks.Checks.Add($_) }
  }
  foreach ($t in $scripts | Where-Object { $picks.Tests.Contains($_.Path) -and $_.Path -match '\.ps1$' -and $_.Path -notmatch '-check\.' }) {
    if ($t.Text -match 'pegasus\.exe') { [void]$picks.Uses.Add($t.Path); if (-not $picks.Installed) { [void]$picks.Build.Add('pegasus') } }
    if ($t.Text -match 'pegasusserver\.exe|pegasus-server') { [void]$picks.Build.Add('server') }
    if ($t.Text -match 'accountservice') { [void]$picks.Build.Add('accountservice') }
  }
  $picks
}
