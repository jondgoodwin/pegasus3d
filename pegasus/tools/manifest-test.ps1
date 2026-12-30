# Covers: pegasuscore/src/worldfetch.cone, pegasuscore/src/loaderactor.cone, conescript/src/worldfiles.cone, pegasus/tools/splitworld.py, pegasus/tools/worldserve.py, pegasus/tools/selfsigned.ps1, pegasus/tools/fixtures/first.ddd
# The manifest's driven tests, end to end: serve a split world (tools\worldserve.py, over a slowed link), open it with pegasus
# headless, and read the server's request log and the run's own lines. Run from anywhere:
#   pwsh tools\manifest-test.ps1 [-Mbit 1] [-LatencyMs 100]
# 1. a first open fetches the manifest and every file; a second open of the unchanged world, with the same cache, fetches the
#    manifest and NO file;
# 2. a file whose hash is wrong (same size) is left out, said once, and only its subtree is missing (the run's key count, read
#    from a local copy that leaves the same file out, agrees);
# 3. a file whose size is wrong does the same;
# 4. the world mended: only the file that was left out is fetched, the rest are kept by content.
# 5. a manifest path that does not match the file's own first part: that file is left out;
# 6. a manifest that is a fault does not open the world;
# 7. a file left out in the middle of a world cut deeper (a child's file follows the file that opened its parent): the later files keep
#    their places, so only that one file is left out (W144: a file's place is worked out from its own text);
# 8. the last file is slow: the parts of the files that are in are declared and drawn before it arrives, and the world's rules and
#    derives start only after it ("sim: world ..., rules verified" comes after "bytes of world in"). PEGASUS_MUTANT=rules-early starts
#    them with the first file, and makes (8) FAIL.
# 9. the parts declared early stop before the first part whose place a formula gives (its own 'at:', or that of a part it is inside):
#    a world with a part before, a formula part (in a second world, a group with such an 'at:' holding one) and a part after, its last
#    file slow, declares only the part before early. PEGASUS_MUTANT=formula-place-early declares them all, and makes (9) FAIL.
# Tests 2 and 3 use a fresh cache each: a file kept by its hash is never fetched, so a cache that held the right file would hide
# the wrong one. PEGASUS_MUTANT=manifest-skip-hash makes (2) FAIL (the file is not left out). Prints PASS or FAIL for each; stops
# the server. Exit 0 only if every test passed.
param(
  [double]$Mbit = 1,
  [double]$LatencyMs = 100,
  [string]$World = '',
  [switch]$Tls              # serve https:// with a self-signed certificate (tools\selfsigned.ps1) that pegasus trusts by its test switch
)
$here = Split-Path -Parent $PSCommandPath
. (Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'testenv.ps1')   # W408: the test window stays off the screen
$exe = Join-Path $here '..\build\release\pegasus.exe'
if (-not $World) {
  # the world is cut from tools\fixtures\first.ddd as the test starts, into a folder of this test's own under the build folder
  $cutDir = Join-Path $here '..\build\tests\manifest-test-cut'
  Remove-Item -Recurse -Force $cutDir -ErrorAction SilentlyContinue
  # A manifest world carries no state file, and test 8 needs rules in the world's own text. So the text cut is first.ddd with its
  # worldState line replaced by the state file's lines (they are the root part's own, indented as its children), as the world was
  # when the pieces were first checked in.
  $inlineDir = Join-Path $here '..\build\tests\manifest-test-inline'
  Remove-Item -Recurse -Force $inlineDir -ErrorAction SilentlyContinue
  New-Item -ItemType Directory -Force $inlineDir | Out-Null
  $stateLines = @(Get-Content (Join-Path $here 'fixtures\first.state.ddd') | ForEach-Object { if ($_.Trim()) { '  ' + $_ } else { $_ } })
  $firstLines = @(Get-Content (Join-Path $here 'fixtures\first.ddd') | Where-Object { $_ -notmatch '^\s*worldState\(file:' })
  # (W514: the world is a block now, so the state lines go in before its closing brace)
  $last = $firstLines.Count - 1
  while ($last -ge 0 -and $firstLines[$last] -notmatch '^\}') { $last-- }
  Set-Content -Path (Join-Path $inlineDir 'first.ddd') -Value (@($firstLines[0..($last - 1)]) + $stateLines + @($firstLines[$last..($firstLines.Count - 1)])) -Encoding ascii
  python (Join-Path $here 'splitworld.py') (Join-Path $inlineDir 'first.ddd') $cutDir first | Out-Null
  if ($LASTEXITCODE -ne 0) { Write-Output 'FAIL: splitworld.py could not cut tools\fixtures\first.ddd'; exit 1 }
  $World = Join-Path $cutDir 'first.world'
  Write-Output "cut tools\fixtures\first.ddd into $(@(Get-Content $World | Where-Object { $_ -match '^\S+ \d+ ' }).Count) files in $((Resolve-Path $cutDir).Path)"
}
$src = Split-Path -Parent (Resolve-Path $World).Path
$name = Split-Path -Leaf $World

