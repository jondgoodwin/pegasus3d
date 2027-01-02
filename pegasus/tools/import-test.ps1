# Covers: pegasuscore/src/worldfetch.cone, pegasuscore/src/loaderactor.cone, conescript/src/imports.cone, conescript/src/worldfiles.cone, pegasus/tools/shotdiff.py, pegasus/tools/worldserve.py, pegasus/tools/selfsigned.ps1
# W636, driven: a world brings in other files with `import "path";`. Pamela's world cut into a main file and four pieces (two in a
# subfolder) is Pamela's world: 0 left out, the same mesh hashes and picture, with both opening times printed. A marketplace beside two
# worlds, one item placed three times; two items with the same names and their own wood.png keep their own; an item imported by two
# files is read once; two main files in one folder open as two worlds; each mistake of an import is told once with its file and
# line and the rest runs; a world with imports is served, visited, read over https and read with a state file, and is refused,
# once, where it is edited (a folder is refused too). A step rule in one piece follows a var of its neighbour when it changes, and a
# world from the web may name a picture above its own folder. The names and walls are also in the reader's tests
# (conescript\tests\files.cone); the loader's three ways are one-loader-test.ps1's.
#   pwsh tools\import-test.ps1 [-Keep DIR]
# Needs pegasus.exe and pegasusserver.exe built (release).
param([string]$Keep = '')
$here = Split-Path -Parent $PSCommandPath
. (Join-Path $here 'testenv.ps1')                                     # W408: the test window stays off the screen
$exe = (Resolve-Path (Join-Path $here '..\build\release\pegasus.exe')).Path
$serverExe = Join-Path $here '..\..\pegasusserver\build\release\pegasusserver.exe'

$dir = Join-Path $env:TEMP "import-test-$PID"
if ($Keep) { $dir = $Keep }
$null = New-Item -ItemType Directory -Force $dir
$dir = (Resolve-Path $dir).Path

$failed = 0
function Check($what, $good) { if ($good) { Write-Output "PASS $what" } else { Write-Output "FAIL $what"; $script:failed++ } }
function Count($text, $what) { [regex]::Matches($text, [regex]::Escape($what)).Count }
function Save($path, $text) {
  $full = Join-Path $dir $path
  $null = New-Item -ItemType Directory -Force (Split-Path $full)
  [IO.File]::WriteAllText($full, $text.Replace("`r`n", "`n") + "`n")
}
function Png($path, [int]$r, [int]$g, [int]$b) {
  $full = Join-Path $dir $path
  $null = New-Item -ItemType Directory -Force (Split-Path $full)
  python -I -c "import struct,sys,zlib`nw=h=8`nc=bytes(map(int,sys.argv[2:5]))`ndef ck(t,d): return struct.pack('>I',len(d))+t+d+struct.pack('>I',zlib.crc32(t+d))`nraw=(b'\0'+c*w)*h`nopen(sys.argv[1],'wb').write(b'\x89PNG\r\n\x1a\n'+ck(b'IHDR',struct.pack('>IIBBBBB',w,h,8,2,0,0,0))+ck(b'IDAT',zlib.compress(raw))+ck(b'IEND',b''))" $full $r $g $b
}

# One headless run of the world at $world, with whatever else in $more
function Open-World($world, $run, [string[]]$more = @(), [int]$steps = 300) {
  $env:PEGASUS_MESH_HASHES = '1'
  $env:PEGASUS_MESH_CACHE = Join-Path $dir "cache-$run"
  $arg = @('--world', $world, '--no-audio') + $more + @('--steps', "$steps")
  $out = & $exe @arg 2>&1 | Out-String
  $code = $LASTEXITCODE
  Set-Content -Path (Join-Path $dir "$run.txt") -Value $out
  [pscustomobject]@{ out = $out; code = $code
    parts = if ($out -match '(\d+) parts, \d+ distinct mesh keys') { [int]$Matches[1] } else { 0 }
    keys = if ($out -match '\d+ parts, (\d+ distinct mesh keys, \d+ distinct material keys)') { $Matches[1] } else { '' }
    # (the hashes without the parts' names, which a cut into pieces changes)
    hashes = @($out -split "`r?`n" | Where-Object { $_ -match '^meshhash \S+ \d+$' } | ForEach-Object { ($_ -split ' ')[2] } | Sort-Object) -join ' '
    lost = if ($out -match 'after the builds: (\d+) parts left out') { [int]$Matches[1] } else { -1 }
    landed = if ($out -match 'keys landed (\d+) ms after') { [int]$Matches[1] } else { -1 }
    problems = @($out -split "`r?`n" | Where-Object { $_ -match '\.ddd:\d+:' }) }
}
function Good($r) { $r.code -eq 0 -and $r.lost -eq 0 -and $r.problems.Count -eq 0 -and $r.parts -gt 0 -and $r.out -match 'pegasus: ok' }

