# Tests of tools\pick-checks.ps1, because a wrong pick fails silently (a change then merges unchecked). A small tree of its own in
# the temp folder, in this process. Run: pwsh -NoProfile -File tools\pick-checks-test.ps1   (exit 0 = every rule picks as it says)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'pick-checks.ps1')
$tree = Join-Path ([IO.Path]::GetTempPath()) "pick-checks-test-$PID"
function Add-File([string]$Path, [string]$Text = '') { $f = Join-Path $tree $Path; New-Item -ItemType Directory -Force (Split-Path $f) | Out-Null; Set-Content -LiteralPath $f $Text }
Add-File 'pegasus/worlds/a.ddd' 'world a { textured(by: imageFile("textures/t.png")) }'
Add-File 'pegasus/worlds/b.ddd' 'world b { worldState(file: "b.state.ddd"); }'
Add-File 'pegasus/worlds/textures/t.png'
Add-File 'pegasus/worlds/directory.txt'
Add-File 'guidebrowser/worlds/g.ddd'
Add-File 'tools/mesh-hashes/g.txt'
Add-File 'pegasus/tools/a-test.ps1' "# Covers: pegasus/worlds/a.ddd`n& pegasus.exe tools\fixtures\f.ddd"
Add-File 'pegasus/tools/b-test.ps1' "& pegasus.exe; & pegasus-server.exe; helper.py"
Add-File 'pegasus/tools/x-live-test.ps1' 'f.ddd'
Add-File 'pegasus/tools/slow-test.ps1' "# Covers: pegasus/worlds/b.ddd`n# By hand: needs a person"
Add-File 'pegasus/tools/window-away-check.ps1'
Add-File 'pegasus/tools/helper.py'
Add-File 'pegasus/tools/alone.py'
Add-File 'pegasus/tools/fixtures/f.ddd'
Add-File 'accountservice/door-mail-test.ps1'
# packages: base is used by mid and core (so by pegasus, the guide browser and the server), auth by the account service only
function Add-Package([string]$Name, [string]$Imports, [string]$Output = 'library') {
  Add-File "$Name/congo.toml" "[package]`nname = `"$Name`"`noutput = `"$Output`""; Add-File "$Name/src/$Name.cone" $Imports
}
Add-Package 'base' 'import stdio use *;'
Add-Package 'mid' "// import auth;`nimport    base   use *;   // import core"
Add-Package 'core' 'pub import base.part use Thing;'
Add-Package 'auth' 'import libc;'
Add-Package 'pegasus' 'import libc; import mid use * but X;' 'executable'
Add-Package 'pegasusserver' 'import core;' 'executable'
Add-Package 'accountservice' 'import auth use *' 'executable'
Add-Package 'guidebrowser' 'pub import mid;' 'executable'
Add-Package 'browser' 'import base;' 'executable'
Add-File 'base/tests/t.cone' 'import auth;'
Add-File 'mid/tests/t.cone'
Add-File 'core/test.ps1'
Add-File 'auth/tests/t.cone' 'import base;'
Add-Package 'lone' ''
# over uses deep through between; only over has tests
Add-Package 'deep' ''; Add-Package 'between' 'import deep;'; Add-Package 'over' 'import between;'; Add-File 'over/test.ps1'
Add-File 'tools/behaviour-baseline/g.log'
Add-File 'tools/checkworlds-expected/nosuch.txt'