$tmp = Join-Path $env:TEMP "manifest-test-$PID"
$served = Join-Path $tmp 'served'
New-Item -ItemType Directory -Force $served | Out-Null
Copy-Item (Join-Path $src '*') $served
$outLog = Join-Path $tmp 'server.out'
$errLog = Join-Path $tmp 'server.err'
$scheme = 'http'
$tlsArgs = @()
if ($Tls) {
  $scheme = 'https'
  $certs = Join-Path $tmp 'certs'
  $null = & (Join-Path $here 'selfsigned.ps1') $certs
  $tlsArgs = @('--tls', (Join-Path $certs 'cert.pem'), (Join-Path $certs 'key.pem'))
  $env:PEGASUS_TEST_TRUST_CA = Join-Path $certs 'cert.pem'
}
$server = Start-Process python -ArgumentList (@('-u', (Join-Path $here 'worldserve.py'), $served, '--port', '0', '--mbit', $Mbit, '--latency-ms', $LatencyMs) + $tlsArgs) `
  -RedirectStandardOutput $outLog -RedirectStandardError $errLog -PassThru -WindowStyle Hidden
$failed = 0
function Check($what, $good) {
  if ($good) { Write-Output "PASS $what" } else { Write-Output "FAIL $what"; $script:failed++ }
}
try {
  $port = 0
  for ($i = 0; $i -lt 50 -and $port -eq 0; $i++) {
    Start-Sleep -Milliseconds 100
    if ((Test-Path $outLog) -and ((Get-Content $outLog -Raw) -match 'on (\d+)')) { $port = [int]$Matches[1] }
  }
  if ($port -eq 0) { Write-Output 'the server did not start'; exit 3 }
  $url = "${scheme}://127.0.0.1:$port/$name"
  $files = @(Get-Content (Join-Path $served $name) | Where-Object { $_ -notmatch '^//' -and $_.Trim() }).Count

  function Open-World($keysFrom) {
    # (the server's log holds a traceback each time a client drops a connection at exit: only its GET lines are requests. They are counted
    # by themselves, before and after: a GET written on the end of a half-written traceback line would be missed by a count of all lines)
    $before = @(Get-Content $errLog -ErrorAction SilentlyContinue | Where-Object { $_ -match ' GET /' }).Count
    $out = & $exe --world $url --keys-from $keysFrom --steps 300 2>&1 | Out-String
    $log = @(Get-Content $errLog -ErrorAction SilentlyContinue | Where-Object { $_ -match ' GET /' } | Select-Object -Skip $before)
    [pscustomobject]@{ out = $out; requests = $log.Count; files = @($log | Where-Object { $_ -match 'GET /first-' }).Count }
  }
  # a run whose own checks fail says which: a merge keeps only what this script prints
  $okRun = { param($o)
    $good = ($o -match 'jobs started nearest first: yes: ok') -and ($o -match 'check resident keys: \d+ \(want \d+\), \d+ released: ok')
    if (-not $good) { Write-Host "the run's own checks failed; its last lines:"; ($o.TrimEnd() -split "`r?`n") | Select-Object -Last 40 | ForEach-Object { Write-Host "    $_" } }
    $good }

  # 1. cold, then warm
  $env:PEGASUS_MESH_CACHE = Join-Path $tmp 'cache1'
  $a = Open-World (Join-Path $src $name)
  Check "first open: $($a.files) of $files files fetched, none left out, the run's checks pass" (($a.files -eq $files) -and ($a.out -match ' 0 left out') -and (& $okRun $a.out))
  $b = Open-World (Join-Path $src $name)
  Check "second open of the unchanged world: $($b.files) files fetched ($($b.requests) request in all), $files kept" `
    (($b.files -eq 0) -and ($b.requests -eq 1) -and ($b.out -match "$files kept, 0 fetched, 0 left out") -and (& $okRun $b.out))

  # 2. a file with one bit changed (same size, so the hash is wrong), in the served folder and in a local copy that gives the
  # run's key count (it leaves the file out too)
  $lines = Get-Content (Join-Path $served $name)
  $hashFile = ($lines | Where-Object { $_ -match '^first-07' }).Split(' ')[0]
  $sizeFile = ($lines | Where-Object { $_ -match '^first-05' }).Split(' ')[0]
  $local = Join-Path $tmp 'local'
  New-Item -ItemType Directory -Force $local | Out-Null
  Copy-Item (Join-Path $src '*') $local
  $bytes = [System.IO.File]::ReadAllBytes((Join-Path $src $hashFile))
  $bytes[$bytes.Length - 2] = $bytes[$bytes.Length - 2] -bxor 1
  foreach ($d in @($served, $local)) { [System.IO.File]::WriteAllBytes((Join-Path $d $hashFile), $bytes) }
  $env:PEGASUS_MESH_CACHE = Join-Path $tmp 'cache2'
  $c = Open-World (Join-Path $local $name)
  $said = @([regex]::Matches($c.out, "file $hashFile \(subtree [^)]*\) left out: its hash is")).Count
  Check "wrong hash: $hashFile left out and said once ($said), 1 of $files left out, the run's checks pass" `
    (($said -eq 1) -and ($c.out -match ' 1 left out') -and (& $okRun $c.out))

  # 3. one file a byte longer
  Copy-Item (Join-Path $src $hashFile) (Join-Path $served $hashFile) -Force
  Copy-Item (Join-Path $src $hashFile) (Join-Path $local $hashFile) -Force
  $longer = [System.IO.File]::ReadAllBytes((Join-Path $src $sizeFile)) + [byte]10
  foreach ($d in @($served, $local)) { [System.IO.File]::WriteAllBytes((Join-Path $d $sizeFile), $longer) }
  $env:PEGASUS_MESH_CACHE = Join-Path $tmp 'cache3'
  $d3 = Open-World (Join-Path $local $name)
  $said = @([regex]::Matches($d3.out, "file $sizeFile \(subtree [^)]*\) left out: its size is")).Count
  Check "wrong size: $sizeFile left out and said once ($said), 1 left out, the run's checks pass" `
    (($said -eq 1) -and ($d3.out -match ' 1 left out') -and (& $okRun $d3.out))

  # 4. mended: with cache3, only the file that was left out is fetched
  Copy-Item (Join-Path $src $sizeFile) (Join-Path $served $sizeFile) -Force
  $e = Open-World (Join-Path $src $name)
  Check "the world mended: $($e.files) file fetched again (the one left out), the rest kept" `
    (($e.files -eq 1) -and ($e.out -match "$($files - 1) kept, 1 fetched, 0 left out") -and (& $okRun $e.out))

  # 5. a manifest line whose path is wrong (first-07 says first.wrong; it begins at first.plinth): that file is left out, said once,
  # the rest stay; the local copy of the manifest says the same, so the run's key count agrees
  Copy-Item (Join-Path $src $sizeFile) (Join-Path $local $sizeFile) -Force   # (test 3 left the local copy's longer)
  $good = Get-Content (Join-Path $src $name)
  $badPath = $good | ForEach-Object { if ($_ -match '^first-07') { ($_ -replace ' \S+$', ' first.wrong') } else { $_ } }
  foreach ($d in @($served, $local)) { Set-Content -Path (Join-Path $d $name) -Value $badPath -Encoding ascii }
  $env:PEGASUS_MESH_CACHE = Join-Path $tmp 'cache5'
  $f = Open-World (Join-Path $local $name)
  $said = @([regex]::Matches($f.out, "file first-07.ddd \(subtree first.wrong\) left out: its text begins at the part plinth, the manifest says first.wrong")).Count
  Check "wrong path: first-07.ddd left out and said once ($said), 1 left out, the run's checks pass" `
    (($said -eq 1) -and ($f.out -match ' 1 left out') -and (& $okRun $f.out))

  # 6. a manifest that names a file twice, and one that is an error page: each is said once, no file is fetched, the world does not open
  $env:PEGASUS_MESH_CACHE = Join-Path $tmp 'cache6'
  $dup = @($good) + ($good | Where-Object { $_ -match '^first-03' })
  Set-Content -Path (Join-Path $served $name) -Value $dup -Encoding ascii
  $g = Open-World (Join-Path $src $name)
  $said = @([regex]::Matches($g.out, 'cannot be used: it names the file first-03.ddd twice\. The world does not open\.')).Count
  Check "duplicate file in the manifest: said once ($said), $($g.files) files fetched, no arrival line" `
    (($said -eq 1) -and ($g.files -eq 0) -and -not ($g.out -match 'arrival: \d+ files'))
  Set-Content -Path (Join-Path $served $name) -Value @('<html>', '<body>502 Bad Gateway</body>', '</html>') -Encoding ascii
  $h = Open-World (Join-Path $src $name)
  $said = @([regex]::Matches($h.out, 'cannot be used: it has a line of 1 fields, not four')).Count
  Check "manifest that cannot be read: said once ($said), $($h.files) files fetched, no arrival line" `
    (($said -eq 1) -and ($h.files -eq 0) -and -not ($h.out -match 'arrival: \d+ files'))

  # 7. a world cut deeper (files of a part's children follow the file that opens the part): the file that opens a parent is left out
  $deep = Join-Path $tmp 'deep'
  $deepLocal = Join-Path $tmp 'deeplocal'
  python (Join-Path $here 'splitworld.py') (Join-Path $here 'fixtures\first.ddd') $deep first --max-indent 4 | Out-Null
  Copy-Item $deep $deepLocal -Recurse
  $dl = @(Get-Content (Join-Path $deep 'first.world') | Where-Object { $_ -notmatch '^//' -and $_.Trim() })
  $victim = ''
  for ($k = 0; $k + 1 -lt $dl.Count; $k++) {
    $pa = $dl[$k].Split(' ')[3]; $pb = $dl[$k + 1].Split(' ')[3]
    if ($pb.StartsWith($pa + '.') -and $dl[$k].Split(' ')[0] -notmatch 'first-00') { $victim = $dl[$k].Split(' ')[0]; break }
  }
  $vb = [System.IO.File]::ReadAllBytes((Join-Path $deep $victim))
  $vb[$vb.Length - 2] = $vb[$vb.Length - 2] -bxor 1
  [System.IO.File]::WriteAllBytes((Join-Path $deepLocal $victim), $vb)
  $deepServed = Join-Path $served 'deep'
  Copy-Item $deepLocal $deepServed -Recurse
  $env:PEGASUS_MESH_CACHE = Join-Path $tmp 'cache7'
  $urlDeep = "${scheme}://127.0.0.1:$port/deep/first.world"
  $outDeep = & $exe --world $urlDeep --keys-from (Join-Path $deepLocal 'first.world') --steps 300 2>&1 | Out-String
  $saidDeep = @([regex]::Matches($outDeep, "file $victim \(subtree [^)]*\) left out: its hash is")).Count
  Check "a file left out in the middle ($victim, which opens a part whose children follow): said once ($saidDeep), the only one left out, no other file's place is wrong" `
    (($saidDeep -eq 1) -and ($outDeep -match ' 1 left out') -and -not ($outDeep -match 'its text begins at'))
  # (what the world is without the parent a file opened is another matter: its children's text then has no parent to be under, the reader
  # refuses it, and nothing draws. Only the file's own place is tested here.)

  # 8. the last file is slow
  $slowOut = Join-Path $tmp 'slow.out'
  $slowErr = Join-Path $tmp 'slow.err'
  $last = ($dl = @(Get-Content (Join-Path $src $name) | Where-Object { $_ -notmatch '^//' -and $_.Trim() }))[-1].Split(' ')[0]
  $slow = Start-Process python -ArgumentList (@('-u', (Join-Path $here 'worldserve.py'), $src, '--port', '0', '--mbit', $Mbit, '--latency-ms', $LatencyMs, '--delay', "$last=1500") + $tlsArgs) `
    -RedirectStandardOutput $slowOut -RedirectStandardError $slowErr -PassThru -WindowStyle Hidden
  try {
    $slowPort = 0
    for ($i = 0; $i -lt 50 -and $slowPort -eq 0; $i++) {
      Start-Sleep -Milliseconds 100
      if ((Test-Path $slowOut) -and ((Get-Content $slowOut -Raw) -match 'on (\d+)')) { $slowPort = [int]$Matches[1] }
    }
    $env:PEGASUS_MESH_CACHE = Join-Path $tmp 'cache8'
    $lineList = @(& $exe --world "${scheme}://127.0.0.1:$slowPort/$name" --keys-from (Join-Path $src $name) --steps 500 2>&1 | Out-String -Stream)
    $early = ($lineList | Select-String -Pattern 'parts declared early' | Select-Object -First 1).LineNumber
    $textIn = ($lineList | Select-String -Pattern 'bytes of world in at' | Select-Object -First 1).LineNumber
    $drawn = ($lineList | Select-String -Pattern 'arrival: first part drawn' | Select-Object -First 1).LineNumber
    $rules = ($lineList | Select-String -Pattern 'sim: world .*rules verified' | Select-Object -First 1).LineNumber
    $joined = $lineList -join "`n"
    Check "the last file is slow: parts declared early (line $early) and the first drawn (line $drawn) before the text is in (line $textIn), the rules start after it (line $rules)" `
      ($early -and $drawn -and $textIn -and $rules -and ($early -lt $textIn) -and ($drawn -lt $textIn) -and ($textIn -lt $rules) -and (& $okRun $joined))
  }
  finally { Stop-Process -Id $slow.Id -Force -ErrorAction SilentlyContinue }

  # 9. formula places and the parts declared early. splitworld.py cuts one file a part; the comment after 'part after' makes that file
  # longer than all before it, so a read of the first files is sure to take in the formula part and the one after (checked below by the
  # longest such read), and the last file, the arrivals, is slow
  $box = 'box(width: 1, height: 1, depth: 1), material: stone'
  $place = '(2, 2 m + now(world) * 0.001 m, 495)'
  $padding = @('  // ' + ('x' * 100)) * 200                  # about 21 KB
  $cases = [ordered]@{
    own = @("  part moved: $box, at: $place;")
    inside = @("  part stand, at: $place {", "    part inner: $box, at: (0, 0, 0);", '  }') }
  $earlyServed = Join-Path $served 'early'
  foreach ($case in $cases.Keys) {
    $source = Join-Path $tmp "early-$case.ddd"
    $text = @('world early {', '  material stone: plain(srgb(150, 140, 130));', "  part before: $box, at: (0, 1, 495);") + $cases[$case] +
      @("  part after: $box, at: (4, 1, 495);") + $padding + @('  folder arrivals { arrival start, at: (0, 0, 499), facing: (0, 0, -1); }', '}')
    Set-Content -Path $source -Encoding ascii -Value $text
    python (Join-Path $here 'splitworld.py') $source (Join-Path $earlyServed $case) early | Out-Null
  }
  $lastEarly = @(Get-Content (Join-Path $earlyServed 'own\early.world') | Where-Object { $_ -match '^early-' })[-1].Split(' ')[0]
  $earlyOut = Join-Path $tmp 'early.out'
  $heldServer = Start-Process python -ArgumentList (@('-u', (Join-Path $here 'worldserve.py'), $earlyServed, '--port', '0', '--mbit', $Mbit, '--latency-ms', $LatencyMs, '--delay', "$lastEarly=1500") + $tlsArgs) `
    -RedirectStandardOutput $earlyOut -RedirectStandardError (Join-Path $tmp 'early.err') -PassThru -WindowStyle Hidden
  try {
    $earlyPort = 0
    for ($i = 0; $i -lt 50 -and $earlyPort -eq 0; $i++) {
      Start-Sleep -Milliseconds 100
      if ((Test-Path $earlyOut) -and ((Get-Content $earlyOut -Raw) -match 'on (\d+)')) { $earlyPort = [int]$Matches[1] }
    }
    $env:PEGASUS_READ_TIMES = '1'
    foreach ($case in $cases.Keys) {
      $env:PEGASUS_MESH_CACHE = Join-Path $tmp "cache9$case"
      $o = & $exe --world "${scheme}://127.0.0.1:$earlyPort/$case/early.world" --keys-from (Join-Path $earlyServed "$case\early.world") --steps 300 2>&1 | Out-String
      $declared = @([regex]::Matches($o, 'arrival: (\d+) parts declared early') | ForEach-Object { [int]$_.Groups[1].Value })
      $longest = (@([regex]::Matches($o, 'reader: prefix read of (\d+) bytes') | ForEach-Object { [int]$_.Groups[1].Value }) | Measure-Object -Maximum).Maximum
      Check "a formula place ($case): a read of the first files took in the parts after it ($longest bytes)" ($longest -gt 20000)
      Check "a formula place ($case): only the part before it is declared early (parts declared early, in turn: $($declared -join ', '))" `
        ($declared.Count -eq 1 -and $declared[0] -eq 1 -and -not ($o -match 'read differently') -and (& $okRun $o))
    }
    Remove-Item Env:\PEGASUS_READ_TIMES
  }
  finally { Stop-Process -Id $heldServer.Id -Force -ErrorAction SilentlyContinue }
}
finally {
  Stop-Process -Id $server.Id -Force -ErrorAction SilentlyContinue
  Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
}
if ($failed) { Write-Output "FAILED: $failed"; exit 1 }
Write-Output 'all passed'
