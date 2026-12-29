# Covers: pegasus/worlds/island.ddd, pegasus/src/waterfx.cone, pegasus/src/waterfx.slang, pegasus/src/waterfx.spv, pegasus/src/renderactor.cone
# W447: does the island's sea move? Two shots of the same view one second apart (--shot-after 60 and 120: the shot clock is the step over
# the fixed 60 Hz rate, W442) must differ over the sea. PEGASUS_MUTANT=sea-frozen (the clock never reaches the water) must make them equal,
# so this fails. Usage: pwsh -NoProfile -File tools\island-sea-test.ps1 [-Exe <pegasus.exe>] [-OutDir <dir>]   (exit 0 = the sea moves)
param([string]$Exe = '', [string]$OutDir = '')
. (Join-Path $PSScriptRoot 'testenv.ps1')      # (first: the window stays away, and the test's own person file)
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
if (-not $Exe) { $Exe = Join-Path $root 'build\release\pegasus.exe' }
if (-not $OutDir) { $OutDir = Join-Path $root 'build\island-sea' }
New-Item -ItemType Directory -Force $OutDir | Out-Null
$env:PEGASUS_TEST_WINDOW = 'away'
. (Join-Path $PSScriptRoot 'testenv.ps1')
Set-Location $root
# from the beach, looking out over the cove (south: +z), eye 1.7 m over the feet (cm; absolute y)
$view = '-2200,244,49900,-2200,200,70000,60'
# The first run is a first visit, which shows the controls card; its picture is taken again, so that only the sea differs between the two.
foreach ($n in 60, 60, 120) {
  $p = Start-Process -FilePath $Exe -ArgumentList @('--world','worlds/island.ddd','--shot',"`"$OutDir\sea-$n.png`"",'--shot-after',"$n",'--shot-view',$view,'--no-audio') -NoNewWindow -PassThru -RedirectStandardOutput "$OutDir\sea-$n.log"
  if (-not $p.WaitForExit(300000)) { Stop-Process -Id $p.Id; Write-Output "FAIL: pegasus shot $n timed out"; exit 1 }
  if ($p.ExitCode -ne 0) { Write-Output "FAIL: pegasus shot $n exited $($p.ExitCode)"; exit 1 }
}
$py = "import sys`nfrom PIL import Image, ImageChops`na=Image.open(sys.argv[1]).convert('RGB'); b=Image.open(sys.argv[2]).convert('RGB')`nw,h=a.size; box=(0,h//2,w,h)`nd=ImageChops.difference(a.crop(box),b.crop(box)).convert('L')`nn=sum(1 for v in d.getdata() if v>6)`nprint(n, w*(h-h//2))`nsys.exit(0 if n > 0.02*w*(h-h//2) else 1)"
$r = python -c $py "$OutDir\sea-60.png" "$OutDir\sea-120.png"
$code = $LASTEXITCODE
Write-Output "pixels that changed over the lower half (changed, total): $r"
if ($code -eq 0) { Write-Output 'PASS: the sea moves'; exit 0 } else { Write-Output 'FAIL: the sea does not move'; exit 1 }
