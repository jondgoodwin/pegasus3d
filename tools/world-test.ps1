# Tests of tools\world.ps1: a scratch repository holding these scripts and one small world, a scratch bare repository as its origin,
# and a scratch hub with the installed Pegasus and worldlint.exe copied into it. C:\src\pegasus-hub is read, never written.
#   pwsh -NoProfile -File tools\world-test.ps1      (needs an installed Pegasus; exit 0 = every case does as it says)
$ErrorActionPreference = 'Stop'
$env:BROWSER_TURN = '1'   # a build it starts never waits for memory (waitmemory.ps1)
$here =(Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$installed = 'C:\src\pegasus-hub'
if (-not (Test-Path "$installed\pegasus.exe")) { 'FAIL no installed Pegasus (tools\update.ps1)'; exit 1 }
$dir = (New-Item -ItemType Directory -Force (Join-Path $env:TEMP "world-test-$PID")).FullName
$origin = "$dir\origin.git"; $tree = "$dir\tree"; $hub = "$dir\hub"; $other = "$dir\other"
$script:bad = 0
function Write-File([string]$Path, [string]$Text) { New-Item -ItemType Directory -Force (Split-Path $Path) | Out-Null; Set-Content -LiteralPath $Path $Text }
function New-World([string]$Colour, [string]$More = '') {
  @"
world one {
  part floor: box(width: 10, height: 0.1, depth: 10), at: (0, -0.1, 0), material: physical(color: $Colour, roughness: 0.9);
  light sun: sunLight(direction: (-0.4, 0.8, 0.45), color: color(1, 0.95, 0.88), lux: 70000 lux, castsShadow: true);
  $More
  waypoint start, at: (0, 0, 4), facing: (0, 0, -1);
}
"@
}
function Invoke-World([string[]]$A) {
  $script:said = @(& (Get-Process -Id $PID).Path -NoProfile -File "$tree\tools\world.ps1" @A 2>&1 | ForEach-Object { "$_" })
  $script:code = $LASTEXITCODE
}
function Check([string]$Name, [bool]$Ok) {
  if ($Ok) { "ok    $Name" } else { "FAIL  $Name (exit $script:code)"; $script:said | Select-Object -Last 15 | ForEach-Object { "        $_" }; $script:bad++ }
}
function Get-Text([string]$File) { if (Test-Path -LiteralPath $File) { (Get-Content -Raw -LiteralPath $File).Replace("`r", '').TrimEnd() } else { '' } }
$one = 'pegasus\worlds\one.ddd'; $hubOne = "$hub\worlds\one.ddd"
try {
  # ---- the check of the list of worlds (opened.ps1 Test-Directory): a whole path is taken as it stands, not from pegasus\
  . "$here\tools\opened.ps1"
  Write-File "$dir\listed\elsewhere\far.ddd" 'a world'
  Write-File "$dir\listed\pegasus\worlds\directory.txt" "Far | $($dir.Replace('\', '/'))/listed/elsewhere/far.ddd | there"
  $script:said = @(Test-Directory "$dir\listed\pegasus")
  Check 'the list takes a whole path that is there' ($said.Count -eq 0)
  Write-File "$dir\listed\pegasus\worlds\directory.txt" "Gone | $($dir.Replace('\', '/'))/listed/elsewhere/gone.ddd | not there"
  $script:said = @(Test-Directory "$dir\listed\pegasus")
  Check 'and tells of one that is not' ($said.Count -eq 1 -and $said[0] -like 'directory.txt: no world *gone.ddd')
  $far = "$($dir.Replace('\', '/'))/listed/elsewhere/far.ddd"
  Write-File "$dir\listed\pegasus\worlds\directory.txt" "[Home] $far`nFar | $far | there"
  $script:said = @(Test-Directory "$dir\listed\pegasus")
  Check 'the list takes a [Home] that is there' ($said.Count -eq 0)
  Write-File "$dir\listed\pegasus\worlds\directory.txt" "[Home] $($far.Replace('far.ddd', 'gone.ddd'))`nFar | $far | there"
  $script:said = @(Test-Directory "$dir\listed\pegasus")
  Check 'and tells of a [Home] that is not' ($said.Count -eq 1 -and $said[0] -like 'directory.txt: no world *gone.ddd')
  Write-File "$dir\listed\pegasus\worlds\directory.txt" "[Home] $far`n[Home] $far`nFar | $far | there"
  $script:said = @(Test-Directory "$dir\listed\pegasus")
  Check 'and of a second [Home] line' ($said.Count -eq 1 -and $said[0] -like 'directory.txt: a second `[Home`] line*')

  git init -q --bare -b master $origin
  git clone -q $origin $tree 2>$null
  git -C $tree config user.name test; git -C $tree config user.email test@example.invalid; git -C $tree config core.autocrlf false
  foreach ($f in 'tools\world.ps1', 'tools\merge-checks.ps1', 'tools\pick-checks.ps1', 'tools\opened.ps1', 'tools\coneenv.ps1', 'tools\waitmemory.ps1',
    'pegasus\tools\testenv.ps1', 'pegasus\tools\hub-edited.ps1') {
    New-Item -ItemType Directory -Force (Split-Path "$tree\$f") | Out-Null; Copy-Item "$here\$f" "$tree\$f"
  }
  Write-File "$tree\.gitignore" 'build'
  Write-File "$tree\$one" (New-World 'srgb(150, 146, 136)')
  Write-File "$tree\pegasus\worlds\directory.txt" "[Showcase]`nOne | worlds/one.ddd | one floor"
  git -C $tree add -A; git -C $tree commit -q -m start; git -C $tree push -q origin HEAD:master
  New-Item -ItemType Directory -Force "$hub\worlds" | Out-Null
  Copy-Item "$installed\pegasus.exe", "$installed\*.dll" $hub
  Copy-Item "$installed\data", "$installed\fonts" $hub -Recurse
  # the flicker finder, in the scratch hub and in the scratch tree; and the scratch tree's merge-checks takes the scratch hub for the
  # installed one, so that a case can do without the finder whatever this laptop has installed
  $finder = "$here\worldlint\build\release\worldlint.exe", "$installed\worldlint.exe" | Where-Object { Test-Path $_ } | Select-Object -First 1
  if (-not $finder) { 'FAIL no worldlint.exe (congo.py build --release in worldlint)'; exit 1 }
  Copy-Item $finder $hub
  New-Item -ItemType Directory -Force "$tree\worldlint\build\release" | Out-Null
  Copy-Item $finder "$tree\worldlint\build\release"
  $checks = Get-Content -Raw "$tree\tools\merge-checks.ps1"
  Set-Content "$tree\tools\merge-checks.ps1" -NoNewline $checks.Replace("'C:\src\pegasus-hub'", "'$hub'")
  git -C $tree commit -q -a --amend --no-edit; git -C $tree push -q -f origin HEAD:master
  Copy-Item "$tree\$one" $hubOne
  $master = Get-Text $hubOne

  Write-File "$tree\$one" (New-World 'srgb(200, 60, 60)')
  Invoke-World '-Show', '-Hub', $hub
  Check 'shows a good world' ($code -eq 0 -and (Get-Text $hubOne) -eq (Get-Text "$tree\$one") -and ($said -match 'worlds/one\.ddd: clean in .*\.png'))

  $shown = Get-Text $hubOne
  Write-File "$tree\$one" (New-World 'srgb(1, 2, 3)' 'part bad: nothingOfTheKind();')
  Write-File "$tree\pegasus\worlds\new.ddd" (New-World 'srgb(9, 9, 9)')
  Invoke-World '-Show', '-Hub', $hub
  Check 'refuses a broken world and copies nothing' ($code -ne 0 -and (Get-Text $hubOne) -eq $shown -and -not (Test-Path "$hub\worlds\new.ddd"))

  Write-File "$tree\$one" (New-World 'srgb(60, 200, 60)')
  Invoke-World '-Show', '-Hub', $hub
  Check 'shows again over its own copy' ($code -eq 0 -and (Get-Text $hubOne) -eq (Get-Text "$tree\$one") -and (Test-Path "$hub\worlds\new.ddd"))

  Copy-Item $hubOne "$dir\shown.ddd"   # (to the byte: a rewrite would end its lines otherwise, and so be nobody's copy)
  Write-File $hubOne (New-World 'srgb(11, 22, 33)' '// changed in Pegasus')
  $theirs = Get-Text $hubOne
  Write-File "$tree\$one" (New-World 'srgb(60, 60, 200)')
  Invoke-World '-Show', '-Hub', $hub
  Check 'refuses to overwrite what the repository never had' ($code -ne 0 -and (Get-Text $hubOne) -eq $theirs -and ($said -match 'one\.ddd') -and ($said -match 'Copy it into the worktree'))
  Invoke-World '-PutBack', '-Hub', $hub
  Check 'nor does -PutBack' ($code -ne 0 -and (Get-Text $hubOne) -eq $theirs)

  Copy-Item "$dir\shown.ddd" $hubOne
  Invoke-World '-PutBack', '-Hub', $hub
  Check 'puts back' ($code -eq 0 -and (Get-Text $hubOne) -eq $master -and -not (Test-Path "$hub\worlds\new.ddd") -and (Test-Path "$tree\pegasus\worlds\new.ddd"))
  Remove-Item "$tree\pegasus\worlds\new.ddd"

  Write-File "$tree\stray.txt" 'not a world'
  Invoke-World '-Keep', 'a change'
  Check 'refuses to keep when a file outside the two folders changed' ($code -ne 0 -and ($said -match 'refused') -and ($said -match 'stray\.txt') -and (git -C $origin rev-list --count master) -eq '1')
  Remove-Item "$tree\stray.txt"

  # master has moved, in a file of its own
  git clone -q $origin $other 2>$null
  git -C $other config user.name test; git -C $other config user.email test@example.invalid
  Write-File "$other\note.md" 'from another'; git -C $other add -A; git -C $other commit -q -m other; git -C $other push -q origin HEAD:master
  Invoke-World '-Keep', 'a change'
  Check 'keeps: the commit reaches origin, on top of what was there' ($code -eq 0 -and (git -C $origin log -2 --format=%s master) -join ',' -eq 'a change,other')

  # master moves while the checks run (the hook stands for it): the first push is refused, the second goes
  git -C $other pull -q origin master 2>$null
  Write-File "$other\note.md" 'moved during the checks'; git -C $other commit -q -am during; git -C $other push -q origin HEAD:refs/heads/during
  Set-Content "$origin\hooks\pre-receive" -NoNewline "#!/bin/sh`nif [ ! -f hooks/once ]; then touch hooks/once; env -u GIT_QUARANTINE_PATH git update-ref refs/heads/master refs/heads/during; echo moved; exit 1; fi`n"
  Write-File "$tree\$one" (New-World 'srgb(90, 90, 90)')
  Invoke-World '-Keep', 'second'
  Check 'tries once more when master moved under the push' ($code -eq 0 -and (git -C $origin log -2 --format=%s master) -join ',' -eq 'second,during')
  Remove-Item "$origin\hooks\pre-receive"

  git -C $other pull -q origin master 2>$null
  Write-File "$other\$one" (New-World 'srgb(1, 1, 1)'); git -C $other commit -q -am theirs; git -C $other push -q origin HEAD:master
  Write-File "$tree\$one" (New-World 'srgb(2, 2, 2)')
  Invoke-World '-Keep', 'mine'
  Check 'a conflict names the file and pushes nothing' ($code -ne 0 -and ($said -match 'pegasus/worlds/one\.ddd') -and (git -C $origin log -1 --format=%s master) -eq 'theirs')

  # ---- surfaces in one place (opened.ps1 Find-Flicker). A patch at the floor's height has its top and foot in the floor's two planes.
  function New-Patched([string]$Height, [string]$More = '') {
    New-World 'srgb(150, 146, 136)' "part patch: box(width: 1, height: 0.1, depth: 1), at: (0, $Height, 0), material: physical(color: srgb(200, 60, 60), roughness: 0.9);`n  $More"
  }
  # both trees' branch and master at one world, and the hub with it
  function Set-Master([string]$Text) {
    git -C $tree fetch -q origin; git -C $tree reset -q --hard origin/master
    Write-File "$tree\$one" $Text
    git -C $tree commit -q --allow-empty -am base; git -C $tree push -q origin HEAD:master
    Copy-Item "$tree\$one" $hubOne
  }
  function Get-Master { git -C $origin rev-parse master }
  function Test-Silent { -not ($script:said -match 'flicker') }

  Set-Master (New-World 'srgb(150, 146, 136)')
  Write-File "$tree\$one" (New-Patched '-0.1')
  Invoke-World '-Show', '-Hub', $hub
  Check '-Show copies a flickering patch and names the pair' ($code -eq 0 -and (Get-Text $hubOne) -eq (Get-Text "$tree\$one") -and
    ($said -match 'flicker: (floor|patch) / (floor|patch), both facing \+y, .*cm2 at .*5 mm to 2 cm') -and ($said -match '-Keep will refuse'))
  $before = Get-Master
  Invoke-World '-Keep', 'a patch'
  Check '-Keep refuses it and pushes nothing' ($code -ne 0 -and ($said -match 'merge-checks: FAIL at flicker') -and (Get-Master) -eq $before)

  Set-Master (New-World 'srgb(150, 146, 136)')
  Write-File "$tree\$one" (New-Patched '-0.095')
  Invoke-World '-Show', '-Hub', $hub
  $quiet = $code -eq 0 -and (Test-Silent)
  Invoke-World '-Keep', 'raised'
  Check 'a patch raised 5 mm: neither says anything' ($quiet -and $code -eq 0 -and (Test-Silent))

  Set-Master (New-Patched '-0.1')
  Write-File "$tree\$one" (New-Patched '-0.1' 'part post: box(width: 0.2, height: 1, depth: 0.2), at: (3, 0.5, 3), material: physical(color: srgb(9, 9, 9), roughness: 0.9);')
  Invoke-World '-Show', '-Hub', $hub
  $quiet = $code -eq 0 -and (Test-Silent)
  Invoke-World '-Keep', 'a post'
  Check 'a pair master already has: neither says anything' ($quiet -and $code -eq 0 -and (Test-Silent))

  Set-Master (New-World 'srgb(150, 146, 136)')
  Write-File "$tree\$one" (New-Patched '-0.1' '// Hidden: patch / floor, for the test')
  $before = Get-Master
  Invoke-World '-Keep', 'hidden'
  Check 'a Hidden line lets the pair through' ($code -eq 0 -and (Test-Silent) -and (Get-Master) -ne $before)

  Set-Master (New-World 'srgb(150, 146, 136)')
  Remove-Item "$hub\worldlint.exe", "$tree\worldlint\build\release\worldlint.exe"
  Write-File "$tree\$one" (New-Patched '-0.1')
  $before = Get-Master
  Invoke-World '-Keep', 'unchecked'
  Check 'with no worldlint.exe it says so and keeps' ($code -eq 0 -and ($said -match 'flicker: not checked, no worldlint\.exe') -and (Get-Master) -ne $before)
} finally { Remove-Item -Recurse -Force $dir -ErrorAction SilentlyContinue }
if ($script:bad) { "world-test: $($script:bad) FAILED"; exit 1 }
'world-test: PASS'
exit 0
