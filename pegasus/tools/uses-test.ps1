# W243 and W247, driven: a split (manifest) world that uses a file (`worldUses`) gives what its one-file form gives. The world is
# written here in both forms, served on loopback https (tools\worldserve.py) and run headless: the one-file form, then the
# manifest form with the used file listed as a held line (PATH "-"), cold and warm (the same file and mesh cache), as written here
# and as tools\splitworld.py writes it. Compared: the parts, key counts and mesh hashes. A used file that is not listed (refused,
# never fetched), of the wrong hash, or missing (split and one-file) leaves out the three copies from it, counted, and the world
# opens with the rest, the same in every case.
# With -Shot (--shot, off screen: needs the GPU), also: the pictures agree; a shot of a world whose files come late, with a warm
# mesh cache, waits for the whole world; and a shot of a world that never opens ends on its bound, with no picture.
#   pwsh tools\uses-test.ps1 [-Shot] [-Keep DIR]
param([switch]$Shot, [string]$Keep = '')
$here = Split-Path -Parent $PSCommandPath
. (Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'testenv.ps1')   # W408: the test window stays off the screen
$exe = (Resolve-Path (Join-Path $here '..\build\release\pegasus.exe')).Path
$env:PATH += ';C:\libs\SDL3-3.4.16\lib\x64'
$others = Get-Process browser, guidebrowser, pegasus, pegasus-server, pegasusserver -ErrorAction SilentlyContinue | Where-Object { -not $_.HasExited -and $_.Path -notlike 'C:\src\pegasus3d-wt-*' }
if ($others) { Write-Output "a browser outside the lane worktrees is running ($($others.Id -join ',')): not running"; exit 2 }

$dir = Join-Path $env:TEMP "uses-test-$PID"
if ($Keep) { $dir = $Keep }
$served = Join-Path $dir 'served'
$null = New-Item -ItemType Directory -Force $served

function Save($name, $text) { [IO.File]::WriteAllText((Join-Path $served $name), $text.Replace("`r`n", "`n") + "`n") }
function Line($name, $path) {
  $f = Join-Path $served $name
  "$name $((Get-Item $f).Length) $((Get-FileHash $f -Algorithm SHA256).Hash.ToLower()) $path"
}

# the used file: a design with a part of its own, and a shape
$lib = @'
world shelf {
  part crate {
    field size: number = 1;
    part body: box(width: size - (-size), height: size * 2, depth: size - (-size)), material: matte(color(0.6, 0.4, 0.2)), at: ((-size + size) / 2, 0, (-size + size) / 2);
    part lid: box(width: size - (-size), height: size * 2.2 - size * 2, depth: size - (-size)), material: matte(color(0.8, 0.2, 0.2)), at: ((-size + size) / 2, size * 2, (-size + size) / 2);
  }
  part post: box(width: 0.4, height: 3, depth: 0.4), material: matte(color(0.2, 0.3, 0.8));
}
'@
# the world, cut into files at part boundaries: parts before the first copy, copies, and parts after them
$pieces = [ordered]@{
  'a.ddd' = @'
world w {
  worldUses(file: "lib.ddd");
  part floor: box(width: 16, height: 0.2, depth: 14), material: matte(color(0.4, 0.5, 0.4)), at: (0, -0.2, -5);
'@
  'b.ddd' = '  part near: lib.shelf.crate, at: (-2, 0, -6);'
  'c.ddd' = '  part big: lib.shelf.crate(size: 1.5), at: (2.5, 0, -8);'
  'd.ddd' = '  part post: lib.shelf.post, at: (0, 0, -7);'
  'e.ddd' = @'
  part end: box(width: 2, height: 0.5, depth: 2), material: matte(color(0.9, 0.9, 0.2)), at: (0, 0, -4);
}
'@
}
$paths = @{ 'a.ddd' = 'w'; 'b.ddd' = 'w.near'; 'c.ddd' = 'w.big'; 'd.ddd' = 'w.post'; 'e.ddd' = 'w.end' }
Save 'lib.ddd' $lib
# comment lines make each file big enough that the Loader reads a prefix again as the next arrives (PREFIX_GROWTH), and the
# server's delays bring them in this order: floor, near, big | the used file | post, end. So a prefix is read with the copies'
# lines in and the used file not (they are held back), and later ones with it (they are declared early)
$pad = @{ 'a.ddd' = 0; 'b.ddd' = 50; 'c.ddd' = 130; 'd.ddd' = 320; 'e.ddd' = 700 }
$whole = ''
foreach ($n in $pieces.Keys) {
  $text = $pieces[$n]
  for ($i = 0; $i -lt $pad[$n]; $i++) { $text += "`n// padding padding padding padding padding padding padding padding" }
  Save $n $text
  $whole += [IO.File]::ReadAllText((Join-Path $served $n))
}
[IO.File]::WriteAllText((Join-Path $served 'one.ddd'), $whole)
$lines = @($pieces.Keys | ForEach-Object { Line $_ $paths[$_] })
$libLine = Line 'lib.ddd' '-'
[IO.File]::WriteAllText((Join-Path $served 'listed.world'), (($lines + $libLine) -join "`n") + "`n")
[IO.File]::WriteAllText((Join-Path $served 'unlisted.world'), ($lines -join "`n") + "`n")
$bad = $lines + "lib.ddd $((Get-Item (Join-Path $served 'lib.ddd')).Length) $('0' * 64) -"
[IO.File]::WriteAllText((Join-Path $served 'bad.world'), ($bad -join "`n") + "`n")

