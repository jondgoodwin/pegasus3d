# Covers: pegasus/src/renderactor.cone, pegasuscore/src/loaderactor.cone, pegasus/worlds/surface-plate.ddd, pegasus/tools/worldserve.py, pegasus/tools/selfsigned.ps1
# W548: a material's texture set and surface modifiers, driven through `pegasus.exe --checks` (src\surfacecheck.cone).
# W554: it also runs pegasus.exe on surface-plate.ddd, a plate with holes that is solid white without its set, and needs Python with
# Pillow: a --shot of it (the holes; with the mutant sets-unchained none, and with pictures-early, which tells Render no picture is
# left before the set is sent, none), and a doorway to the served world (the second Loader; with sets-unchained no holes).
# The check passes; with the surface-drop-maps mutant (the upload leaves the maps out) it FAILS, and so does it with the mips-on-frame
# mutant (W554: the upload builds the chains itself, 3 builds on the render thread, 0 expected); with PEGASUS_SURFACE_SHOTS set it draws
# the plank siding on a flat quad offscreen, twice, and writes the two pictures (BMP) into build\drive. With no GPU the check says so and
# the mutant cannot fail: the run FAILS, unless -AllowNoGpu says to take it as it is. W630: it also counts the textures sets put on the GPU, and fails with
# set-per-material (each material uploads its own) and sets-never-freed (a gone world's textures stay).
# Run from the repository root:  pwsh -NoProfile -File pegasus\tools\surface-test.ps1   (after pegasus\build.ps1)
# -Mutants adds the runs broken on purpose (surface-drop-maps, mips-on-frame, set-per-material, sets-never-freed, sets-unchained,
# picture-opaque, pictures-early), which the test must see. A merge does not run them: whoever changes this test runs it once with -Mutants and puts the
# log in their report.
param([switch]$Mutants, [switch]$AllowNoGpu)
$here = Split-Path -Parent $PSCommandPath
$pg = Split-Path -Parent $here
. (Join-Path $here 'testenv.ps1')
$exe = Join-Path $pg 'build\release\pegasus.exe'
$out = Join-Path $pg 'build\drive'
New-Item -ItemType Directory -Force $out | Out-Null
$fail = 0
function Check($what, $ok) { if ($ok) { Write-Host "ok   $what" } else { Write-Host "FAIL $what"; $script:fail++ } }
# pegasus --checks --no-audio in the pegasus folder; returns its exit code and the lines of its output that name the surface check
function Run-Checks($name) {
  $log = Join-Path $out "surface-$name.txt"
  $p = Start-Process -FilePath $exe -ArgumentList @('--checks', '--no-audio') -WorkingDirectory $pg -RedirectStandardOutput $log -RedirectStandardError "$log.err" -PassThru -WindowStyle Hidden
  $null = $p.Handle
  if ($p.WaitForExit(600000)) { $p.WaitForExit(); $rc = $p.ExitCode } else { & taskkill /T /F /PID $p.Id *> $null; $rc = 124 }
  $line = (Get-Content -LiteralPath $log -ErrorAction SilentlyContinue | Where-Object { $_ -match '^check surface:' } | Select-Object -First 1)
  [pscustomobject]@{ rc = $rc; line = [string]$line }
}
try {
  $a = Run-Checks 'plain'
  Check 'surface: the checks pass and the surface check says ok' ($a.rc -eq 0 -and $a.line -match ': ok$')
  $gpu = $a.line -notmatch 'no GPU'
  if ($gpu) {
    Check 'surface: with a GPU the maps and the modifiers were checked' ($a.line -match 'maps true, modifiers true')
    if ($Mutants) {
      $env:PEGASUS_MUTANT = 'surface-drop-maps'; $m = Run-Checks 'mutant'; Remove-Item Env:PEGASUS_MUTANT
      Check 'surface: with the surface-drop-maps mutant the checks FAIL' ($m.rc -ne 0 -and $m.line -match 'maps false')
    }
    Check 'surface: with a GPU the upload built no chain on the render thread' ($a.line -match 'chains built on the frame 0')
    if ($Mutants) {
      $env:PEGASUS_MUTANT = 'mips-on-frame'; $c = Run-Checks 'mutant-mips'; Remove-Item Env:PEGASUS_MUTANT
      Check 'surface: with the mips-on-frame mutant the checks FAIL (3 chains built on the frame)' ($c.rc -ne 0 -and $c.line -match 'chains built on the frame 3')
    }
    # W630: a set is uploaded once however many materials name it, and freed with the zones that brought it
    Check 'surface: with a GPU the sharing and freeing of a set was checked' ($a.line -match 'textures uploaded 3; a second world keeps them true, the last world.s going frees them true; three reloads hold what the first load held true; a gone world.s set is not kept true; a drawn set stays until its material goes true')
    if ($Mutants) {
      $env:PEGASUS_MUTANT = 'set-per-material'; $sp = Run-Checks 'mutant-per-material'; Remove-Item Env:PEGASUS_MUTANT
      Check 'surface: with the set-per-material mutant the checks FAIL (more than 3 textures uploaded)' ($sp.rc -ne 0 -and $sp.line -match 'textures uploaded (?!3;)\d+;')
      $env:PEGASUS_MUTANT = 'sets-never-freed'; $nf = Run-Checks 'mutant-never-freed'; Remove-Item Env:PEGASUS_MUTANT
      Check 'surface: with the sets-never-freed mutant the checks FAIL (the textures stay)' ($nf.rc -ne 0 -and $nf.line -match 'the last world.s going frees them false' -and $nf.line -match 'first load held false')
      $env:PEGASUS_MUTANT = 'picture-opaque'; $po = Run-Checks 'mutant-picture-opaque'; Remove-Item Env:PEGASUS_MUTANT
      Check 'surface: with the picture-opaque mutant the checks FAIL (translucent on a picture does nothing)' ($po.rc -ne 0 -and $po.line -match 'blends a pictured material false')
    }
    foreach ($f in 'planks.bmp', 'planks-island.bmp') { Remove-Item -LiteralPath (Join-Path $out $f) -ErrorAction SilentlyContinue }
    $env:PEGASUS_SURFACE_SHOTS = $out; $s = Run-Checks 'shots'; Remove-Item Env:PEGASUS_SURFACE_SHOTS
    Check 'surface: the two pictures are written' ($s.rc -eq 0 -and (Test-Path (Join-Path $out 'planks.bmp')) -and (Test-Path (Join-Path $out 'planks-island.bmp')))
    # the quad fills the middle of each picture: the siding's boards and grain make it uneven (measured 5.5), a picture of the sky alone
    # or of an untextured quad is flat
    $flat = Join-Path $out 'unevenness.py'
    Set-Content $flat @'
import sys
from PIL import Image, ImageStat
im = Image.open(sys.argv[1]).convert('L')
w, h = im.size
print(round(ImageStat.Stat(im.crop((w // 4, h // 4, w * 3 // 4, h * 3 // 4))).stddev[0], 3))
'@
    foreach ($f in 'planks.bmp', 'planks-island.bmp') {
      $bmp = Join-Path $out $f
      $u = if (Test-Path $bmp) { [double](& python $flat $bmp) } else { -1.0 }
      Check "surface: $f shows the siding, not a flat colour (unevenness $u)" ($u -gt 2.5)
    }
    # W554: pegasus.exe itself gives its Loader the chain builder, and a shot waits for a world function's set: a cold pattern cache and
    # no --shot-after, so the shot has only the Loader's picture count to wait by. surface-plate.ddd is a grey sheet with holes cut
    # out over an orange board; without its set the sheet is solid white.
    $py = Join-Path $out 'holes.py'
    Set-Content $py @'
import sys
from PIL import Image
im = Image.open(sys.argv[1]).convert('RGB')
w, h = im.size
px = im.crop((w * 13 // 32, h * 4 // 9, w * 19 // 32, h * 25 // 36)).tobytes()   # inside the sheet, at either shot size
n = len(px) // 3
print(round(sum(1 for i in range(n) if px[3 * i] > 120 and px[3 * i] - px[3 * i + 2] > 50) / n, 3))
'@
    function Shoot-Plate($name) {
      $env:PEGASUS_MESH_CACHE = Join-Path $out "surface-cache-$name"
      Remove-Item -Recurse -Force -LiteralPath $env:PEGASUS_MESH_CACHE -ErrorAction SilentlyContinue
      $bmp = Join-Path $out "surface-$name.bmp"
      Remove-Item -LiteralPath $bmp -ErrorAction SilentlyContinue
      $p = Start-Process -FilePath $exe -ArgumentList @('--no-audio', '--world', 'worlds\surface-plate.ddd', '--shot', "`"$bmp`"") -WorkingDirectory $pg -RedirectStandardOutput "$bmp.log" -RedirectStandardError "$bmp.err" -PassThru -WindowStyle Hidden
      $null = $p.Handle
      if (-not $p.WaitForExit(600000)) { & taskkill /T /F /PID $p.Id *> $null }
      Remove-Item Env:PEGASUS_MESH_CACHE
      if (Test-Path $bmp) { [double](& python $py $bmp) } else { -1.0 }
    }
    $h = Shoot-Plate 'plate'
    Check "surface: pegasus.exe shows the baked plate with its holes (orange share $h)" ($h -gt 0.1 -and $h -lt 0.6)
    if ($Mutants) {
      $env:PEGASUS_MUTANT = 'sets-unchained'; $u = Shoot-Plate 'plate-unchained'; Remove-Item Env:PEGASUS_MUTANT
      Check "surface: with the sets-unchained mutant the plate is solid (orange share $u)" ($u -ge 0 -and $u -lt 0.01)
      $env:PEGASUS_MUTANT = 'pictures-early'; $y = Shoot-Plate 'plate-early'; Remove-Item Env:PEGASUS_MUTANT
      Check "surface: with the pictures-early mutant the shot is taken without the set (orange share $y)" ($y -ge 0 -and $y -lt 0.01)
    }

    # through a doorway: the plate world is served, its address typed into an empty room, and walked into; the zone's own Loader makes its set
    $certs = Join-Path $out 'surface-certs'
    $null = & (Join-Path $here 'selfsigned.ps1') $certs
    $sOut = Join-Path $out 'surface-serve.out'
    Remove-Item -LiteralPath $sOut -ErrorAction SilentlyContinue
    $server = Start-Process python -ArgumentList @('-u', "`"$(Join-Path $here 'worldserve.py')`"", "`"$(Join-Path $pg 'worlds')`"", '--port', '0', '--tls', "`"$(Join-Path $certs 'cert.pem')`"", "`"$(Join-Path $certs 'key.pem')`"") `
      -RedirectStandardOutput $sOut -RedirectStandardError "$sOut.err" -PassThru -WindowStyle Hidden
    try {
      $port = $null
      for ($i = 0; $i -lt 50 -and -not $port; $i++) { Start-Sleep -Milliseconds 200; if ((Get-Content $sOut -Raw -ErrorAction SilentlyContinue) -match ' on (\d{3,5})') { $port = $Matches[1] } }
      $env:PEGASUS_TEST_TRUST_CA = Join-Path $certs 'cert.pem'
      function Walk-ToPlate($name) {
        $env:PEGASUS_MESH_CACHE = Join-Path $out "surface-cache-$name"
        Remove-Item -Recurse -Force -LiteralPath $env:PEGASUS_MESH_CACHE -ErrorAction SilentlyContinue
        $bmp = Join-Path $out "surface-$name.bmp"
        Remove-Item -LiteralPath $bmp -ErrorAction SilentlyContinue
        $steps = Join-Path $out "surface-$name.drive"
        Set-Content $steps @('wait 2000', 'key ctrl-l', 'wait-log browser: portal opened', 'wait 400', "type https://127.0.0.1:$port/surface-plate.ddd", 'wait 300', 'key enter',
          'wait-log player: a doorway opens to', 'wait-log shell: door up', 'wait 500', 'key w down', 'wait-log player: through the doorway', 'key w up', 'wait 3000', "shot surface-$name.bmp")
        $log = Join-Path $out "surface-$name.log"
        $p = Start-Process -FilePath $exe -ArgumentList @('--no-audio', '--world', 'worlds\lamp.ddd', '--drive', "`"$steps`"", '--drive-log', "`"$log`"", '--drive-dir', "`"$out`"") -WorkingDirectory $pg `
          -RedirectStandardOutput $log -RedirectStandardError "$log.err" -PassThru -WindowStyle Hidden
        if (-not $p.WaitForExit(300000)) { & taskkill /T /F /PID $p.Id *> $null }
        Remove-Item Env:PEGASUS_MESH_CACHE
        if (Test-Path $bmp) { [double](& python $py $bmp) } else { -1.0 }
      }
      $d = Walk-ToPlate 'door'
      Check "surface: the plate through a doorway has its holes (orange share $d)" ($d -gt 0.05 -and $d -lt 0.7)
      if ($Mutants) {
        $env:PEGASUS_MUTANT = 'sets-unchained'; $du = Walk-ToPlate 'door-unchained'; Remove-Item Env:PEGASUS_MUTANT
        Check "surface: with the sets-unchained mutant the plate through a doorway is solid (orange share $du)" ($du -ge 0 -and $du -lt 0.01)
      }
    } finally { Stop-Process -Id $server.Id -ErrorAction SilentlyContinue; Remove-Item Env:PEGASUS_TEST_TRUST_CA -ErrorAction SilentlyContinue }
  } elseif ($AllowNoGpu) {
    Write-Host 'told: no GPU here (allowed by -AllowNoGpu), so the maps, the pictures and the doorway were not checked'
  } else {
    Check 'surface: there is a graphics card (without one the maps, the pictures and the doorway are not checked; -AllowNoGpu allows that)' $false
  }
} catch { Write-Host "ERROR: $_"; $fail++ }
if ($fail -gt 0) { Write-Host "$fail failed"; exit 1 }
Write-Host 'all ok'