$script:bad = 0
# the picks as one line, empty parts left out
function Format-Picks($p) {
  @(if ($p.Whole) { 'whole' }
    if ($p.Installed) { 'installed' }
    if ($p.Directory) { 'directory' }
    foreach ($k in 'Worlds', 'Conformance', 'Tests', 'ByHand', 'Libs', 'Checks', 'Build') { if ($p.$k.Count) { "$k=$(@($p.$k | ForEach-Object { if ($k -eq 'Worlds') { $_ -replace '^worlds/|\.ddd$' } else { ($_ -split '/')[-1] } }) -join ',')" } }) -join ' '
}
function Check([string]$Name, [string[]]$Changed, [string]$Want) {
  $got = Format-Picks (Get-CheckPicks $Changed $tree)
  if ($got -ceq $Want) { "ok    $Name" } else { "FAIL  ${Name}: picked '$got', expected '$Want'"; $script:bad++ }
}
$all = 'Checks=pegasus,server Build=accountservice,pegasus,server'
Check 'no change picks nothing' @() ''
Check 'documents pick nothing' @('README.md', 'pegasus/doc/x.txt', 'examples/old.acn', 'LICENSE') ''
# world files only: Pegasus is not built for them
Check 'a world with a test' @('pegasus\worlds\a.ddd') 'installed Worlds=a Tests=a-test.ps1'
Check 'a state file opens its world; its test is by hand' @('pegasus/worlds/b.state.ddd', 'pegasus/worlds/b.ddd') 'installed Worlds=b ByHand=slow-test.ps1'
Check 'a texture opens the worlds that name it' @('pegasus/worlds/textures/t.png') 'installed Worlds=a Tests=a-test.ps1'
Check 'a deleted picture nothing names' @('pegasus/worlds/textures/gone.png', 'pegasus/worlds/textures/t.png') 'installed Worlds=a Tests=a-test.ps1'
Check 'directory.txt: its lines only' @('pegasus/worlds/directory.txt') 'installed directory'
Check 'a preview picture: the same' @('pegasus/worlds/a.preview.png') 'installed directory'
Add-File 'pegasus/tools/w-test.ps1' "# Covers: pegasus/worlds/*`n& worldlint.exe"
Check 'a file nothing uses runs nothing, though a test covers every world file' @('pegasus/worlds/textures/gone.png', 'pegasus/worlds/directory.txt') 'installed directory'
Remove-Item -LiteralPath "$tree/pegasus/tools/w-test.ps1"
Check 'a change beyond world files builds Pegasus as ever' @('pegasus/worlds/a.ddd', 'pegasus/src/pegasus.cone') 'Worlds=a Tests=a-test.ps1 Checks=pegasus Build=pegasus'
# worlds in folders and marketplace items use one another by relative paths
Add-File 'pegasus/marketplace/shop.ddd' 'import "shop/chair/chair";'
Add-File 'pegasus/marketplace/shop/chair/chair.ddd' 'template chair { import "../leg"; textured(by: imageFile("textures/wood.png")) }'
Add-File 'pegasus/marketplace/shop/leg.ddd' 'template leg { }'
Add-File 'pegasus/marketplace/shop/chair/try/try.ddd' 'world tryChair { import "../chair"; }'
Add-File 'pegasus/worlds/sub/deep.ddd' 'world deep { import "../../marketplace/shop"; }'
Add-File 'pegasus/worlds/other.ddd' 'world other { }'
$chair = 'installed Worlds=marketplace/shop/chair/try/try,sub/deep'
Check 'a file used through others: every world at the end, folders included' @('pegasus/marketplace/shop/leg.ddd') $chair
Check 'a picture an item names' @('pegasus/marketplace/shop/chair/textures/wood.png') $chair
Remove-Item -LiteralPath "$tree/pegasus/marketplace/shop/leg.ddd"
Check 'a deleted file still used' @('pegasus/marketplace/shop/leg.ddd') $chair
# (the library is read first, by the order of the paths: what uses it must not take the place of which world uses which file)
Add-Package 'accounts' ''; Add-File 'accounts/src/x.cone'
Add-File 'pegasus/marketplace/outdoors.ddd' 'template bench { }'; Add-File 'pegasus/worlds/park.ddd' 'world park { import "../marketplace/outdoors"; }'
Check 'a library file with a world file picks the worlds the world file alone does' @('accounts/src/x.cone', 'pegasus/marketplace/outdoors.ddd') 'Worlds=park Build=pegasus'
Add-File 'pegasus/marketplace/shop/leg.ddd' 'template leg { }'
Check 'a guide world' @('guidebrowser/worlds/g.ddd') 'Conformance=g Build=guide,pegasus'
Add-File 'pegasus/tools/conformance.py'
Check 'the comparison script: every guide world' @('pegasus/tools/conformance.py') 'Conformance=g Tests=window-away-check.ps1 Build=guide,pegasus'
Check 'a guide world with its saved shapes' @('guidebrowser/worlds/g.ddd', 'tools/mesh-hashes/g.txt') 'Conformance=g Build=guide,pegasus'
Check 'a test script runs itself' @('pegasus/tools/b-test.ps1') 'Tests=b-test.ps1,window-away-check.ps1 Build=pegasus,server'
Check 'a helper: the tests that name it' @('pegasus/tools/helper.py') 'Tests=b-test.ps1,window-away-check.ps1 Build=pegasus,server'
Check 'a helper no test names' @('pegasus/tools/alone.py') 'Tests=window-away-check.ps1'
Check 'a fixture, with a live test by hand' @('pegasus/tools/fixtures/f.ddd') 'Tests=a-test.ps1,window-away-check.ps1 ByHand=x-live-test.ps1 Build=pegasus'
Check 'a marketplace item nothing uses' @('pegasus/marketplace/s/i/i.ddd') 'installed'
Add-File 'pegasus/tools/m-test.ps1' "# Covers: pegasus/marketplace/*, pegasus/worlds/island/*`n& pegasus.exe"
Check 'a marketplace item, or the island made of them: their test, not the whole check' @('pegasus/marketplace/s/i/i.ddd', 'pegasus/marketplace/s/i/picture.png', 'pegasus/worlds/island/island.ddd') 'installed Tests=m-test.ps1'
Check 'an unknown path' @('pegasus/new-thing.txt') "whole $all"
$acct = 'approved-live-test.ps1,device-live-test.ps1,register-live-test.ps1'
Check 'pegasus source' @('pegasus/src/pegasus.cone') 'Checks=pegasus Build=pegasus'
Check 'its data, fonts and build files too' @('pegasus/data/x.map', 'pegasus/fonts/f.ttf', 'pegasus/congo.toml', 'pegasus/build.ps1') 'Checks=pegasus Build=pegasus'
Check 'server source' @('pegasusserver/src/s.cone') 'Checks=server Build=server'
Check 'account service source' @('accountservice/src/a.cone') "Tests=$acct Build=accountservice"
Check 'an account test runs itself' @('accountservice/door-mail-test.ps1') 'Tests=door-mail-test.ps1 Build=accountservice'
Check 'its fake relay' @('accountservice/tools/fake-smtp.py') 'Tests=door-mail-test.ps1 Build=accountservice'
Check 'guide browser source' @('guidebrowser/src/g.cone') 'Tests=checkhashes.py Build=guide'
Check 'a guide shim' @('guidebrowser/shim/deskshim.c') 'Tests=checkhashes.py Build=guide'
Check 'island browser source' @('browser/src/b.cone') 'Checks=browser Build=browser'
Add-File 'pegasus/worlds/figure.ddd' "// a part to import`ntemplate figure { }"
Add-File 'pegasus/worlds/figure-look.ddd' 'world figureLook { import "figure"; }'
Check 'a template beside the worlds: the worlds that import it, not itself' @('pegasus/worlds/figure.ddd') 'installed Worlds=figure-look'
Check 'a library: its own tests, and the programs people run that use it, through another library too (never the guide or island browser)' @('base/src/b.cone') 'Libs=base Checks=pegasus,server Build=pegasus,server'
Check 'a library used by one program' @('auth/src/a.cone') "Tests=$acct Libs=auth Build=accountservice"
Check 'a library used through a third: the tests of the one at the end wait for the full run' @('deep/src/d.cone') ''
foreach ($n in 1..4) { Add-File "pegasus/tools/wide$n-test.ps1" "# Covers: pegasus/src/hub.cone$(if ($n -lt 4) { ', pegasus/src/narrow.cone' })`n& pegasus.exe" }
Check 'a file four scripts cover picks none of them' @('pegasus/src/hub.cone') 'Checks=pegasus Build=pegasus'
Check 'one that three cover picks them, beside it too' @('pegasus/src/hub.cone', 'pegasus/src/narrow.cone') 'Tests=wide1-test.ps1,wide2-test.ps1,wide3-test.ps1 Checks=pegasus Build=pegasus'
Check 'a changed script runs, though the file it covers picks none' @('pegasus/src/hub.cone', 'pegasus/tools/wide4-test.ps1') 'Tests=wide4-test.ps1,window-away-check.ps1 Checks=pegasus Build=pegasus'
Remove-Item "$tree/pegasus/tools/wide*-test.ps1"
Check 'a library test or test.ps1: its tests only' @('base/tests/t.cone', 'core/test.ps1') 'Libs=base,core'
Check 'a library nothing uses, with no tests' @('lone/congo.toml') ''
Check 'leftovers pick nothing' @('mutant-w1.ps1', 'build-w2.ps1', 'src/x.cpp', 'pegasus3d.vcxproj', '.gitignore', 'tools/release/release.ps1', 'browser/shots/a.png', 'base/examples/e.cone', 'guidebrowser/tools/x.py') ''
Check 'what checkhashes reads, and itself' @('tools/mesh-hashes-pegasus/tree.txt') 'Tests=checkhashes.py Build=guide'
Check 'saved results of a guide world' @('tools/behaviour-baseline/g.log', 'tools/checkworlds-expected/nosuch.txt') 'Conformance=g Build=guide,pegasus'
Check 'the deploy scripts' @('tools/deploy/units/x.service') 'Tests=test-deploy.ps1'
Add-File 'odd/congo.toml' 'output = "library"'; Add-File 'odd/src/o.cone' 'import "base";'
Check 'an import that cannot be read' @('base/src/b.cone') "whole Libs=base $all"
Add-File 'odd/src/o.cone' 'import libc;'
Add-Package 'newprogram' 'import base;' 'executable'
Check 'used by a program with no checks' @('base/src/b.cone') "whole Libs=base $all"
Check 'the world script' @('tools/world.ps1') 'Tests=world-test.ps1'
Check 'the picker itself' @('tools/pick-checks.ps1') "whole Tests=pick-checks-test.ps1 $all"
Check 'testenv is machinery' @('pegasus/tools/testenv.ps1') "whole Tests=window-away-check.ps1 $all"
Check 'a mixed change: nothing lowers the whole check' @('README.md', 'conescript/src/x.cone', 'pegasus/worlds/a.ddd', 'guidebrowser/worlds/g.ddd') "whole Worlds=a Conformance=g Tests=a-test.ps1 Checks=pegasus,server Build=accountservice,guide,pegasus,server"
Remove-Item -LiteralPath $tree -Recurse -Force

