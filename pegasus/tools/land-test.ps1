# W556: a heightfield land through the whole program. Three shots with pegasus.exe (the window stays away, and the person file is a scratch one):
#   1. worlds/island.ddd, the island's land alone (the picture the others are compared with);
#   2. tools/fixtures/two-lands.ddd, the island's land and a heightfield in one world: the Loader says the heightfield is left out (one land to a
#      world) and the island stands: the picture is the island's, pixel for pixel;
#   3. guidebrowser/worlds/land-heightfield.ddd, a land from a formula: it is built and drawn (no "left out" line, no refusal, more than a tenth of the
#      picture is not the sky's one colour), and the Loader prints the timing line of the grid.
# Usage: pwsh -NoProfile -File pegasus\tools\land-test.ps1 [-Exe <pegasus.exe>] [-OutDir <dir>]   (exit 0 = all three hold)
param([string]$Exe = '', [string]$OutDir = '')
. (Join-Path $PSScriptRoot 'testenv.ps1')
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
if (-not $Exe) { $Exe = Join-Path $root 'build\release\pegasus.exe' }
if (-not $OutDir) { $OutDir = Join-Path $root 'build\land-test' }
New-Item -ItemType Directory -Force $OutDir | Out-Null
Set-Location $root
$view = '-2200,244,49900,-2200,200,70000,60'
function Shoot([string]$name, [string]$world, [string]$extra, [bool]$leftOutFails = $false) {
  $argList = @('--world', $world, '--shot', "`"$OutDir\$name.png`"", '--shot-after', '60', '--no-audio') + $(if ($extra) { @('--shot-view', $extra) } else { @() })
  $p = Start-Process -FilePath $Exe -ArgumentList $argList -NoNewWindow -PassThru -RedirectStandardOutput "$OutDir\$name.log"
  if (-not $p.WaitForExit(300000)) { Stop-Process -Id $p.Id; Write-Output "FAIL: $name timed out"; exit 1 }
  # a driven shot fails the run when a part is left out (pegasus.cone: shotOnly -> leftOutFails): the two-lands world leaves the heightfield out on purpose, so exit 1 is its pass
  $want = if ($leftOutFails) { 1 } else { 0 }
  if ($p.ExitCode -ne $want) { Write-Output "FAIL: $name exited $($p.ExitCode), wanted $want"; exit 1 }
}
Shoot 'island-first' 'worlds/island.ddd' $view      # a first visit shows the controls card and builds the mesh cache: taken again
Shoot 'island' 'worlds/island.ddd' $view
Shoot 'two' 'tools/fixtures/two-lands.ddd' $view $true
Shoot 'hills' '../guidebrowser/worlds/land-heightfield.ddd' ''
$ok = $true
$log = Get-Content "$OutDir\two.log" -Raw
if ($log -notmatch 'heightfield left out: the world has the island') { Write-Output 'FAIL: the world with two lands did not say the heightfield is left out'; $ok = $false }
else { Write-Output 'the world with two lands says: heightfield left out (one land to a world)' }
$a = (Get-FileHash "$OutDir\island.png").Hash; $b = (Get-FileHash "$OutDir\two.png").Hash
if ($a -ne $b) { Write-Output "FAIL: the island's picture differs when a heightfield is beside it ($a, $b)"; $ok = $false }
else { Write-Output "the island's picture is the same with a heightfield left out beside it ($a)" }
$hl = Get-Content "$OutDir\hills.log" -Raw
if ($hl -match 'left out') { Write-Output 'FAIL: the heightfield world left a part out'; $ok = $false }
$timing = ($hl -split "`n" | Where-Object { $_ -match 'heightfield' } | Select-Object -First 3) -join ' | '
Write-Output "heightfield world: $timing"
$py = "import sys`nfrom PIL import Image`nim=Image.open(sys.argv[1]).convert('RGB')`nc=im.getcolors(1<<24)`nc.sort(reverse=True)`nw,h=im.size`nprint(c[0][0]/(w*h))`nsys.exit(0 if c[0][0] < 0.9*w*h else 1)"
$r = python -c $py "$OutDir\hills.png"
if ($LASTEXITCODE -ne 0) { Write-Output "FAIL: the heightfield picture is almost one colour ($r)"; $ok = $false } else { Write-Output "the heightfield picture: the commonest colour covers $r of it" }
if ($ok) { Write-Output 'PASS'; exit 0 } else { exit 1 }
