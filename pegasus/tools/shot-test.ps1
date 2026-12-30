# Covers: pegasus/src/pegasus.cone, pegasus/src/renderactor.cone, pegasus/tools/fixtures/first.ddd
# W667: a picture another program can rely on. --shot-size gives that size and refuses a bad one by name; a program reading the
# picture's file over and over while pictures are written to it never sees a short one; a picture that cannot be written fails
# the run; and the run ends its GPU before it returns.
# Run from the pegasus folder:  pwsh -NoProfile -File tools\shot-test.ps1 [-Exe <pegasus.exe>]   (exit 0 = all pass)
param([string]$Exe)
$here = Split-Path -Parent $PSCommandPath
$pg = Split-Path -Parent $here
. (Join-Path $here 'testenv.ps1')
if (-not $Exe) { $Exe = Join-Path $pg 'build\release\pegasus.exe' }
$out = Join-Path $pg 'build\shot-test'
New-Item -ItemType Directory -Force $out | Out-Null
Remove-Item (Join-Path $out '*') -Force -ErrorAction SilentlyContinue
$fail = 0
function Check($what, $ok) { if ($ok) { Write-Host "ok   $what" } else { Write-Host "FAIL $what"; $script:fail++ } }
function Start-Shot($tag, $file, $more) {
  $a = @('--world', 'tools/fixtures/first.ddd', '--shot', "`"$file`"", '--no-audio') + $more
  $p = Start-Process -FilePath $Exe -WorkingDirectory $pg -ArgumentList $a -NoNewWindow -PassThru -RedirectStandardOutput "$out\$tag.log" -RedirectStandardError "$out\$tag.err"
  $null = $p.Handle
  $p
}
function Wait-Shot($p) {
  if (-not $p.WaitForExit(300000)) { Stop-Process -Id $p.Id; return -1 }
  $p.ExitCode
}

# the size asked for, and the end of the run
$rc = Wait-Shot (Start-Shot 'size' "$out\size.bmp" @('--shot-size', '640x480'))
$b = if (Test-Path "$out\size.bmp") { [IO.File]::ReadAllBytes("$out\size.bmp") } else { [byte[]]::new(54) }
Check "--shot-size 640x480 ends 0 and gives 640 by 480 (got $([BitConverter]::ToInt32($b, 18)) by $([BitConverter]::ToInt32($b, 22)), exit $rc)" ($rc -eq 0 -and [BitConverter]::ToInt32($b, 18) -eq 640 -and [BitConverter]::ToInt32($b, 22) -eq 480)
$said = @(Get-Content "$out\size.log")
$ended = [Array]::IndexOf($said, 'render: the GPU is ended')
Check 'the GPU is ended before the run says it is done' ($ended -ge 0 -and $ended -lt [Array]::IndexOf($said, 'pegasus: ok'))

# sizes refused by name
foreach ($bad in '8x8', '640', 'axb', '640x4097', '640x480x2') {
  $rc = Wait-Shot (Start-Shot "bad-$bad" "$out\bad.bmp" @('--shot-size', $bad))
  $text = Get-Content -Raw "$out\bad-$bad.log"
  Check "--shot-size $bad is refused by name with exit 1 (exit $rc)" ($rc -eq 1 -and $text -match "--shot-size wants WxH.*'$([regex]::Escape($bad))'" -and -not (Test-Path "$out\bad.bmp"))
}

# a picture that cannot be written
$rc = Wait-Shot (Start-Shot 'nowhere' "$out\no-such-folder\x.bmp" @())
Check "a picture that cannot be written fails the run (exit $rc)" ($rc -ne 0)

# a reader beside the writer: the size comes from PEGASUS_SHOT_SIZE (large, so that writing it takes a while), and the file is
# opened as a plain program opens one (others may write it, not replace it)
$env:PEGASUS_SHOT_SIZE = '2048x2048'
$file = "$out\read.bmp"
$rc = Wait-Shot (Start-Shot 'first' $file @())
Check "the first 2048x2048 picture (exit $rc)" ($rc -eq 0 -and (Test-Path $file))
$head = [byte[]]::new(6)
$reads = 0; $short = 0; $bad = 0
for ($i = 0; $i -lt 4; $i++) {
  $p = Start-Shot "read-$i" $file @()
  $clock = [Diagnostics.Stopwatch]::StartNew()
  while (-not $p.HasExited -and $clock.Elapsed.TotalSeconds -lt 300) {
    try {
      $s = [IO.FileStream]::new($file, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
      try {
        $n = $s.Read($head, 0, 6); $len = $s.Length
        $reads++
        if ($n -lt 6 -or $len -ne [BitConverter]::ToUInt32($head, 2)) { $short++ }
      } finally { $s.Dispose() }
    } catch [IO.IOException] { $bad++ }
    [Threading.Thread]::Sleep(1)
  }
  $rc = Wait-Shot $p
  Check "picture $($i + 1) written beside the reader (exit $rc)" ($rc -eq 0)
}
Check "no read saw a short picture ($short short of $reads reads, $bad refused opens)" ($short -eq 0 -and $reads -gt 100)
Check 'no temporary file is left' (@(Get-ChildItem $out -Filter '*.tmp').Count -eq 0)
$env:PEGASUS_SHOT_SIZE = $null

if ($fail) { Write-Host "shot-test: $fail FAILED"; exit 1 }
Write-Host 'shot-test: all pass'