# (gives the picture's path, to Check afterwards: a Check inside would be taken into the answer)
function Shot($world, $name, $view, $cache = $name) {
  $env:PEGASUS_MESH_HASHES = ''
  $env:PEGASUS_MESH_CACHE = Join-Path $dir "cache-$cache"
  $bmp = Join-Path $dir "$name.bmp"
  $out = & $exe --world $world --no-audio --shot $bmp --shot-view $view 2>&1 | Out-String
  Set-Content -Path (Join-Path $dir "$name.txt") -Value $out
  $bmp
}
function Differing($a, $b) {
  $s = python -I (Join-Path $here 'shotdiff.py') $a $b --tol 8
  if ($s -match 'differing=(\d+)') { [int]$Matches[1] } else { -1 }
}
# how many pixels of the left and of the right half are clearly red and clearly blue
function Colours($bmp) {
  $code = "import struct,sys`nb=open(sys.argv[1],'rb').read()`no=struct.unpack_from('<I',b,10)[0]`nw,h=struct.unpack_from('<ii',b,18)`nh=abs(h)`nn=struct.unpack_from('<H',b,28)[0]//8`ns=(w*n+3)//4*4`nc=[0,0,0,0]`nfor y in range(h):`n for x in range(0,w,2):`n  p=b[o+y*s+x*n:o+y*s+x*n+3]`n  half=0 if x<w//2 else 2`n  if p[2]>2*p[1]+30 and p[2]>2*p[0]+30: c[half]+=1`n  if p[0]>2*p[2]+30 and p[0]>p[1]+30: c[half+1]+=1`nprint(*c)"
  $r = (python -I -c $code $bmp).Trim() -split ' '
  [pscustomobject]@{ redLeft = [int]$r[0]; blueLeft = [int]$r[1]; redRight = [int]$r[2]; blueRight = [int]$r[3] }
}

$floor = '  part floor: box(width: 40, height: 0.1, depth: 40), at: (0, -0.1, 0), material: matte(color(0.4, 0.5, 0.4));'
$sun = '  light sun: sunLight(direction: (0.2, 0.6, 0.75), color: color(1, 0.95, 0.88), lux: 70000 lux, castsShadow: true);'
$arrive = "  waypoint start, at: (0, 0, 6), facing: (0, 0, -1);"

