# Covers: pegasuscore/src/worldfetch.cone
# W615, driven: a folder of .ddd files opens as one world. The lodge, cut into five files at its outermost declarations, gives the
# parts, key counts and mesh hashes of the one file (with -Shot, the picture too: --shot, off screen, needs the GPU); a copy in one
# file of a model in another, whose material is in a third, is drawn; a mistake in one file is told by that file's name and line and
# the rest runs; no world file, or two, is refused naming the files; a folder is refused, once, where it is not opened yet (served,
# visited, over https, with a state file, edited); a subfolder of .ddd files and the file watch are each said once.
#   pwsh tools\world-folder-test.ps1 [-Shot] [-Keep DIR]
# Needs pegasus.exe and pegasusserver.exe built (release).
param([switch]$Shot, [string]$Keep = '')
$here = Split-Path -Parent $PSCommandPath
. (Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'testenv.ps1')   # W408: the test window stays off the screen
$exe = (Resolve-Path (Join-Path $here '..\build\release\pegasus.exe')).Path
$serverExe = Join-Path $here '..\..\pegasusserver\build\release\pegasusserver.exe'

$dir = Join-Path $env:TEMP "world-folder-test-$PID"
if ($Keep) { $dir = $Keep }
$null = New-Item -ItemType Directory -Force $dir

$failed = 0
function Check($what, $good) { if ($good) { Write-Output "PASS $what" } else { Write-Output "FAIL $what"; $script:failed++ } }
function Count($text, $what) { [regex]::Matches($text, [regex]::Escape($what)).Count }
function Save($folder, $name, $text) {
  $null = New-Item -ItemType Directory -Force (Join-Path $dir $folder)
  [IO.File]::WriteAllText((Join-Path $dir "$folder\$name"), $text.Replace("`r`n", "`n") + "`n")
}

# One headless run (or, with -AsShot, a shot) of the world at $world, with whatever else in $more
function Open-World($world, $run, [string[]]$more = @(), [int]$steps = 900, [switch]$AsShot) {
  # (a shot is taken as a person sees it: the hash lines make one worker do all the building, and the picture differs for it)
  $env:PEGASUS_MESH_HASHES = if ($AsShot) { '' } else { '1' }
  $env:PEGASUS_MESH_CACHE = Join-Path $dir "cache-$run"
  $arg = @('--world', $world, '--no-audio') + $more
  $bmp = Join-Path $dir "$run.bmp"
  if ($AsShot) { $arg += @('--shot', $bmp) } else { $arg += @('--steps', "$steps") }
  $out = & $exe @arg 2>&1 | Out-String
  $code = $LASTEXITCODE
  Set-Content -Path (Join-Path $dir "$run.txt") -Value $out
  [pscustomobject]@{ out = $out; code = $code
    summary = @([regex]::Matches($out, '\d+ parts, \d+ distinct mesh keys, \d+ distinct material keys') | ForEach-Object Value) -join ';'
    hashes = @($out -split "`r?`n" | Where-Object { $_ -match '^meshhash ' } | Sort-Object -Unique) -join "`n"
    lost = if ($out -match 'after the builds: (\d+) parts left out') { [int]$Matches[1] } else { 0 }
    problems = @($out -split "`r?`n" | Where-Object { $_ -match '\.ddd:\d+:\d+: ' })
    bmp = if (Test-Path $bmp) { (Get-FileHash $bmp).Hash } else { '' } }
}

function Same-World($what, $a, $b) {
  Check "${what}: ok (exit $($b.code)), 0 left out, no problem told" ($b.code -eq 0 -and $b.lost -eq 0 -and $b.problems.Count -eq 0 -and $b.out -match 'pegasus: ok')
  Check "${what}: the same parts and key counts as the one file ($($b.summary))" ($a.summary -and $b.summary -ceq $a.summary)
  Check "${what}: the same mesh hashes" ($a.hashes -and $b.hashes -ceq $a.hashes)
}

