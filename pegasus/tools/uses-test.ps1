# W243, driven: a split (manifest) world that uses a file (`worldUses`) gives what its one-file form gives. The world is written
# here in both forms, served on loopback https (tools\worldserve.py) and run headless: the one-file form, then the manifest
# form cold and warm (the same file and mesh cache), once with the used file listed in the manifest as a held line (PATH "-")
# and once not listed. Compared: the parts, key counts and mesh hashes; with -Shot, the picture too (--shot, off screen: needs
# the GPU). PEGASUS_MUTANT=split-no-uses (the Loader looks for no used file, as before W243) makes it FAIL.
#   pwsh tools\uses-test.ps1 [-Shot] [-Keep DIR]
param([switch]$Shot, [string]$Keep = '')
$here = Split-Path -Parent $PSCommandPath
$exe = (Resolve-Path (Join-Path $here '..\build\release\pegasus.exe')).Path
$env:PATH += ';C:\libs\SDL3-3.4.16\lib\x64'
$others = Get-Process browser, guidebrowser, pegasus, pegasus-server -ErrorAction SilentlyContinue | Where-Object { -not $_.HasExited -and $_.Path -notlike 'C:\src\pegasus3d-wt-*' }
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
part shelf
  part crate
    field size: number = 1
    part body: box(x: -size ..= size, y: 0 ..= size * 2, z: -size ..= size), material: plain(color(0.6, 0.4, 0.2))
    part lid: box(x: -size ..= size, y: size * 2 ..= size * 2.2, z: -size ..= size), material: plain(color(0.8, 0.2, 0.2))
  part post: box(x: -0.2 ..= 0.2, y: 0 ..= 3, z: -0.2 ..= 0.2), material: plain(color(0.2, 0.3, 0.8))