# ---- acceptance 6: Pamela's world, cut into a main file and four pieces, two of them in a subfolder
$pamela = (Resolve-Path (Join-Path $here '..\worlds\pamela.ddd')).Path
$lines = [Collections.Generic.List[string]][IO.File]::ReadAllLines($pamela)
function At($pattern) { for ($i = 0; $i -lt $lines.Count; $i++) { if ($lines[$i] -cmatch $pattern) { return $i } } throw "pamela.ddd has no line matching $pattern" }
function Cut($from, $to, $file, $importLine) {
  $a = At $from; $b = (At $to) - 1            # $to is the first line after the run
  Save $file ($lines.GetRange($a, $b - $a + 1) -join "`n")
  $lines.RemoveRange($a, $b - $a + 1)
  $lines.Insert($a, $importLine)
}
$m = At '^  folder materials \{'
for ($end = $m + 1; $lines[$end] -cne '  }'; $end++) {}
Save 'pamela6\materials.ddd' ($lines.GetRange($m, $end - $m + 1) -join "`n")
$lines.RemoveRange($m, $end - $m + 1)
$lines.Insert($m, '  import "materials";')
Cut '^  part cottageB,' '^  part bridgeB,' 'pamela6\cottage.ddd' '  import "cottage";'
Cut '^  part maze,' '^  part bf0:' 'pamela6\inside\maze.ddd' '  import "inside/maze";'
Cut '^  part dome,' '^  part pond,' 'pamela6\inside\dome.ddd' '  import "inside/dome";'
Save 'pamela6\world.ddd' ($lines -join "`n")
$one = Open-World $pamela 'pamela-one'
$cut = Open-World (Join-Path $dir 'pamela6\world.ddd') 'pamela-cut'
Check "Pamela's world in one file: ok, $($one.parts) parts" (Good $one)
Check "Pamela's world cut in five: ok, 0 left out, no problem told ($($cut.parts) parts)" (Good $cut)
Check "Pamela's world cut in five: four files imported" ((Count $cut.out 'loader: imported ') -eq 4)
Check "Pamela's world cut in five: the same mesh and material keys ($($cut.keys))" ($one.keys -and $cut.keys -ceq $one.keys)
Check "Pamela's world cut in five: the same mesh hashes" ($one.hashes -and $cut.hashes -ceq $one.hashes)
Write-Output "opening times, all keys landed: one file $($one.landed) ms, cut in five $($cut.landed) ms (a cold mesh cache each)"
$view = '600,900,3200,300,100,600,60'       # (centimetres: from south of the garden, the dome near, cottage B beyond)
# (a warm cache, so that nothing is drawn before its texture is baked: all three from the one-file run's)
$shotA = Shot $pamela 'pamela-one-shot' $view 'pamela-one'
$shotB = Shot $pamela 'pamela-one-shot-again' $view 'pamela-one'
$shotC = Shot (Join-Path $dir 'pamela6\world.ddd') 'pamela-cut-shot' $view 'pamela-one'
Check "the three pictures of Pamela's world were taken" ((Test-Path $shotA) -and (Test-Path $shotB) -and (Test-Path $shotC))
$same = Differing $shotA $shotB
$other = Differing $shotA $shotC
Check "Pamela's world cut in five: the picture of the one file (pixels differing: two shots of one file $same, one file and cut $other)" ($same -ge 0 -and $other -ge 0 -and $other -le [Math]::Max($same * 2, 500))

# ---- acceptance 1 and 8: a marketplace beside two worlds, and two main files in one folder
Save 'shop\market\furniture.ddd' "// a shelf`nimport `"furniture/sofa/sofa`";`nimport `"furniture/lamp/lamp`";"
Save 'shop\market\furniture\sofa\sofa.ddd' @'
template sofa {
  folder finishes { material cloth: [pbr(color: color(1, 1, 1), roughness: 1), textured(by: imageFile("wood.png"), size: 1 m)]; }
  part seat: uvBox(box(width: 1.6, height: 0.4, depth: 0.8)), material: finishes.cloth, at: (0, 0.1, 0);
  part back: uvBox(box(width: 1.6, height: 0.5, depth: 0.2)), material: finishes.cloth, at: (0, 0.5, -0.3);
}
'@
Png 'shop\market\furniture\sofa\wood.png' 150 100 60
Save 'shop\market\furniture\lamp\lamp.ddd' "template lamp {`n  part stem: box(width: 0.1, height: 1.2, depth: 0.1), material: matte(color(0.2, 0.2, 0.2));`n  part shade: box(width: 0.4, height: 0.3, depth: 0.4), at: (0, 1.2, 0), material: matte(color(0.9, 0.8, 0.5));`n}"
$worldA = "world a {`n$floor`n$sun`n  import `"../../market/furniture`";`n  part one: furniture.sofa(), at: (-2.5, 0, 0);`n  part two: furniture.sofa(), at: (0, 0, 0);`n  part three: furniture.sofa(), at: (2.5, 0, 0);`n  part light1: furniture.lamp(), at: (4, 0, 0);`n$arrive`n}"
$worldB = "world b {`n$floor`n$sun`n  import `"../../market/furniture`";`n  part only: furniture.sofa(), at: (0, 0, 0);`n$arrive`n}"
Save 'shop\worlds\a\a.ddd' $worldA
Save 'shop\worlds\b\b.ddd' $worldB
$a = Open-World (Join-Path $dir 'shop\worlds\a\a.ddd') 'shop-a'
$b = Open-World (Join-Path $dir 'shop\worlds\b\b.ddd') 'shop-b'
Check "a marketplace beside two worlds: the first opens, one sofa three times ($($a.parts) parts)" ((Good $a) -and $a.parts -ge 9)
Check "the second opens, fewer parts ($($b.parts) parts)" ((Good $b) -and $b.parts -gt 0 -and $b.parts -lt $a.parts)
Check "each file is read once in each world" ((Count $a.out 'loader: imported ') -eq 3 -and (Count $b.out 'loader: imported ') -eq 3)
$pa = Shot (Join-Path $dir 'shop\worlds\a\a.ddd') 'shop-a-shot' '0,250,600,0,50,0,60'
$pb = Shot (Join-Path $dir 'shop\worlds\b\b.ddd') 'shop-b-shot' '0,250,600,0,50,0,60'
Check 'a picture of each world was taken' ((Test-Path $pa) -and (Test-Path $pb))
# two main files in one folder: each opens as its own world
Save 'pair\one.ddd' "world one {`n$floor`n  part box1: box(width: 1, height: 1, depth: 1), material: matte(color(0.7, 0.6, 0.5));`n}"
Save 'pair\two.ddd' "world two {`n$floor`n  part box1: box(width: 1, height: 1, depth: 1), material: matte(color(0.7, 0.6, 0.5));`n  part box2: box(width: 1, height: 1, depth: 1), at: (2, 0, 0), material: matte(color(0.7, 0.6, 0.5));`n}"
$p1 = Open-World (Join-Path $dir 'pair\one.ddd') 'pair-one'
$p2 = Open-World (Join-Path $dir 'pair\two.ddd') 'pair-two'
Check "two main files in one folder open as two worlds ($($p1.parts) and $($p2.parts) parts)" ((Good $p1) -and (Good $p2) -and $p2.parts -eq $p1.parts + 1)