# the lodge, cut at its outermost declarations: the materials, the functions in two halves, the lodge's part, and the world file
$lodge = (Resolve-Path (Join-Path $here '..\worlds\lodge.ddd')).Path
$lines = [IO.File]::ReadAllLines($lodge)
$last = $lines.Count - 1
while ($lines[$last] -ne '}') { $last-- }
$pieces = [ordered]@{ 'a-shapes.ddd' = @(); 'b-shapes.ddd' = @(); 'c-materials.ddd' = @(); 'd-lodge.ddd' = @(); 'z-world.ddd' = @($lines[0]) }
$into = 'z-world.ddd'
for ($i = 1; $i -lt $last; $i++) {
  if ($lines[$i] -match '^  (folder|fn|part|light|arrival) (\w+)') {
    $into = switch ($Matches[1]) {
      'folder' { 'c-materials.ddd' }
      'fn' { if ($i -lt 500) { 'a-shapes.ddd' } else { 'b-shapes.ddd' } }
      default { if ($Matches[2] -eq 'lodge') { 'd-lodge.ddd' } else { 'z-world.ddd' } }
    }
  }
  $pieces[$into] += $lines[$i]
}
$pieces['z-world.ddd'] += '}'
foreach ($n in $pieces.Keys) { Save 'lodge' $n ($pieces[$n] -join "`n") }
$lodgeDir = Join-Path $dir 'lodge'
Check "the lodge is cut into five files that each hold something" (@($pieces.Keys | Where-Object { $pieces[$_].Count -gt 3 }).Count -eq 5)

$one = Open-World $lodge 'lodge-one'
Check "the lodge in one file: ok, $($one.summary)" ($one.code -eq 0 -and $one.summary -and $one.hashes -and $one.lost -eq 0)
$folder = Open-World $lodgeDir 'lodge-folder'
Same-World 'the lodge as a folder' $one $folder
# (the '\' a shell's completion leaves at the end of a folder's name)
$slashed = Open-World "$lodgeDir\" 'lodge-slashed'
Same-World "the lodge as a folder written with a '\' at its end" $one $slashed
Check "the watch is said not to be kept, once" ((Count $folder.out 'its files are not watched for changes') -eq 1)
if ($Shot) {
  # two shots of the one file are themselves not bit for bit alike (some dozens of pixels, a step or two of one colour),
  # so the pictures are compared pixel by pixel: under 0.1% may differ, by at most 4 steps
  $a = (Open-World $lodge 'lodge-one-shot' -AsShot).bmp
  $b = (Open-World $lodgeDir 'lodge-folder-shot' -AsShot).bmp
  $compare = 'import sys; a,b=(open(p,"rb").read() for p in sys.argv[1:3]); o=int.from_bytes(a[10:14],"little"); ' +
    'd=[max(abs(x-y) for x,y in zip(a[i:i+4],b[i:i+4])) for i in range(o,len(a),4) if a[i:i+4]!=b[i:i+4]]; ' +
    'print(len(a)==len(b) and len(d)<(len(a)-o)//4000 and max(d,default=0)<=4, len(d), max(d,default=0))'
  $said = if ($a -and $b) { python -I -c $compare (Join-Path $dir 'lodge-one-shot.bmp') (Join-Path $dir 'lodge-folder-shot.bmp') } else { 'no shot' }
  Check "the lodge as a folder: the same picture (same, pixels differing, largest step: $said)" ($said -like 'True *')
}

# a copy, in the world file, of a model in a second file, whose material is in a third
$materials = @'
  folder mats {
    material brass: physical(color: srgb(180, 140, 60), roughness: 0.4, metal: 1);
  }
'@
$models = @'
  part lantern, inWorld: false {
    part glass: box(width: 0.4, height: 0.6, depth: 0.4), material: mats.brass;
    part cap: box(width: 0.5, height: 0.1, depth: 0.5), material: mats.brass, at: (0, 0.6, 0);
  }
'@
$use = @'
  part floor: box(width: 6, height: 0.2, depth: 6), material: matte(color(0.4, 0.5, 0.4)), at: (0, -0.2, -4);
  part lamp: lantern, at: (0, 0, -4);
'@
Save 'trio' 'world.ddd' "world trio {`n$use`n}"
Save 'trio' 'models.ddd' $models
Save 'trio' 'materials.ddd' $materials
Save 'trio-one' 'trio.ddd' "world trio {`n$materials`n$models`n$use`n}"
$trioOne = Open-World (Join-Path $dir 'trio-one\trio.ddd') 'trio-one'
$trio = Open-World (Join-Path $dir 'trio') 'trio'
Check "the lantern in one file: ok, $($trioOne.summary)" ($trioOne.code -eq 0 -and $trioOne.summary -and $trioOne.lost -eq 0)
Same-World 'a model, its material and its copy in three files' $trioOne $trio

# a mistake in one file is told by its name and line, and the rest runs
Save 'mistake' 'world.ddd' "world m {`n  part floor: box(width: 6, height: 0.2, depth: 6), material: matte(color(0.4, 0.5, 0.4)), at: (0, -0.2, -4);`n}"
Save 'mistake' 'more.ddd' "  part good: box(width: 1, height: 1, depth: 1), material: matte(color(0.8, 0.2, 0.2)), at: (0, 0, -4);`n  part bad: box(width: nosuch, height: 1, depth: 1), material: matte(color(0.8, 0.2, 0.2));"
$m = Open-World (Join-Path $dir 'mistake') 'mistake'
Check "a mistake is told in its file and line: $($m.problems | Select-Object -First 1)" ($m.problems.Count -gt 0 -and $m.problems[0] -match '^more\.ddd:2:\d+: ')
Check "the rest of that world runs ($($m.summary))" ($m.summary -match '^[1-9]\d* parts')

