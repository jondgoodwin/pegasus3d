# Covers: pegasus/src/renderactor.cone, pegasus/src/zonesinks.cone, pegasus/src/playeractor.cone, pegasus/tools/fixtures/ground-back.ddd, pegasus/tools/fixtures/ground-away.ddd
# W793: a world that was left and let go is whole when it is opened again. In one window, twice over: a world with the island's land and sea
# (ground-back.ddd) is left by a doorway for one that shares nothing with it and has a land of its own, as Space has (ground-away.ddd), and
# returned to by Back. Each return is judged by its picture: the lower part of it is the beach's sand and grass (red over blue), not a flat
# grey sheet. Before the fix Render held one land for all worlds, and built the returning beach's ground from the other world's.
# Usage: pwsh -NoProfile -File pegasus\tools\ground-back-test.ps1 [-Exe <pegasus.exe>]
# Build first: pegasus (release).
param([string]$Exe = '')
$given = $Exe      # (drive-lib sets $exe, which is this same variable)
$out = Join-Path (Split-Path -Parent $PSScriptRoot) "build\run-ground-back"
New-Item -ItemType Directory -Force $out | Out-Null
Remove-Item "$out\*" -Recurse -Force -ErrorAction SilentlyContinue
. (Join-Path $PSScriptRoot 'testenv.ps1')     # W408: the test window stays off the screen
. (Join-Path $PSScriptRoot 'drive-lib.ps1')   # $pg, $exe, $fail, Check, Run-Script
if ($given) { $exe = $given }
$env:PEGASUS_MESH_CACHE = Join-Path $env:TEMP "ground-back-cache-$PID"

$beach = Join-Path $PSScriptRoot 'fixtures\ground-back.ddd'
$away = (Join-Path $PSScriptRoot 'fixtures\ground-away.ddd') -replace '\\', '/'
$steps = @('wait-log arrival: all parts drawn', 'wait 3000', 'shot first.bmp', 'key ctrl-l', 'wait 500', "type $away", 'wait 300', 'key enter',
  'wait-log a doorway opens', 'wait 1500', 'key w down', 'wait-log player: through the doorway', 'key w up',
  'wait-log inhabits zone 1', 'wait 2000', 'key lalt down', 'key left', 'key lalt up', 'wait-log inhabits zone 2', 'wait 6000', 'shot back.bmp',
  'key lalt down', 'key right', 'key lalt up', 'wait-log inhabits zone 3', 'wait 2000', 'key lalt down', 'key left', 'key lalt up',
  'wait-log inhabits zone 4', 'wait 6000', 'shot again.bmp')
Set-Content "$out\ground.drive" $steps
$r = Run-Script @(@{ Name = 'ground'; World = $beach; Script = "$out\ground.drive" })

# the share of the lower right of a picture whose red is clearly over its blue: sand and grass, not the flat grey of the sea's sheet
$py = "import sys`nfrom PIL import Image`nim = Image.open(sys.argv[1]).convert('RGB')`nw, h = im.size`npx = im.crop((w // 3, h * 3 // 4, w, h)).getdata()`nprint(round(sum(1 for r, g, b in px if r - b > 20) / len(px), 3))"
function Get-Ground($name) {
  $f = Join-Path $out "ground\$name.bmp"
  if (-not (Test-Path $f)) { return -1.0 }
  [double](python -W ignore -c $py $f)
}
foreach ($shot in @(@('first', 'the first visit'), @('back', 'the first return'), @('again', 'the second return'))) {
  $share = Get-Ground $shot[0]
  Check "$($shot[1]): the ground is drawn ($share of the lower picture is sand or grass)" ($share -ge 0.6)
}
Finish-Test