# ---- acceptance 2: two items that each declare `door` and hold their own wood.png, a renamed import, the world's own name
foreach ($c in @(@('red', 220, 20, 20), @('blue', 20, 20, 220))) {
  Save "doors\$($c[0])\$($c[0]).ddd" "template $($c[0]) {`n  folder finishes { material door: [pbr(color: color(1, 1, 1), roughness: 1), textured(by: imageFile(`"wood.png`"), size: 1 m)]; }`n  part door: uvBox(box(width: 1.4, height: 2, depth: 0.2)), material: finishes.door;`n}"
  Png "doors\$($c[0])\wood.png" $c[1] $c[2] $c[3]
}
Save 'doors\worlds\w.ddd' "world d {`n$floor`n$sun`n  import `"../red/red`";`n  import big: `"../blue/blue`";`n  part a: red(), at: (-1.5, 0, 0);`n  part b: big(), at: (1.5, 0, 0);`n  part sofa: box(width: 0.3, height: 0.3, depth: 0.3), at: (0, 0, 1), material: matte(color(0.7, 0.6, 0.5));`n$arrive`n}"
$d = Open-World (Join-Path $dir 'doors\worlds\w.ddd') 'doors'
Check "two items that declare the same names, one renamed: ok" ((Good $d) -and (Count $d.out 'could not be fetched') -eq 0)
$shot = Shot (Join-Path $dir 'doors\worlds\w.ddd') 'doors-shot' '0,120,500,0,100,0,45'
Check 'a picture of the two items was taken' (Test-Path $shot)
$col = Colours $shot
Check "each item's own wood.png: red on the left, blue on the right ($($col.redLeft) red and $($col.blueLeft) blue left; $($col.redRight) red and $($col.blueRight) blue right)" `
  ($col.redLeft -gt 2000 -and $col.blueRight -gt 2000 -and $col.blueLeft -lt $col.redLeft / 10 -and $col.redRight -lt $col.blueRight / 10)

# ---- acceptance 4: an item that imports another, which the world imports too
Save 'shared\market\tower\tower.ddd' "template tower {`n  part shaft: box(width: 1, height: 3, depth: 1), material: matte(color(0.8, 0.8, 0.8));`n}"
Save 'shared\market\house\house.ddd' "template house {`n  import `"../tower/tower`";`n  part body: box(width: 3, height: 1, depth: 2), material: matte(color(0.6, 0.3, 0.2));`n  part turret: tower(), at: (2, 0, 0);`n}"
Save 'shared\worlds\w\w.ddd' "world s {`n$floor`n$sun`n  import `"../../market/house/house`";`n  import `"../../market/tower/tower`";`n  part h: house(), at: (-2, 0, 0);`n  part t: tower(), at: (3, 0, 0);`n$arrive`n}"
$s = Open-World (Join-Path $dir 'shared\worlds\w\w.ddd') 'shared'
Check "an item imported by an item and by the world: ok, $($s.parts) parts" (Good $s)
Check "read once: two files imported, tower.ddd once" ((Count $s.out 'loader: imported ') -eq 2 -and (Count $s.out 'loader: imported ../../market/tower/tower.ddd') -eq 1)
Check "drawn in both places: the floor, the house's body and its tower, and the world's tower" ($s.parts -eq 4)