'@
# the world, cut into files at part boundaries: parts before the first copy, copies, and parts after them
$pieces = [ordered]@{
  'a.ddd' = @'
part w
  worldUses(file: "lib.ddd")
  part floor: box(x: -8 ..= 8, y: -0.2 ..= 0, z: -12 ..= 2), material: plain(color(0.4, 0.5, 0.4))
'@
  'b.ddd' = '  part near: lib.shelf.crate, at: (-2, 0, -6)'
  'c.ddd' = '  part big: lib.shelf.crate(size: 1.5), at: (2.5, 0, -8)'
  'd.ddd' = '  part post: lib.shelf.post, at: (0, 0, -7)'
  'e.ddd' = '  part end: box(x: -1 ..= 1, y: 0 ..= 0.5, z: -1 ..= 1), material: plain(color(0.9, 0.9, 0.2)), at: (0, 0, -4)'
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
[IO.File]::WriteAllText((Join-Path $served 'listed.world'), (($lines + (Line 'lib.ddd' '-')) -join "`n") + "`n")
[IO.File]::WriteAllText((Join-Path $served 'unlisted.world'), ($lines -join "`n") + "`n")

$certs = Join-Path $dir 'certs'
$null = & (Join-Path $here 'selfsigned.ps1') $certs
$env:PEGASUS_TEST_TRUST_CA = Join-Path $certs 'cert.pem'
$outLog = Join-Path $dir 'server.out'
$errLog = Join-Path $dir 'server.err'
$server = Start-Process python -ArgumentList @('-u', (Join-Path $here 'worldserve.py'), $served, '--port', '0', '--mbit', '8', '--latency-ms', '40',
  '--delay', 'b.ddd=100', '--delay', 'c.ddd=200', '--delay', 'lib.ddd=500', '--delay', 'd.ddd=900', '--delay', 'e.ddd=1300', '--tls',(Join-Path $certs 'cert.pem'), (Join-Path $certs 'key.pem')) `
  -RedirectStandardOutput $outLog -RedirectStandardError $errLog -PassThru -WindowStyle Hidden
$failed = 0
function Check($what, $good) { if ($good) { Write-Output "PASS $what" } else { Write-Output "FAIL $what"; $script:failed++ } }
try {
  $port = 0
  for ($i = 0; $i -lt 50 -and $port -eq 0; $i++) {
    Start-Sleep -Milliseconds 100
    if ((Test-Path $outLog) -and ((Get-Content $outLog -Raw) -match 'on (\d+)')) { $port = [int]$Matches[1] }
  }
  if ($port -eq 0) { Write-Output 'the server did not start'; exit 3 }

  # ($steps: run headless even with -Shot; a world missing its used file never lands every key, so a shot of it would never come)
  function Open-World($name, $run, [switch]$steps) {
    $before = (Get-Content $errLog -ErrorAction SilentlyContinue | Measure-Object).Count
    $arg = @('--world', "https://127.0.0.1:$port/$name", '--keys-from', (Join-Path $served 'one.ddd'), '--no-audio')
    # (--keys-from names the one-file form, whose used file is added to it: both forms are checked against its key count)
    # (--shot-after: Render takes a shot once the keys are resident, which with a warm cache and a late file can be before the
    # whole world's parts reach it; step 300 is 5 s in, well after the last file)
    if ($Shot -and -not $steps) { $arg +=@('--shot', (Join-Path $dir "$run.bmp"), '--shot-after', '300') } else { $arg += @('--steps', '900') }
    $env:PEGASUS_MESH_HASHES = '1'
    $out = & $exe @arg 2>&1 | Out-String
    $code = $LASTEXITCODE
    Set-Content -Path (Join-Path $dir "$run.txt") -Value $out
    $log = @(Get-Content $errLog -ErrorAction SilentlyContinue | Select-Object -Skip $before | Where-Object { $_ -match ' GET /' })
    $summary = @([regex]::Matches($out, '\d+ parts, \d+ distinct mesh keys, \d+ distinct material keys') | ForEach-Object Value) -join ';'
    $hashes = @($out -split "`r?`n" | Where-Object { $_ -match '^meshhash ' } | Sort-Object -Unique) -join "`n"
    [pscustomobject]@{ out = $out; code = $code; summary = $summary; hashes = $hashes
      fetched = @($log | ForEach-Object { if ($_ -match ' GET /(\S+)') { $Matches[1] } })
      bmp = if ($Shot -and (Test-Path (Join-Path $dir "$run.bmp"))) { (Get-FileHash (Join-Path $dir "$run.bmp")).Hash } else { '' } }
  }

  # the one-file form: what the split forms must give (the used file is added by the Loader's one-file branch)
  $env:PEGASUS_MESH_CACHE = Join-Path $dir 'cache-one'
  $one = Open-World 'one.ddd' 'one'
  Check "one file: ok, $($one.summary)" (($one.code -eq 0) -and $one.summary -and $one.hashes)

  foreach ($form in 'listed', 'unlisted') {
    $env:PEGASUS_MESH_CACHE = Join-Path $dir "cache-$form"
    foreach ($temp in 'cold', 'warm') {
      $r = Open-World "$form.world" "$form-$temp"
      Check "$form ${temp}: ok (exit $($r.code))" (($r.code -eq 0) -and $r.out -match 'pegasus: ok')
      Check "$form ${temp}: the same parts and key counts ($($r.summary))" ($r.summary -ceq $one.summary)
      Check "$form ${temp}: the same mesh hashes" ($r.hashes -ceq $one.hashes)
      Check "$form ${temp}: nothing declared early reads otherwise" ($r.out -notmatch 'read differently|differ from the')
      if ($Shot) { Check "$form ${temp}: the same picture" ($r.bmp -and $r.bmp -eq $one.bmp) }
      Write-Output "  fetched: $($r.fetched -join ' ')"
      $early = @([regex]::Matches($r.out, '(\d+) parts declared early \((\d+) of') | ForEach-Object { "$($_.Groups[1].Value)@$($_.Groups[2].Value)" })
      Write-Output "  declared early (parts@files): $($early -join ' ')"
      # copies are declared early once the used file is in (the copies make more than the one part before them)
      if ($temp -eq 'cold') { Check "$form cold: copies from the used file are declared early once it is in" (@($early | Where-Object { [int]($_ -split '@')[0] -gt 1 }).Count -gt 0) }
    }
    if ($form -eq 'listed') { Check 'listed warm: the held file is kept by its hash, not fetched again' ($r.fetched -notcontains 'lib.ddd') }
  }

  # a held line whose hash is wrong: the used file is left out and said, the rest of the world stays
  $bad = $lines + "lib.ddd $((Get-Item (Join-Path $served 'lib.ddd')).Length) $('0' * 64) -"
  [IO.File]::WriteAllText((Join-Path $served 'bad.world'), ($bad -join "`n") + "`n")
  $env:PEGASUS_MESH_CACHE = Join-Path $dir 'cache-bad'
  $r = Open-World 'bad.world' 'bad' -steps
  Check "a held file of the wrong hash is left out and said ($($r.summary))" ($r.out -match 'file lib\.ddd \(subtree -\) left out: its hash is' -and $r.summary -cne $one.summary)

  # a used file that cannot be had: said, and the rest of the world stays
  Remove-Item (Join-Path $served 'lib.ddd')
  $env:PEGASUS_MESH_CACHE = Join-Path $dir 'cache-gone'
  $r = Open-World 'unlisted.world' 'gone' -steps
  Check "a used file that cannot be fetched is said ($($r.summary))" ($r.out -match 'which could not be fetched: the copies from it are left out' -and $r.summary -cne $one.summary)
}
finally {
  if ($server -and -not $server.HasExited) { Stop-Process -Id $server.Id -Force }
}
if ($failed -eq 0) { Write-Output 'uses-test: ok'; if (-not $Keep) { Remove-Item -Recurse -Force $dir }; exit 0 }
Write-Output "uses-test: FAILED ($failed) - runs kept in $dir"
exit 1