# the files are not one world: told, naming them
Save 'two' 'a.ddd' "world a {`n}"
Save 'two' 'b.ddd' "world b {`n}"
Save 'none' 'a.ddd' '  part floor: box(width: 1, height: 1, depth: 1);'
Save 'none' 'b.ddd' '  part wall: box(width: 1, height: 1, depth: 1);'
$t = Open-World (Join-Path $dir 'two') 'two' -steps 60
Check 'two world files: refused, naming both and their lines' ($t.out -match 'one file holds ''world NAME \{'', and here more than one does: a\.ddd line 1, b\.ddd line 1')
$n = Open-World (Join-Path $dir 'none') 'none' -steps 60
Check 'no world file: refused, naming the files' ($n.out -match 'no file holds ''world NAME \{'': the files are a\.ddd, b\.ddd')

# a folder is not opened yet where it cannot be: each said once
$null = New-Item -ItemType Directory -Force (Join-Path $dir 'empty')
$e = Open-World (Join-Path $dir 'empty') 'empty' -steps 60
Check 'a folder with no .ddd file: said once, and the run fails' ((Count $e.out 'holds no .ddd file') -eq 1 -and $e.code -ne 0)
Save 'plain' 'world.ddd' "world p {`n  part floor: box(width: 6, height: 0.2, depth: 6), material: matte(color(0.4, 0.5, 0.4)), at: (0, -0.2, -4);`n}"
Save 'plain\sub' 'inner.ddd' '  part lost: box(width: 1, height: 1, depth: 1);'
$plain = Join-Path $dir 'plain'
$p = Open-World $plain 'plain' -steps 60
Check 'a subfolder holding .ddd files: said once, and left alone' ((Count $p.out 'a subfolder holding .ddd files is ignored') -eq 1 -and $p.summary -match '^1 parts')

Save 'stated' 'world.ddd' "world s {`n  worldState(file: `"s.state.ddd`");`n  part floor: box(width: 1, height: 1, depth: 1);`n}"
$s = Open-World (Join-Path $dir 'stated') 'stated' -steps 60
Check 'a folder whose world names a state file: refused once' ((Count $s.out 'a world that is a folder cannot use worldUses, worldState or a state file yet') -eq 1)

$j = Open-World $plain 'joined' -more @('--join', '127.0.0.1:9') -steps 60
Check 'a folder with --join: refused once' ((Count $j.out 'a world that is a folder is not served or visited yet') -eq 1)

$d = Open-World $plain 'dragged' -more @('--drag-part', '100,floor,50,0') -steps 200
Check 'a folder is not edited: said, and the file unchanged' ($d.out -match 'sim: edit: refused: a world that is a folder cannot be edited yet' -and
  [IO.File]::ReadAllText((Join-Path $plain 'world.ddd')) -match 'at: \(0, -0\.2, -4\)')

if (Test-Path $serverExe) {
  $env:PEGASUS_MESH_HASHES = ''
  $out = & $serverExe --world $plain --dev-names --steps 60 2>&1 | Out-String
  Set-Content -Path (Join-Path $dir 'served.txt') -Value $out
  Check 'pegasus-server does not serve a folder: said once' ((Count $out 'pegasus-server: a world that is a folder is not served yet') -eq 1 -and $LASTEXITCODE -ne 0)
} else { Check "pegasusserver.exe is built ($serverExe)" $false }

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
    $h = Open-World "https://127.0.0.1:$port/plain/" 'https' -steps 60
    Check 'a folder at a web address: not opened, said once' ((Count $h.out 'a world that is a folder is not opened from a web address yet') -eq 1)
  }
} finally {
  if ($server -and -not $server.HasExited) { Stop-Process -Id $server.Id -Force }
  Remove-Item Env:PEGASUS_TEST_TRUST_CA, Env:PEGASUS_MESH_HASHES, Env:PEGASUS_MESH_CACHE -ErrorAction SilentlyContinue
}

if (-not $Keep -and $failed -eq 0) { Remove-Item -Recurse -Force $dir }
if ($failed -gt 0) { Write-Output "world-folder-test: $failed FAILED (the runs are kept in $dir)"; exit 1 }
Write-Output 'world-folder-test: ok'
exit 0