# ---- acceptance 3: a rule in one piece reads a var in a neighbouring piece, and follows it when it changes: the gauge's step rule
# rises once the hearth's var passes a half, which the hearth's own rule does after 8 s of the world's clock (or never, in the
# control, where the pictures of the same two steps must not differ). Only the upper two thirds are compared: the key hints at the
# bottom fade by the wall clock.
function Differing-Above($a, $b) {
  $code = "import struct,sys`ndef rows(f):`n b=open(f,'rb').read(); o=struct.unpack_from('<I',b,10)[0]; w,h=struct.unpack_from('<ii',b,18); n=struct.unpack_from('<H',b,28)[0]//8; s=(w*n+3)//4*4`n return [[b[o+(y if h<0 else h-1-y)*s+x*n:o+(y if h<0 else h-1-y)*s+x*n+3] for x in range(w)] for y in range(abs(h)*2//3)]`nprint(sum(1 for r,t in zip(rows(sys.argv[1]),rows(sys.argv[2])) for p,q in zip(r,t) if max(abs(i-j) for i,j in zip(p,q))>8))"
  [int](python -I -c $code $a $b)
}
$gaugeView = '150,100,0,150,30,-200,40'
foreach ($c in @(@('changes', '8'), @('stands', '100000'))) {
  $name = $c[0]
  Save "rule-$name\hearth.ddd" "part grate: box(width: 0.4, height: 0.4, depth: 0.4), material: matte(color(0.8, 0.2, 0.2)), at: (-2, 0, -2) {`n  field fire: place = (0.05, 0, 0), mutable: true;`n}`nfn heat(p: part, dt: duration) bool {`n  if now > $($c[1]) { set(p.fire, (1, 0, 0)); }`n  true`n}`non(created, start(stepAnimator(grate, step: heat)));"
  Save "rule-$name\gauge.ddd" "part gauge: box(width: 0.8, height: 0.8, depth: 0.8), material: matte(color(0.9, 0.9, 0.9)), at: (1.5, 0, -2);`nfn follow(g: part, dt: duration) bool {`n  if hearth.grate.fire.x > 0.5 m { set(g.place, (1.5, 1, -2)); }`n  true`n}`non(created, start(stepAnimator(gauge, step: follow)));"
  Save "rule-$name\w.ddd" "world w {`n$floor`n$sun`n  import `"hearth`";`n  import `"gauge`";`n$arrive`n}"
}
$env:PEGASUS_MESH_HASHES = ''
$r = Open-World (Join-Path $dir 'rule-changes\w.ddd') 'rule' -steps 60
Check "a rule across pieces: ok, no problem told, no step stopped" ($r.code -eq 0 -and $r.problems.Count -eq 0 -and $r.out -notmatch 'step function was stopped')
$d = @{}
$taken = 0
foreach ($name in 'changes', 'stands') {
  foreach ($after in 420, 720) {
    $env:PEGASUS_MESH_CACHE = Join-Path $dir 'cache-rule'
    $bmp = Join-Path $dir "rule-$name-$after.bmp"
    Remove-Item $bmp -ErrorAction SilentlyContinue                   # (a kept folder holds the last run's)
    $out =& $exe --world (Join-Path $dir "rule-$name\w.ddd") --no-audio --shot $bmp --shot-view $gaugeView --shot-after $after 2>&1 | Out-String
    Set-Content -Path (Join-Path $dir "rule-$name-$after.txt") -Value $out
    if (Test-Path $bmp) { $taken++ }
  }
  $d[$name] = Differing-Above (Join-Path $dir "rule-$name-420.bmp") (Join-Path $dir "rule-$name-720.bmp")
}
Check "a rule in one piece follows a var of the next when it changes (pixels differing: $($d.changes); with the var standing: $($d.stands))" ($d.changes -gt 5000 -and $d.stands -lt 500 -and $taken -eq 4)

