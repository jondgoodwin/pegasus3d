# Covers: pegasuscore/src/worldfetch.cone, webfetch/src/webfetch.cone, pegasuscore/src/loaderactor.cone, conescript/src/imports.cone, pegasusserver/src/pegasusserver.cone, pegasus/tools/worldserve.py
# One way to load a world's files (29 Dec): the same small world (a main file, a piece in a subfolder, an item from ../shelf/ with
# its own picture, that item importing another, and a state file whose rule names an imported part) opened from disk, by HTTP, and
# from a server with a visitor; a server started with --world-dir and --world-url; a disk world importing a library from the web;
# redirects, followed and refused; refused and missing files, told once while the rest runs. About a minute.
#   pwsh tools\one-loader-test.ps1 [-Keep DIR]
# Needs pegasus.exe and pegasusserver.exe built (release).
param([string]$Keep = '')
$here = Split-Path -Parent $PSCommandPath
. (Join-Path $here 'testenv.ps1')                                     # W408: the test window stays off the screen
$exe = (Resolve-Path (Join-Path $here '..\build\release\pegasus.exe')).Path
$serverExe = (Resolve-Path (Join-Path $here '..\..\pegasusserver\build\release\pegasusserver.exe')).Path

$dir = Join-Path $env:TEMP "one-loader-test-$PID"
if ($Keep) { $dir = $Keep }
$null = New-Item -ItemType Directory -Force $dir
$dir = (Resolve-Path $dir).Path
$root = Join-Path $dir 'world'
$env:PEGASUS_BROWSER_FILE = Join-Path $dir 'person.txt'
$env:PEGASUS_MESH_HASHES = '1'

$failed = 0
function Check($what, $good) { if ($good) { Write-Output "PASS $what" } else { Write-Output "FAIL $what"; $script:failed++ } }
function Count($text, $what) { [regex]::Matches($text, [regex]::Escape($what)).Count }
function Save($path, $text) {
  $full = Join-Path $root $path
  $null = New-Item -ItemType Directory -Force (Split-Path $full)
  [IO.File]::WriteAllText($full, $text.Replace("`r`n", "`n") + "`n")
}
function Result($out, $code) {
  [pscustomobject]@{ out = $out; code = $code
    parts = if ($out -match '(\d+) parts, \d+ distinct mesh keys') { [int]$Matches[1] } else { 0 }
    hashes = @($out -split "`r?`n" | Where-Object { $_ -match '^meshhash \S+ \d+$' } | ForEach-Object { ($_ -split ' ')[2] } | Sort-Object) -join ' '
    problems = @($out -split "`r?`n" | Where-Object { $_ -match '\.ddd:\d+:' }) }
}
function Open-World($world, $run, [int]$steps = 200) {
  $env:PEGASUS_MESH_CACHE = Join-Path $dir "cache-$run"
  $out = & $exe --world $world --no-audio --steps $steps 2>&1 | Out-String
  $code = $LASTEXITCODE
  Set-Content -Path (Join-Path $dir "$run.txt") -Value $out
  Result $out $code
}
function Good($r) { $r.code -eq 0 -and $r.problems.Count -eq 0 -and $r.parts -gt 0 -and $r.out -match 'after the builds: 0 parts left out' -and $r.out -cnotmatch 'REFUSED' }

