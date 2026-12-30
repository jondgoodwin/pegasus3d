# Covers: pegasus/src/particlefx.cone, pegasus/src/renderactor.cone, pegasuscore/src/worldimage.cone, pegasuscore/src/simactor.cone, pegasus/tools/fixtures/particles.ddd
# W696: `particles(...)`. Pictures off screen of the fixture (the burner as the brief writes it and a smoky chimney): day,
# night, in fog, and the chimney already smoking at the first step; the burner drawing nothing while `burning` is false; two events
# when `emitting:` goes false and true again while the old particles finish; the headset path (the eye bench); and a mutant
# (PEGASUS_MUTANT=emitting-ignored) the checks must catch. Build first (pegasus\build.ps1).
#   pwsh tools\particles-test.ps1 [-Exe <pegasus.exe>] [-OutDir <dir>]   (exit 0 = all pass; the pictures are left in -OutDir)
param([string]$Exe = '', [string]$OutDir = '')
. (Join-Path $PSScriptRoot 'testenv.ps1')      # (first: the window stays away, and the test's own person file)
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
if (-not $Exe) { $Exe = Join-Path $root 'build\release\pegasus.exe' }
if (-not $OutDir) { $OutDir = Join-Path $root 'build\particles-test' }
if (-not (Test-Path -LiteralPath $Exe -PathType Leaf)) { Write-Output "FAIL: no exe at $Exe (build it)"; exit 1 }
New-Item -ItemType Directory -Force $OutDir | Out-Null
$env:PEGASUS_MESH_CACHE = Join-Path $OutDir 'cache'
$env:PEGASUS_BROWSER_FILE = Join-Path $OutDir 'person.txt'
Set-Location $root
$script:failed = 0
function Check($what, $ok) { if ($ok) { Write-Output "PASS: $what" } else { Write-Output "FAIL: $what"; $script:failed++ } }

$fixture = Join-Path $PSScriptRoot 'fixtures\particles.ddd'
$day = Get-Content -LiteralPath $fixture -Raw
function New-World($name, $text) { $f = Join-Path $OutDir "$name.ddd"; Set-Content -LiteralPath $f -Value $text; $f }
$night = New-World 'night' ($day -replace 'let clock: number = 12.0;', 'let clock: number = 23.0;' -replace 'let moonWay: direction = \([^)]*\);', 'let moonWay: direction = (0.504, 0.785, 0.361);')
$out = New-World 'out' ($day -replace 'var burning: bool = true;', 'var burning: bool = false;')
$again = New-World 'again' ($day -replace 'emitting: burning', 'emitting: now(world) < 1 || now(world) > 1.2')