# ---- acceptance 3, 5 and 7: mistakes told once each with file and line, and the rest runs
Save 'bad\market\walled.ddd' "  part w: box(width: size, height: 1, depth: 1), material: matte(color(0.7, 0.6, 0.5));"
Save 'bad\worlds\w\ring.ddd' "import `"back`";"
Save 'bad\worlds\w\back.ddd' "import `"ring`";"
Save 'bad\worlds\w\twin.ddd' "world twin {`n}"
Save 'bad\worlds\w\box2.ddd' "  part b: box(width: 1, height: 1, depth: 1), at: (0, 0, 3), material: matte(color(0.7, 0.6, 0.5));"
$bad = @"
world bad {
$floor
  var size: number = 1;
  import "nothing";
  import "ring";
  import "twin";
  import "box2";
  import box2: "box2";
  import "https://127.0.0.1:9/x";
  part good: box(width: 1, height: 1, depth: 1), at: (2, 0, 0), material: matte(color(0.7, 0.6, 0.5));
  part gone: box2.nosuch(), at: (4, 0, 0);
  import "../../market/walled";
  part yard, at: (10, 0, 0) {
    import inner: "box2";
  }
}
"@
Save 'bad\worlds\w\w.ddd' $bad
Save 'bad\worlds\other\o.ddd' "world other {`n$floor`n  var size: number = 2;`n  import `"../../market/walled`";`n}"
$bd = Open-World (Join-Path $dir 'bad\worlds\w\w.ddd') 'bad'
$told = $bd.problems -join "`n"
foreach ($want in @(
    @('a file that is not there', 'w\.ddd:4:\d+: there is no file "nothing" to import'),
    @('a ring, naming it', 'back\.ddd:1:\d+: these files import one another in a ring.*ring\.ddd.*back\.ddd'),
    @('an imported world', 'w\.ddd:6:\d+: a file that says ''world'' cannot be imported'),
    @('two imports under one name', 'w\.ddd:8:\d+: two imports here are named ''box2'''),
    @('a web address that does not answer', 'w\.ddd:9:\d+: there is no file "https://127\.0\.0\.1:9/x" to import'),
    @('an unknown name in an import', 'w\.ddd:11:.*nosuch'),
    @('an outside file reading the world''s var, and why it is walled', 'walled\.ddd:1:.*''size''.*walled off'))) {
  Check "$($want[0]): told once" (@($bd.problems | Where-Object { $_ -match $want[1] }).Count -eq 1)
}
Check "the rest of that world runs ($($bd.parts) parts)" ($bd.parts -ge 4)
Check 'told by nothing else: 7 lines of problems' ($bd.problems.Count -eq 7)
$o = Open-World (Join-Path $dir 'bad\worlds\other\o.ddd') 'bad-other'
Check "the same file is told the same in another world" (@($o.problems | Where-Object { $_ -match 'walled\.ddd:1:.*''size''.*walled off' }).Count -eq 1)