function Wait-Text($file, $pattern, $secs, $proc) {
  $end = (Get-Date).AddSeconds($secs)
  while ((Get-Date) -lt $end) {
    if ((Test-Path $file) -and (Select-String -Path $file -Pattern $pattern -Quiet)) { return $true }
    if ($proc.HasExited) { return $false }
    Start-Sleep -Milliseconds 150
  }
  $false
}
# One server started with $serverArgs, and one visitor who joins it from $world; both outputs
function Visit($serverArgs, $world, $run) {
  $u = New-Object System.Net.Sockets.UdpClient 0; $port = $u.Client.LocalEndPoint.Port; $u.Close()
  $so = Join-Path $dir "$run-server.txt"
  $env:PEGASUS_MESH_CACHE = Join-Path $dir "cache-$run-server"
  $p = Start-Process $serverExe -ArgumentList (@('--port', "$port", '--loopback', '--dev-names', '--until-empty', '--steps', '3600', '--key-dir', (Join-Path $dir 'serverkey')) + $serverArgs) `
    -RedirectStandardOutput $so -RedirectStandardError "$so.err" -PassThru -WindowStyle Hidden
  $visit = Result '' -1
  try {
    if (Wait-Text $so 'Serving on UDP port' 30 $p) {
      $env:PEGASUS_MESH_CACHE = Join-Path $dir "cache-$run"
      $out = & $exe --join "127.0.0.1:$port" --world $world --no-audio --steps 240 2>&1 | Out-String
      $visit = Result $out $LASTEXITCODE
      Set-Content -Path (Join-Path $dir "$run.txt") -Value $out
      $null = $p.WaitForExit(15000)
    }
  } finally {
    if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force; $null = $p.WaitForExit(5000) }
  }
  [pscustomobject]@{ visitor = $visit; server = [string](Get-Content $so -Raw) }
}

# ---- the world
$floor = '  part floor: box(width: 40, height: 0.1, depth: 40), at: (0, -0.1, 0), material: matte(color(0.4, 0.5, 0.4));'
$sun = '  light sun: sunLight(direction: (0.2, 0.6, 0.75), color: color(1, 0.95, 0.88), lux: 70000 lux, castsShadow: true);'
$arrive = "  folder arrivals {`n    arrival start, at: (0, 0, 6), facing: (0, 0, -1);`n  }"
$grey = 'material: matte(color(0.7, 0.6, 0.5))'
$fileAddress = "file:///$($root.Replace('\', '/'))/main/pieces/post.ddd"
Save 'main\main.ddd' "world w {`n  worldState(file: `"main.state.ddd`");`n$floor`n$sun`n  import `"pieces/post`";`n  import `"../shelf/lamp/lamp`";`n  part light1: lamp(), at: (2, 0, 0);`n$arrive`n}"
Save 'main\main.state.ddd' "field held: part = None, mutable: true;`non(clicked(post.peg), [set(held, post.peg), start(transition(held.offset, by: (0, 0.02, 0), over: sim(0.2 s)))]);"
Save 'main\pieces\post.ddd' 'part peg: box(width: 0.4, height: 1, depth: 0.4), material: matte(color(0.8, 0.2, 0.2)), at: (-2, 0, 0);'
Save 'shelf\lamp\lamp.ddd' @'
template lamp {
  import "../bulb/bulb";
  folder finishes { material shade: [pbr(color: color(1, 1, 1), roughness: 1), textured(by: imageFile("wood.png"), size: 1 m)]; }
  part stem: box(width: 0.1, height: 1.2, depth: 0.1), material: matte(color(0.2, 0.2, 0.2));
  part hood: uvBox(box(width: 0.6, height: 0.3, depth: 0.6)), at: (0, 1.2, 0), material: finishes.shade;
  part glow: bulb(), at: (0, 1.5, 0);
}
'@
Save 'shelf\bulb\bulb.ddd' "template bulb {`n  part glass: sphere(radius: 0.1), material: matte(color(0.9, 0.9, 0.6));`n}"
python -I -c "import struct,sys,zlib`ndef ck(t,d): return struct.pack('>I',len(d))+t+d+struct.pack('>I',zlib.crc32(t+d))`nraw=(b'\0'+bytes((150,100,60))*8)*8`nopen(sys.argv[1],'wb').write(b'\x89PNG\r\n\x1a\n'+ck(b'IHDR',struct.pack('>IIBBBBB',8,8,8,2,0,0,0))+ck(b'IDAT',zlib.compress(raw))+ck(b'IEND',b''))" (Join-Path $root 'shelf\lamp\wood.png')

$serverLog = Join-Path $dir 'files.err'
$outLog = Join-Path $dir 'files.out'
# a witness for refused redirects: it listens on 127.0.0.2, another host than the file server's, and nobody may connect
$trap = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Parse('127.0.0.2'), 0)
$trap.Start()
$trapPort = $trap.LocalEndpoint.Port
$redirects = @('--redirect', '/moved/lamp.ddd=/shelf/lamp/lamp.ddd', '--redirect', '/moved/home.ddd=http://10.0.0.1/x.ddd',
  '--redirect', "/moved/disk.ddd=$fileAddress", '--redirect', "/moved/near.ddd=http://127.0.0.2:$trapPort/x.ddd")
$files = Start-Process python -ArgumentList (@('-u', (Join-Path $here 'worldserve.py'), $root, '--port', '0') + $redirects) `
  -RedirectStandardOutput $outLog -RedirectStandardError $serverLog -PassThru -WindowStyle Hidden
try {
  $port = 0
  for ($i = 0; $i -lt 100 -and $port -eq 0 -and -not $files.HasExited; $i++) {
    Start-Sleep -Milliseconds 100
    if ((Test-Path $outLog) -and ((Get-Content $outLog -Raw) -match 'on (\d+)')) { $port = [int]$Matches[1] }
  }
  if ($port -eq 0) { Write-Output 'FAIL the file server did not start'; exit 1 }
  $base = "http://127.0.0.1:$port"
  function Asked($path) { @(Get-Content $serverLog | Where-Object { $_ -match (" GET " + [regex]::Escape($path) + '$') }).Count }

  # ---- the same world three ways
  $disk = Open-World (Join-Path $root 'main\main.ddd') 'disk'
  Check "from disk: ok, $($disk.parts) parts" (Good $disk)
  $web = Open-World "$base/main/main.ddd" 'http'
  Check "by HTTP: ok, $($web.parts) parts" (Good $web)
  Check "disk and HTTP: the same part count and mesh hashes" ($disk.parts -eq $web.parts -and $disk.hashes -and $disk.hashes -ceq $web.hashes)
  $served = Visit @('--world', "$base/main/main.ddd") "$base/main/main.ddd" 'served'
  $v = $served.visitor
  Check "a server started with --world ADDRESS, one visitor: joins" ($served.server -match 'joined' -and $v.code -eq 0 -and $v.problems.Count -eq 0)
  Check "the visitor: the same part count and mesh hashes ($($v.parts) parts)" ($v.parts -eq $disk.parts -and $v.hashes -ceq $disk.hashes)

  # ---- the way the live services start
  $live = Visit @('--world-dir', (Join-Path $root 'main'), '--world-url', "$base/main/main.ddd") "$base/main/main.ddd" 'live'
  $v = $live.visitor
  Check "--world-dir with --world-url, a world with imports: a visitor joins, the same parts and hashes" `
    ($live.server -match 'joined' -and $v.code -eq 0 -and $v.problems.Count -eq 0 -and $v.parts -eq $disk.parts -and $v.hashes -ceq $disk.hashes)

  # ---- a disk world importing a library from the web, with its picture
  Save 'main\borrow.ddd' "world b {`n$floor`n$sun`n  import `"$base/shelf/lamp/lamp`";`n  part light1: lamp(), at: (2, 0, 0);`n$arrive`n}"
  $before = Asked '/shelf/lamp/wood.png'
  $b = Open-World (Join-Path $root 'main\borrow.ddd') 'borrow'
  Check "a disk world with a library from the web: ok, $($b.parts) parts" ((Good $b) -and $b.parts -eq $disk.parts - 1)
  Check "its picture is fetched from the web" ((Asked '/shelf/lamp/wood.png') -gt $before)

  # ---- a redirect: followed, and the file's own short paths start where it was finally found
  Save 'main\moved.ddd' "world m {`n$floor`n$sun`n  import `"../moved/lamp`";`n  part light1: lamp(), at: (2, 0, 0);`n$arrive`n}"
  $m = Open-World "$base/main/moved.ddd" 'moved'
  Check "a redirected import: ok, $($m.parts) parts" ((Good $m) -and $m.parts -eq $disk.parts - 1)
  Check "its own paths start from where it was found" ((Asked '/bulb/bulb.ddd') -eq 0 -and (Asked '/moved/wood.png') -eq 0 -and (Count $m.out "$base/bulb") -eq 0)

  # ---- redirects refused: told once, the rest runs
  foreach ($c in @(@('home', 'http://10.0.0.1/x.ddd'), @('disk', $fileAddress), @('near', "http://127.0.0.2:$trapPort/x.ddd"))) {
    $name = $c[0]
    Save "main\to-$name.ddd" "world r {`n$floor`n  import `"../moved/$name`";`n$arrive`n}"
    $r = Open-World "$base/main/to-$name.ddd" "to-$name"
    Check "a redirect to $($c[1]): refused, told once" ((Count $r.out "REFUSED redirect to $($c[1])") -eq 1)
    Check "... and the rest runs ($($r.parts) parts), with no request made there" ($r.parts -ge 1 -and (Count $r.out "$($c[1]) cannot") -eq 0 -and -not $trap.Pending())
  }

  # (a disk world is read twice by a headless or window run, once to count its keys: what the web client says is still said once)
  Save 'main\disk-home.ddd' "world r {`n$floor`n  import `"$base/moved/home`";`n$arrive`n}"
  $r = Open-World (Join-Path $root 'main\disk-home.ddd') 'disk-home'
  Check "a disk world, a library redirected to the home network: refused, told once, the rest runs" `
    ((Count $r.out 'REFUSED redirect to http://10.0.0.1/x.ddd') -eq 1 -and $r.problems.Count -eq 1 -and $r.parts -ge 1)

  # ---- files named file:/// from the web, and a file that is missing: each told once, at its line
  Save 'main\bad.ddd' "world bad {`n$floor`n  import `"$fileAddress`";`n$arrive`n}"
  $bad = Open-World "$base/main/bad.ddd" 'bad'
  Check "a world on the web naming file:///: refused, told once, the rest runs" `
    ($bad.problems.Count -eq 1 -and $bad.problems[0] -match 'bad\.ddd:3:' -and $bad.parts -ge 1)
  Save 'shelf\sly\sly.ddd' "template sly {`n  import `"$fileAddress`";`n  part knob: box(width: 0.2, height: 0.2, depth: 0.2), $grey;`n}"
  Save 'main\lent.ddd' "world l {`n$floor`n  import `"$base/shelf/sly/sly`";`n  part s: sly(), at: (1, 0, 0);`n$arrive`n}"
  $sly = Open-World (Join-Path $root 'main\lent.ddd') 'lent'
  Check "a library on the web naming file:///, in a disk world: refused, told once, the rest runs" `
    ($sly.problems.Count -eq 1 -and $sly.problems[0] -match 'sly\.ddd:2:' -and $sly.parts -ge 2)
  Save 'main\missing.ddd' "world n {`n$floor`n  import `"nothing`";`n$arrive`n}"
  foreach ($c in @(@('disk', (Join-Path $root 'main\missing.ddd')), @('HTTP', "$base/main/missing.ddd"))) {
    $r = Open-World $c[1] "missing-$($c[0])"
    Check "a missing import, $($c[0]): told once, at its line, and the rest runs" `
      ($r.problems.Count -eq 1 -and $r.problems[0] -match 'missing\.ddd:3:.*nothing' -and (Count $r.out 'there is no file "nothing"') -eq 1 -and $r.parts -ge 1)
  }
} finally {
  $trap.Stop()
  if (-not $files.HasExited) { Stop-Process -Id $files.Id -Force }
  Remove-Item Env:PEGASUS_MESH_HASHES, Env:PEGASUS_MESH_CACHE, Env:PEGASUS_BROWSER_FILE -ErrorAction SilentlyContinue
}

if (-not $Keep -and $failed -eq 0) { Remove-Item -Recurse -Force $dir }
if ($failed -gt 0) { Write-Output "one-loader-test: $failed FAILED (the runs are kept in $dir)"; exit 1 }
Write-Output 'one-loader-test: ok'
exit 0