# One picture of 'world' after 'step': its log, with every line of the run
function Invoke-Shot($tag, $world, $step, [string[]]$more = @(), $mutant = '') {
  $png = Join-Path $OutDir "$tag.png"
  $log = Join-Path $OutDir "$tag.log"
  Remove-Item -LiteralPath $png -ErrorAction SilentlyContinue
  $env:PEGASUS_MUTANT = $mutant
  $argv = @('--world', "`"$world`"", '--shot', "`"$png`"", '--shot-after', "$step", '--shot-size', '960x540', '--no-audio') + $more
  $p = Start-Process -FilePath $Exe -ArgumentList $argv -NoNewWindow -PassThru -RedirectStandardOutput $log -RedirectStandardError "$log.err"
  if (-not $p.WaitForExit(300000)) { Stop-Process -Id $p.Id -Force }
  $env:PEGASUS_MUTANT = ''
  [pscustomobject]@{ exit = $p.ExitCode; log = $log; png = $png; ok = (Test-Path -LiteralPath $png) }
}
# The count of particles the last line for part 'id' says were drawn (-1: no line)
function Get-Drawn($log) {
  $by = @{}
  Select-String -LiteralPath $log -Pattern 'render: particles: part (\d+) at .* (\d+) events, (\d+) particles drawn' | ForEach-Object {
    $by[[int]$_.Matches[0].Groups[1].Value] = [pscustomobject]@{ events = [int]$_.Matches[0].Groups[2].Value; drawn = [int]$_.Matches[0].Groups[3].Value }
  }
  # the flame is the first particles part declared, the smoke the second
  @($by.Keys | Sort-Object | ForEach-Object { $by[$_] })
}
function Format-Drawn($d) { ($d | ForEach-Object { "$($_.events) events $($_.drawn)" }) -join '; ' }

$fog = New-World 'fog' ($day -replace 'part ground:', "part haze: heightFog(density: 0.02 per m, falloff: 0.05 per m, base: 0 m);`n  part ground:")
$view = @('--shot-view', '30,200,820,30,320,0,55')
$r = Invoke-Shot 'day' $fixture 240 $view
Check "the world is read with no problem and no part left out (exit $($r.exit))" ($r.exit -eq 0 -and $r.ok -and [bool](Select-String -LiteralPath $r.log -Pattern ', 0 problems, 0 parts dropped' -Quiet))
$d = Get-Drawn $r.log
Check "the burner and the chimney both draw ($(Format-Drawn $d))" ($d.Count -eq 2 -and $d[0].drawn -gt 60 -and $d[1].drawn -gt 40)
$full = if ($d.Count -eq 2) { $d[1].drawn } else { 0 }

$r = Invoke-Shot 'early' $fixture 2 $view
$d = Get-Drawn $r.log
Check "at step 2 the chimney already smokes, as much as at step 240 ($(Format-Drawn $d) against $full)" ($d.Count -eq 2 -and $full -gt 0 -and $d[1].drawn -ge $full * 0.8)

$r = Invoke-Shot 'night' $night 240 $view
$d = Get-Drawn $r.log
Check "by night both draw ($(Format-Drawn $d))" ($r.exit -eq 0 -and $d.Count -eq 2 -and $d[0].drawn -gt 60 -and $d[1].drawn -gt 40)

$r = Invoke-Shot 'fog' $fog 240 $view
$d = Get-Drawn $r.log
Check "in fog both draw, and the picture is written ($(Format-Drawn $d))" ($r.exit -eq 0 -and $r.ok -and $d.Count -eq 2 -and $d[0].drawn -gt 60 -and $d[1].drawn -gt 40)

$r = Invoke-Shot 'out' $out 120 $view
$d = Get-Drawn $r.log
Check "with burning false the burner draws 0 ($(Format-Drawn $d))" ($d.Count -eq 2 -and $d[0].drawn -eq 0 -and $d[1].drawn -gt 40)

$r = Invoke-Shot 'again' $again 80 $view
$d = Get-Drawn $r.log
Check "emitting false then true: the Sim says stopped, then started" ([bool](Select-String -LiteralPath $r.log -Pattern 'sim: particles: step \d+, \S*flame stopped emitting' -Quiet) -and [bool](Select-String -LiteralPath $r.log -Pattern 'sim: particles: step \d+, \S*flame started emitting' -Quiet))
Check "and Render draws two events ($(Format-Drawn $d))" ($d.Count -eq 2 -and $d[0].events -eq 2 -and $d[0].drawn -gt 60)

# the headset's path: the eye bench draws each eye and writes its picture
$env:PEGASUS_EYE_BENCH = '-20,170,450,0,230,0'
$env:PEGASUS_EYE_SIZE = '960,1056'
$env:PEGASUS_EYE_SHOT = Join-Path $OutDir 'eye'
$r = Invoke-Shot 'bench' $fixture 120 $view
$env:PEGASUS_EYE_BENCH = ''; $env:PEGASUS_EYE_SHOT = ''; $env:PEGASUS_EYE_SIZE = ''
$eyes = @(Get-ChildItem -LiteralPath $OutDir -Filter 'eye*' | Where-Object { $_.Extension -in '.png', '.bmp' })
Check "the eye bench draws them and writes its picture ($(($eyes | ForEach-Object Name) -join ', '))" ($r.exit -eq 0 -and $eyes.Count -gt 0)

# the mutant: `emitting:` ignored, so a burner that is off still burns
$r = Invoke-Shot 'mutant' $out 120 $view 'emitting-ignored'
$d = Get-Drawn $r.log
Check "PEGASUS_MUTANT=emitting-ignored is caught: the burner that is off draws $(Format-Drawn $d)" ($d.Count -eq 2 -and $d[0].drawn -gt 60)

if ($script:failed) { Write-Output "particles-test: FAIL ($($script:failed))"; exit 1 }
Write-Output 'particles-test: PASS'
exit 0