# ---- refusals: said once, and the world does not open
Save 'refused\piece.ddd' '  part lost: box(width: 1, height: 1, depth: 1), material: matte(color(0.7, 0.6, 0.5));'
Save 'refused\w.ddd' "world r {`n$floor`n  import `"piece`";`n}"
$w = Join-Path $dir 'refused\w.ddd'
$f = Open-World (Join-Path $dir 'refused') 'folder' -steps 60
Check 'a folder is not a world: said once' ((Count $f.out 'is a folder: open the main file in it') -eq 1)
$j = Open-World $w 'joined' -more @('--join', '127.0.0.1:9') -steps 60
Check 'a world with imports with --join: not refused for its imports' ((Count $j.out 'a world with imports is not served or visited') -eq 0 -and (Count $j.out 'loader: imported ') -ge 1)
$before = [IO.File]::ReadAllText($w)
$e = Open-World $w 'edited' -more @('--drag-part', '100,floor,50,0') -steps 200
Check 'a world with imports is not edited: said, and the file unchanged' ($e.out -match 'sim: edit: refused: a world with imports cannot be edited yet' -and [IO.File]::ReadAllText($w) -ceq $before)
Save 'refused\stated.ddd' "world s {`n  worldState(file: `"s.state.ddd`");`n  import `"piece`";`n}"
Save 'refused\s.state.ddd' "field held: part = None, mutable: true;`non(clicked(piece.lost), set(held, piece.lost));"
$st = Open-World (Join-Path $dir 'refused\stated.ddd') 'stated' -steps 60
Check 'a world with imports and a state file: opens, its rule naming an imported part' ((Good $st) -and $st.out -match 'rules verified')
if (Test-Path $serverExe) {
  $env:PEGASUS_MESH_HASHES = ''
  $out = & $serverExe --world $w --dev-names --steps 60 2>&1 | Out-String
  Set-Content -Path (Join-Path $dir 'served.txt') -Value $out
  # (nobody joins it, so the server's own check of a run fails: what is read and served is looked at here)
  Check 'pegasus-server serves a world with imports' ((Count $out 'a world with imports is not served') -eq 0 -and $out -match 'Serving on UDP port' -and $out -match ': 2 parts, .* 0 problems')
} else { Check "pegasusserver.exe is built ($serverExe)" $false }
# (a world from the web may name a file above its own folder, on its own host; read over https below)
Save 'refused\up.ddd' "world u {`n$floor`n  folder finishes { material up: [pbr(color: color(1, 1, 1), roughness: 1), textured(by: imageFile(`"../x.png`"), size: 1 m)]; }`n  part p: uvBox(box(width: 1, height: 1, depth: 1)), material: finishes.up;`n  part card: box(width: 0.42, height: 0.3, depth: 0.02), at: (0, 1.5, 0), material: matte(color(0.7, 0.6, 0.5)) {`n    portal(self, to: `"w.ddd`", as: card, title: `"Home`", preview: `"../y.png`");`n  }`n$arrive`n}"
# (the mutant: the workers are given the main file alone, so their parts number otherwise than the Loader's)
$env:PEGASUS_MUTANT = 'import-workers-main-only'
$mu = Open-World (Join-Path $dir 'pamela6\world.ddd') 'mutant'
$env:PEGASUS_MUTANT = ''
Check "the mutant import-workers-main-only is caught (left out $($mu.lost))" (-not ((Good $mu) -and $mu.hashes -ceq $one.hashes))

$certs = Join-Path $dir 'certs'
$null = & (Join-Path $here 'selfsigned.ps1') $certs
$env:PEGASUS_TEST_TRUST_CA = Join-Path $certs 'cert.pem'
$outLog = Join-Path $dir 'server.out'
$server = Start-Process python -ArgumentList @('-u', (Join-Path $here 'worldserve.py'), $dir, '--port', '0', '--tls', (Join-Path $certs 'cert.pem'), (Join-Path $certs 'key.pem')) `
  -RedirectStandardOutput $outLog -RedirectStandardError (Join-Path $dir 'server.err') -PassThru -WindowStyle Hidden
try {
  $port = 0
  for ($i = 0; $i -lt 50 -and $port -eq 0; $i++) {
    Start-Sleep -Milliseconds 100
    if ((Test-Path $outLog) -and ((Get-Content $outLog -Raw) -match 'on (\d+)')) { $port = [int]$Matches[1] }
  }
  if ($port -eq 0) { Check 'https: the file server started' $false }
  else {
    $h = Open-World "https://127.0.0.1:$port/refused/w.ddd" 'https' -steps 120
    Check 'imports in a world from the web are fetched' ((Count $h.out 'loader: imported piece.ddd') -eq 1 -and $h.problems.Count -eq 0 -and $h.parts -ge 2)
    $up = Open-World "https://127.0.0.1:$port/refused/up.ddd" 'https-up' -steps 120
    Check 'a world from the web naming a picture above its own folder: not refused, and asked of its host' `
      ((Count $up.out 'above its own folder') -eq 0 -and (Get-Content (Join-Path $dir 'server.err') -Raw) -match 'GET /x\.png')
    Check "a world from the web naming a card's picture above its own folder: not refused" ((Count $up.out "above the world's folder") -eq 0 -and $up.problems.Count -eq 0)
  }
} finally {
  if ($server -and -not $server.HasExited) { Stop-Process -Id $server.Id -Force }
  Remove-Item Env:PEGASUS_TEST_TRUST_CA, Env:PEGASUS_MESH_HASHES, Env:PEGASUS_MESH_CACHE, Env:PEGASUS_MUTANT -ErrorAction SilentlyContinue
}

if (-not $Keep -and $failed -eq 0) { Remove-Item -Recurse -Force $dir }
if ($failed -gt 0) { Write-Output "import-test: $failed FAILED (the runs are kept in $dir)"; exit 1 }
Write-Output 'import-test: ok'
exit 0
