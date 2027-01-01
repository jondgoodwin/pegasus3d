# Covers: conescript/src/species.cone, partbuild/src/plantpiece.cone, pegasuscore/src/worldimage.cone, pegasuscore/src/meshcache.cone
# W743, driven: `species` and `plant` in a world. The manual's maple and daisy load; equal species and seed share meshes, under one
# name or two, and another seed does not; a second start reads them from the cache; a library of one species changes both worlds
# that import it; a click on a plant's bark or leaf runs its handler once; a refused plant is told once, by its own name, here and
# in worldlint; and a client of a shared world builds the meshes the server's world shows locally.
# W745, by pictures at two moments: leaves with flutter: move, from the cache too; the trunk, a box of the leaf's own named
# material and a tree without flutter: don't.
#   pwsh tools\plant-test.ps1 [-Keep DIR]
# Needs pegasus.exe, pegasusserver.exe and worldlint.exe built (release).
param([string]$Keep = '')
$here = Split-Path -Parent $PSCommandPath
. (Join-Path $here 'testenv.ps1')
$exe = (Resolve-Path (Join-Path $here '..\build\release\pegasus.exe')).Path
$serverExe = (Resolve-Path (Join-Path $here '..\..\pegasusserver\build\release\pegasusserver.exe')).Path
$lintDir = (Resolve-Path (Join-Path $here '..\..\worldlint')).Path
$lintExe = Join-Path $lintDir 'build\release\worldlint.exe'
if (-not (Test-Path $lintExe)) {     # a tree that has built only the browser and the server
  Push-Location $lintDir
  python "$snap\tools\congo\congo.py" build --release 2>&1 | Select-Object -Last 5 | ForEach-Object { Write-Host $_ }
  Pop-Location
}
$dir = Join-Path $env:TEMP "plant-test-$PID"
if ($Keep) { $dir = $Keep }
$null = New-Item -ItemType Directory -Force $dir
$dir = (Resolve-Path $dir).Path
$env:PEGASUS_BROWSER_FILE = Join-Path $dir 'browser.txt'
$env:PEGASUS_MESH_HASHES = '1'

$failed = 0
function Check($what, $good) { if ($good) { Write-Output "PASS $what" } else { Write-Output "FAIL $what"; $script:failed++ } }
function Save($path, $text) {
  $full = Join-Path $dir $path
  $null = New-Item -ItemType Directory -Force (Split-Path $full)
  [IO.File]::WriteAllText($full, $text.Replace("`r`n", "`n") + "`n")
  $full
}
function Count($text, $pattern) { [regex]::Matches($text, $pattern).Count }
function Hashes($text) { @($text -split "`r?`n" | Where-Object { $_ -match '^meshhash \S+ \d+$' } | ForEach-Object { ($_ -split ' ')[2] } | Sort-Object -Unique) -join ' ' }
function Open-World($world, $run, [string[]]$more = @(), [int]$steps = 200, $cache = $run) {
  $env:PEGASUS_MESH_CACHE = Join-Path $dir "cache-$cache"
  if ($steps -gt 0) { $more += @('--steps', "$steps") }     # (a shot ends the run by itself)
  $out = & $exe --world $world --no-audio @more 2>&1 | Out-String
  Set-Content -Path (Join-Path $dir "$run.txt") -Value $out
  [pscustomobject]@{ out = $out; code = $LASTEXITCODE
    keys = if ($out -match '(\d+) distinct mesh keys') { [int]$Matches[1] } else { -1 }
    lost = if ($out -match 'after the builds: (\d+) parts left out') { [int]$Matches[1] } else { -1 }
    built = if ($out -match 'mesh cache: (\d+) hits, (\d+) built') { [int]$Matches[2] } else { -1 }
    hits = if ($out -match 'mesh cache: (\d+) hits') { [int]$Matches[1] } else { -1 }
    hashes = Hashes $out }
}