$failed = 0
function Check($what, $good) { if ($good) { Write-Output "PASS $what" } else { Write-Output "FAIL $what"; $script:failed++ } }

# splitworld.py lists the used file, with its size and hash
$null = python (Join-Path $here 'splitworld.py') (Join-Path $served 'one.ddd') (Join-Path $served 'py') one
$held = @(Get-Content (Join-Path $served 'py\one.world') -ErrorAction SilentlyContinue | Where-Object { $_ -match ' -$' })
Check "splitworld.py lists the used file with its size and hash ($held)" ($held.Count -eq 1 -and $held[0] -ceq $libLine)

$certs = Join-Path $dir 'certs'
$null = & (Join-Path $here 'selfsigned.ps1') $certs
$env:PEGASUS_TEST_TRUST_CA = Join-Path $certs 'cert.pem'
$outLog = Join-Path $dir 'server.out'
$errLog = Join-Path $dir 'server.err'
$server = Start-Process python -ArgumentList @('-u', (Join-Path $here 'worldserve.py'), $served, '--port', '0', '--mbit', '8', '--latency-ms', '40',
  '--delay', 'b.ddd=100', '--delay', 'c.ddd=200', '--delay', 'lib.ddd=500', '--delay', 'd.ddd=900', '--delay', 'e.ddd=1300', '--tls',(Join-Path $certs 'cert.pem'), (Join-Path $certs 'key.pem')) `
  -RedirectStandardOutput $outLog -RedirectStandardError $errLog -PassThru -WindowStyle Hidden
try {
  $port = 0
  for ($i = 0; $i -lt 50 -and $port -eq 0; $i++) {
    Start-Sleep -Milliseconds 100
    if ((Test-Path $outLog) -and ((Get-Content $outLog -Raw) -match 'on (\d+)')) { $port = [int]$Matches[1] }
  }
  if ($port -eq 0) { Write-Output 'the server did not start'; exit 3 }

  # One run of the world at $name: headless, or with -AsShot a shot (no --shot-after: the shot itself waits for the world).
  # $counted: the one-file form's key count is checked (not for a world that is meant to lose its copies)
  function Open-World($name, $run, [switch]$AsShot, [switch]$counted, [int]$ShotAfter = 0) {
    $before = (Get-Content $errLog -ErrorAction SilentlyContinue | Measure-Object).Count
    $arg = @('--world', "https://127.0.0.1:$port/$name", '--no-audio')
    if ($counted) { $arg += @('--keys-from', (Join-Path $served 'one.ddd')) }
    $bmp = Join-Path $dir "$run.bmp"
    if ($AsShot) { $arg += @('--shot', $bmp); if ($ShotAfter -gt 0) { $arg += @('--shot-after', $ShotAfter) } } else { $arg += @('--steps', '900') }
    $env:PEGASUS_MESH_HASHES = '1'
    $watch = [Diagnostics.Stopwatch]::StartNew()
    $out = & $exe @arg 2>&1 | Out-String
    $code = $LASTEXITCODE
    $seconds = $watch.Elapsed.TotalSeconds
    Set-Content -Path (Join-Path $dir "$run.txt") -Value $out
    $log = @(Get-Content $errLog -ErrorAction SilentlyContinue | Select-Object -Skip $before | Where-Object { $_ -match ' GET /' })
    $summary = @([regex]::Matches($out, '\d+ parts, \d+ distinct mesh keys, \d+ distinct material keys') | ForEach-Object Value) -join ';'
    $hashes = @($out -split "`r?`n" | Where-Object { $_ -match '^meshhash ' } | Sort-Object -Unique) -join "`n"
    $lost = if ($out -match 'after the builds: (\d+) parts left out') { [int]$Matches[1] } else { 0 }
    [pscustomobject]@{ out = $out; code = $code; summary = $summary; hashes = $hashes; lost = $lost; seconds = $seconds
      fetched = @($log | ForEach-Object { if ($_ -match ' GET /(\S+)') { $Matches[1] } })
      bmp = if (Test-Path $bmp) { (Get-FileHash $bmp).Hash } else { '' } }
  }

  # the one-file form: what the split forms must give (the used file is added by the Loader's one-file branch)
  $env:PEGASUS_MESH_CACHE = Join-Path $dir 'cache-one'
  $one = Open-World 'one.ddd' 'one' -counted
  Check "one file: ok, $($one.summary)" (($one.code -eq 0) -and $one.summary -and $one.hashes -and $one.lost -eq 0)
  if ($Shot) {
    $onePicture = (Open-World 'one.ddd' 'one-shot' -AsShot -counted).bmp
    Check 'one file: a shot is taken' ($onePicture -ne '')
  }

  foreach ($form in 'listed', 'py/one') {
    $tag = $form.Replace('/', '-')
    $env:PEGASUS_MESH_CACHE = Join-Path $dir "cache-$tag"
    foreach ($temp in 'cold', 'warm') {
      $r = Open-World "$form.world" "$tag-$temp" -counted
      Check "$tag ${temp}: ok (exit $($r.code))" (($r.code -eq 0) -and $r.out -match 'pegasus: ok' -and $r.lost -eq 0)
      Check "$tag ${temp}: the same parts and key counts ($($r.summary))" ($r.summary -ceq $one.summary)
      Check "$tag ${temp}: the same mesh hashes" ($r.hashes -ceq $one.hashes)
      Check "$tag ${temp}: nothing declared early reads otherwise" ($r.out -notmatch 'read differently|differ from the')
      Write-Output "  fetched: $($r.fetched -join ' ')"
      $early = @([regex]::Matches($r.out, '(\d+) parts declared early \((\d+) of') | ForEach-Object { "$($_.Groups[1].Value)@$($_.Groups[2].Value)" })
      Write-Output "  declared early (parts@files): $($early -join ' ')"
      # copies are declared early once the used file is in (the copies make more than the one part before them)
      if ($form -eq 'listed' -and $temp -eq 'cold') { Check "$tag cold: copies from the used file are declared early once it is in" (@($early | Where-Object { [int]($_ -split '@')[0] -gt 1 }).Count -gt 0) }
      if ($Shot) {
        $s = Open-World "$form.world" "$tag-$temp-shot" -AsShot -counted
        Check "$tag ${temp}: the same picture" ($s.bmp -and $s.bmp -eq $onePicture)
      }
    }
    if ($form -eq 'listed') { Check 'listed warm: the held file is kept by its hash, not fetched again' ($r.fetched -notcontains 'lib.ddd') }
  }
  if ($Shot) {
    # the meshes of every part are in the cache and no file is: the first parts are resident at once, the rest come late
    $env:PEGASUS_MESH_CACHE = Join-Path $dir 'cache-late'
    Copy-Item -Recurse (Join-Path $dir 'cache-one') $env:PEGASUS_MESH_CACHE
    $s = Open-World 'listed.world' 'late' -AsShot -counted
    Check "late files, warm mesh cache: the shot waits for the whole world (exit $($s.code))" ($s.code -eq 0 -and $s.bmp -and $s.bmp -eq $onePicture)
  }

  # a used file refused, wrong or missing: said, its three copies left out and counted, the world opens with the rest
  $script:without = $null
  function Check-Without($name, $tag, $said, $fetches) {
    $env:PEGASUS_MESH_CACHE = Join-Path $dir "cache-$tag"
    $r = Open-World $name $tag
    Check "${tag}: said" ($r.out -match $said)
    Check "${tag}: the three copies are left out and counted ($($r.lost)), and the driven run fails" ($r.lost -eq 3 -and $r.code -eq 1)
    Check "${tag}: the world opens with the rest ($($r.summary))" ($r.summary -and $r.summary -cne $one.summary -and $r.hashes)
    if ($script:without) { Check "${tag}: the same parts and meshes as the other worlds without the file" ($r.summary -ceq $script:without.summary -and $r.hashes -ceq $script:without.hashes) }
    else { $script:without = $r }
    Check "${tag}: lib.ddd fetched $fetches time(s)" (@($r.fetched | Where-Object { $_ -eq 'lib.ddd' }).Count -eq $fetches)
    if ($Shot) {
      # a world read with problems shows a toast naming it for 15 s (WORLD_TOAST_NS, W442): the shot is taken 1200 steps on, after it is gone
      $s = Open-World $name "$tag-shot" -AsShot -ShotAfter 1200
      if (-not $script:withoutPicture) { $script:withoutPicture = $s.bmp }
      Check "${tag}: a shot is taken of the rest, the same each way, and says a part is left out (exit $($s.code))" ($s.bmp -and $s.bmp -eq $script:withoutPicture -and $s.bmp -ne $onePicture -and $s.code -eq 1)
    }
  }
  $script:withoutPicture = ''
  Check-Without 'unlisted.world' 'unlisted' "which its manifest does not list" 0
  Check-Without 'bad.world' 'bad' 'file lib\.ddd \(subtree -\) left out: its hash is' 1
  Remove-Item (Join-Path $served 'lib.ddd')
  Check-Without 'listed.world' 'gone-split' "which could not be had: the copies from it are left out" 1
  Check-Without 'one.ddd' 'gone-one' "which could not be had: the copies from it are left out" 1

  if ($Shot) {
    # a world that never opens: the shot ends on its bound (a build's bound, here 2 s, and a fetch's 30 s), with no picture
    $env:PEGASUS_BUILD_BOUND_MS = '2000'
    $env:PEGASUS_MESH_CACHE = Join-Path $dir 'cache-none'
    $s = Open-World 'none.world' 'none-shot' -AsShot
    Remove-Item Env:PEGASUS_BUILD_BOUND_MS
    Check "a world that never opens: the shot ends, says so, fails and writes nothing ($([int]$s.seconds) s)" ($s.code -eq 1 -and -not $s.bmp -and $s.out -match 'is not written' -and $s.seconds -lt 60)
  }
}
finally {
  if ($server -and -not $server.HasExited) { Stop-Process -Id $server.Id -Force }
}
if ($failed -eq 0) { Write-Output 'uses-test: ok'; if (-not $Keep) { Remove-Item -Recurse -Force $dir }; exit 0 }
Write-Output "uses-test: FAILED ($failed) - runs kept in $dir"
exit 1