# The real tree's scripts, because a script nothing picks, or a Covers path that names no file, is never noticed: each test script
# says in its first 10 lines what picks it (# Covers:) or that a person runs it (# By hand:, or a *live-test*), and each path names a file.
$root = Split-Path $PSScriptRoot
function Test-Covered([string]$path) {   # as the picker matches: -like, so * spans folders
  if (-not $path.Contains('*')) { return Test-Path -LiteralPath "$root/$path" -PathType Leaf }
  $folder = $path.Substring(0, $path.IndexOf('*')) -replace '[^/]*$'
  [bool]@(Get-ChildItem -LiteralPath "$root/$folder" -Recurse -File -ErrorAction SilentlyContinue |
    Where-Object { $_.FullName.Substring($root.Length + 1).Replace('\', '/') -like $path }).Count
}
foreach ($s in Get-ChildItem -LiteralPath "$root/pegasus/tools" -File | Where-Object Extension -in '.ps1', '.py', '.bat') {
  $head = @(Get-Content -LiteralPath $s.FullName -TotalCount 10)
  $covers = @($head | ForEach-Object { if ($_ -match '^\s*#\s*Covers:\s*(.+)$') { $Matches[1] -split ',' | ForEach-Object { $_.Trim().Replace('\', '/') } } })
  if ($s.Name -like '*-test.ps1' -and $s.Name -notlike '*live-test*' -and -not $covers -and -not @($head -match '^\s*#\s*By hand:').Count) {
    "FAIL  pegasus/tools/$($s.Name): no '# Covers:' or '# By hand:' line in its first 10 lines"; $script:bad++
  }
  foreach ($c in $covers) { if (-not (Test-Covered $c)) { "FAIL  pegasus/tools/$($s.Name): Covers '$c', which matches no file"; $script:bad++ } }
}
if ($script:bad) { "pick-checks-test: $($script:bad) FAILED"; exit 1 }
'pick-checks-test: ok'
exit 0