$materials = @'
  folder materials {
    material bark: physical(color: srgb(98, 70, 48), roughness: 0.85);
    material leaf: physical(color: srgb(170, 60, 30), roughness: 0.6);
    material green: physical(color: srgb(70, 120, 40), roughness: 0.7);
    material white: physical(color: srgb(240, 240, 235), roughness: 0.6);
    material yellow: physical(color: srgb(235, 190, 40), roughness: 0.6);
  }
'@
$tail = @'
  part floor: box(width: 40 m, height: 0.1 m, depth: 40 m), material: materials.white, at: (0, -0.1 m, 0);
  light sun: sunLight(direction: (0.4, 1, 0.3), color: color(1, 0.96, 0.9), lux: 20000 lux, castsShadow: true);
  waypoint start, at: (0, 1.6 m, 18 m), facing: (0, 0, -1);
}
'@

# ---- the manual's page, word for word (conescript\plants.html): the maple, its two plants and the daisy
$page = Save 'page.ddd' (@"
world plants {
$materials
  let mapleLeaf: outline = outline.points([(0 cm, 0 cm), (3.5 cm, 1.5 cm), (3 cm, 2.5 cm), (5 cm, 6 cm),
                                           (2.2 cm, 5 cm), (1.8 cm, 7 cm), (0 cm, 10 cm)], closed: false);   // one side

  species redMaple: tree(
    height: 12 m, width: 0.5, bareTrunk: 0.3,
    branches: branching(levels: 3, every: 0.5 m, arranged: opposite,
                        angle: 50 deg, droop: -0.2, crooked: 0.3),
    leaves: leaf(shape: mapleLeaf, length: 10 cm, flutter: 7 deg, material: materials.leaf),
    bark: materials.bark);

  part maple: plant(species: redMaple, seed: 3);
  part another: plant(species: redMaple, seed: 4), at: (9 m, 0 m, 2 m);

  let daisyLeaf: outline = outline.bezier(controls: [(0 cm, 0 cm), (0.2 cm, 2 cm), (1.6 cm, 4 cm), (0 cm, 4 cm)]);

  species daisy: flower(
    height: 10 cm, stems: 5,
    leaves: leaf(shape: daisyLeaf, length: 4 cm, material: materials.green),
    blooms: head(petals: 34, across: 2.5 cm, petal: materials.white, center: materials.yellow));

  part one: plant(species: daisy, seed: 1), at: (2 m, 0, 10 m);
$tail
"@)
$cold = Open-World $page 'page-cold' @() 200 'page'
Check 'the page world runs with nothing left out' ($cold.code -eq 0 -and $cold.lost -eq 0)
$said = @($cold.out -split "`r?`n" | Where-Object { $_ -match '\.ddd:\d+:' })
Check 'it gives no notice' ($said.Count -eq 0)
$warm = Open-World $page 'page-warm' @() 200 'page'
Check "a second start reads the meshes from the cache (built $($warm.built), hits $($warm.hits))" ($warm.built -eq 0 -and $warm.hits -gt 0 -and $warm.hashes -eq $cold.hashes)

# ---- equal species and seed share meshes, under one name or two; another seed does not
$small = 'tree(height: 3 m, bareTrunk: 0.3, bark: materials.bark, leaves: leaf(shape: [(0, 0), (2 cm, 3 cm), (0, 8 cm)], length: 10 cm, material: materials.leaf))'
function Small($name, $parts) { Save "$name.ddd" "world w {`n$materials`n  species s: $small;`n  species t: $small;`n$parts`n$tail" }
$one = Open-World (Small 'one' '  part a: plant(species: s, seed: 3);') 'one'
$two = Open-World (Small 'two' "  part a: plant(species: s, seed: 3);`n  part b: plant(species: s, seed: 3), at: (4, 0, 0);`n  part c: plant(species: t, seed: 3), at: (8, 0, 0);") 'two'
$three = Open-World (Small 'three' "  part a: plant(species: s, seed: 3);`n  part b: plant(species: s, seed: 4), at: (4, 0, 0);") 'three'
Check "three equal plants, one under another name, have one plant's meshes ($($one.keys) keys, $($two.keys))" ($two.keys -eq $one.keys -and $two.hashes -eq $one.hashes)
Check "another seed has meshes of its own ($($three.keys) keys)" ($three.keys -gt $one.keys -and $three.hashes -ne $one.hashes)

# ---- a library of one species, imported by two worlds: change it and both change
$lib = { param($h) Save 'lib/kit.ddd' "material bark: matte(color(0.3, 0.2, 0.1));`nspecies oak: tree(height: $h m, bareTrunk: 0.3, bark: bark);" }
$user = { param($n, $s) Save "$n.ddd" "world $n {`n  import `"lib/kit.ddd`";`n  part a: plant(species: kit.oak, seed: $s);`n  waypoint start, at: (0, 0, 8), facing: (0, 0, -1);`n}" }
$null = & $lib 3
$w1 = & $user 'first' 1
$w2 = & $user 'second' 2
$a1 = Open-World $w1 'lib-first'
$a2 = Open-World $w2 'lib-second'
$null = & $lib 4
$b1 = Open-World $w1 'lib-first-after'
$b2 = Open-World $w2 'lib-second-after'
Check 'both worlds load the library''s species' ($a1.keys -gt 0 -and $a2.keys -gt 0 -and $a1.hashes -ne '' -and $a2.hashes -ne '')
Check 'changing the species changes both worlds'' meshes' ($a1.hashes -ne $b1.hashes -and $a2.hashes -ne $b2.hashes)

# ---- a click on a plant: its handler runs once for the bark and once for a leaf
$click = Save 'click.ddd' @"
world w {
$materials
  species s: $small;
  var hits: number = 0;
  part a: plant(species: s), tint: 1 / (1 + 4 * hits) { on clicked() { hits = hits + 1; } }
  part flag: box(width: 0.3, height: 0.3, depth: 0.3), at: (3, 0.5, 0), material: materials.green, tint: 1 / (1 + hits);
$tail
"@
foreach ($piece in '#bark', '#leaf') {
  $r = Open-World $click "click-$($piece.Substring(1))" @('--press-part', "60,a.$piece") 200 'click'
  $tints = @($r.out -split "`r?`n" | Where-Object { $_ -match 'sim: tint: step \d+, flag tint set to' })
  Check "the plant's own tint: formula follows the click on $piece (to 0.2)" (@($r.out -split "`r?`n" | Where-Object { $_ -match 'sim: tint: step \d+, a tint set to 0\.2\b' }).Count -eq 1)
  Check "a click on $piece runs the plant's handler once"($r.code -eq 0 -and @($tints | Where-Object { $_ -match 'set to 0\.5\b' }).Count -eq 1 -and @($tints | Where-Object { $_ -match 'set to 0\.333' }).Count -eq 0)
}

# ---- a refused plant is told once, by its own name, not once a piece
$bad = Save 'bad.ddd' @"
world w {
$materials
  species s: tree(height: 3 m, bark: materials.bark, leaves: leaf(shape: [(0, 0), (4 cm, 4 cm), (4 cm, 0), (0, 4 cm)], length: 10 cm, material: materials.leaf));
  part a: plant(species: s, seed: 3);
$tail
"@
$r = Open-World $bad 'bad'
$lines = @($r.out -split "`r?`n" | Where-Object { $_ -match "^build: (plant|part)" })
Write-Output $lines
Check 'the refused plant is told once, by its own name' ($lines.Count -eq 1 -and $lines[0] -match "^build: plant 'a' left out: " -and $lines[0] -notmatch '#')
Check "and counted as one part left out ($($r.lost))" ($r.lost -eq 1)
$lint = & $lintExe $bad 2>&1 | Out-String
Set-Content -Path (Join-Path $dir 'lint-bad.txt') -Value $lint
Write-Output $lint.Trim()
Check 'worldlint tells it once too, by its name' ((Count $lint "plant 'a' left out") -eq 1 -and $lint -notmatch '#' -and $lint -match '1 part not built')
$lint = & $lintExe $page 2>&1 | Out-String
Set-Content -Path (Join-Path $dir 'lint-page.txt') -Value $lint
Check 'worldlint finds no flicker among a plant''s pieces' ($lint -notmatch 'flicker: (maple|another|one) / \1\b' -and $lint -notmatch '#')

# ---- too heavy is known only as the plant is built, since it depends on the points of the leaf's outline
$points = (0..59 | ForEach-Object { '({0:0.###} cm, {1:0.###} cm)' -f [math]::Abs(3 * [math]::Sin([math]::PI * $_ / 59)), (10 * $_ / 59) }) -join ', '
$heavy = Save 'heavy.ddd' @"
world w {
$materials
  species m: tree(height: 12 m, width: 0.5, bareTrunk: 0.3,
    branches: branching(levels: 3, every: 0.35 m, arranged: opposite, angle: 50 deg),
    leaves: leaf(shape: [$points], length: 10 cm, material: materials.leaf), bark: materials.bark);
  part a: plant(species: m, seed: 3);
$tail
"@
$r = Open-World $heavy 'heavy'
$lines = @($r.out -split "`r?`n" | Where-Object { $_ -match "^build: (plant|part)" })
Write-Output $lines
Check 'a plant too heavy is told once, by its own name' ($lines.Count -eq 1 -and $lines[0] -match "^build: plant 'a' left out: .*too heavy" -and $r.lost -eq 1)
$lint = & $lintExe $heavy 2>&1 | Out-String
Set-Content -Path (Join-Path $dir 'lint-heavy.txt') -Value $lint
Check 'worldlint tells a plant too heavy once too' ((Count $lint "plant 'a' left out: .*too heavy") -eq 1 -and $lint -notmatch '#' -and $lint -match '1 part not built')

# ---- flutter: pictures of one tree at two moments (no shadows, so what moves is what is drawn there)
function Flutter-World($name, $flutter) {
  Save "$name.ddd" (@"
world w {
$materials
  species s: tree(height: 3 m, bareTrunk: 0.4, bark: materials.bark,
    leaves: leaf(shape: [(0, 0), (3 cm, 4 cm), (0, 10 cm)], length: 12 cm, $flutter material: materials.leaf));
  part a: plant(species: s, seed: 3);
  part crate: box(width: 0.6 m, height: 0.6 m, depth: 0.6 m), material: materials.leaf, at: (20 m, 0.5 m, 0);
  part floor: box(width: 60 m, height: 0.1 m, depth: 40 m), material: materials.white, at: (0, -0.1 m, 0);
  light sun: sunLight(direction: (0.4, 1, 0.6), color: color(1, 0.96, 0.9), lux: 20000 lux);
  waypoint start, at: (0, 1.6 m, 8 m), facing: (0, 0, -1);
}
"@)
}
# The picture of `$world` from `$view` after step `$step`, with the cache `$cache`
function Shot($world, $name, $view, $step, $cache) {
  $file = Join-Path $dir "$name.bmp"
  $r = Open-World $world $name @('--shot', $file, '--shot-size', '1280x720', '--shot-view', $view, '--shot-after', "$step") 0 $cache
  [pscustomobject]@{ file = $file; run = $r }
}
function Moved($one, $two) {
  $said = python -I (Join-Path $here 'shotdiff.py') $one.file $two.file --tol 8
  if ($said -match 'differing=(\d+)') { [int]$Matches[1] } else { -1 }
}
$tree = '0,180,550,0,170,0,45'
$trunk = '0,60,150,0,60,0,40'
$crate = '2000,80,220,2000,50,0,45'
$flut = Flutter-World 'flutter' 'flutter: 20 deg,'
$stillWorld = Flutter-World 'flutter-none' ''
$t1 = Shot $flut 'tree-1' $tree 120 'flutter'
$t2 = Shot $flut 'tree-2' $tree 147 'flutter'
$moved = Moved $t1 $t2
Check "with flutter: the leaves move between two moments ($moved pixels)" ($t1.run.code -eq 0 -and $moved -gt 2000)
$n1 = Shot $stillWorld 'none-1' $tree 120 'flutter-none'
$n2 = Shot $stillWorld 'none-2' $tree 147 'flutter-none'
# (the second moment was drawn from the cache: it still differs from the tree whose leaves are still)
$moved = Moved $t2 $n2
Check "and they still do from the cache (built $($t2.run.built), hits $($t2.run.hits), $moved pixels from the still tree)" ($t2.run.built -eq 0 -and $t2.run.hits -gt 0 -and $moved -gt 2000)
$moved = Moved $n1 $n2
Check "left out, the two are the same ($moved pixels)" ($moved -eq 0)
$moved = Moved (Shot $flut 'trunk-1' $trunk 120 'flutter') (Shot $flut 'trunk-2' $trunk 147 'flutter')
Check "the trunk doesn't move ($moved pixels)" ($moved -eq 0)
$moved = Moved (Shot $flut 'crate-1' $crate 120 'flutter') (Shot $flut 'crate-2' $crate 147 'flutter')
Check "a box of the leaf's named material doesn't move ($moved pixels)" ($moved -eq 0)

# ---- a shared world: the client builds what the server's world shows locally
$shared = Small 'shared' "  part a: plant(species: s, seed: 3);`n  part b: plant(species: s, seed: 4), at: (4, 0, 0);"
$view = @('--shot-size', '1280x720', '--shot-view', '0,200,900,0,150,0,45')    # (shotdiff compares rows 110 to 619)
$local = Open-World $shared 'shared-local' (@('--shot', (Join-Path $dir 'local.bmp')) + $view) 0
$u = New-Object System.Net.Sockets.UdpClient 0; $port = $u.Client.LocalEndPoint.Port; $u.Close()
$so = Join-Path $dir 'server.txt'
$env:PEGASUS_MESH_CACHE = Join-Path $dir 'cache-server'
$server = Start-Process $serverExe -ArgumentList @('--port', "$port", '--world', "`"$shared`"", '--loopback', '--dev-names') -RedirectStandardOutput $so -RedirectStandardError (Join-Path $dir 'server.err') -PassThru -WindowStyle Hidden
try {
  $end = (Get-Date).AddSeconds(60)
  while ((Get-Date) -lt $end -and -not $server.HasExited -and -not ((Test-Path $so) -and (Select-String -Path $so -Pattern "Serving on UDP port $port" -Quiet))) { Start-Sleep -Milliseconds 150 }
  $client = Open-World $shared 'shared-client' (@('--join', "127.0.0.1:$port", '--shot', (Join-Path $dir 'client.bmp')) + $view) 0
} finally {
  if (-not $server.HasExited) { Stop-Process -Id $server.Id -Force -ErrorAction SilentlyContinue }
}
Check 'the client''s mesh hashes are those of the world run locally' ($client.code -eq 0 -and $client.hashes -ne '' -and $client.hashes -eq $local.hashes)
$diff = python -I (Join-Path $here 'shotdiff.py') (Join-Path $dir 'local.bmp') (Join-Path $dir 'client.bmp') --tol 8
Write-Output $diff
Check 'and its picture is the local one' ($diff -match 'differing=(\d+)' -and [int]$Matches[1] -lt 500)

if ($failed) { Write-Output "plant-test: FAIL ($failed); the logs are in $dir"; exit 1 }
Write-Output 'plant-test: PASS'
if (-not $Keep) { Remove-Item -Recurse -Force $dir -ErrorAction SilentlyContinue }
exit 0
