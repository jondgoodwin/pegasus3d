# Covers: pegasus/src/cloudfx.cone, pegasus/src/cloudfx.slang, pegasus/src/cloudfx.spv, pegasus/worlds/island.ddd, pegasus/tools/shotdiff.py, pegasus/tools/shotred.py, pegasus/tools/shotmean.py, pegasus/src/skylight.cone, pegasus/tools/fixtures/clouds-*.ddd
# W567 (Sky 3), W751: the clouds' pictures; the island's with the test hook, then the worlds of tools\fixtures\clouds-*.ddd (their
# layers, drift, stretch and full cover; below). The island part: Runs pegasus.exe --shot of worlds\island.ddd from the island's start place (the cove's
# beach, x -22 m, z 499 m, eye 1.6 m, facing -z), looking 20 degrees up and at the zenith, with the test hook PEGASUS_CLOUDS (an internal
# hook, not a world's word: fair | clear | overcast; unset draws no clouds). Passes when
#   - clear (cover 0) is (almost) the picture of no clouds: under 1% of the pixels differ by more than 2 of 255 (the pass draws nothing where there is no cloud),
#   - fair differs from no clouds (it draws), and the same fair shot twice is the same picture (static, no clock),
#   - overcast at the zenith differs from no clouds over most of the scene (cover 1 is nearly all cloud),
#   - the three kinds of picture at both views exist.
# Pictures stay in -Out (clouds-20-fair.png etc. are BMP data under a .png name, as every --shot is) for looking at.
# Run from the repository root: pwsh -NoProfile -File pegasus\tools\cloud-test.ps1 [-Out <folder>] [-Lane <n>] [-Before <folder>]
param($Out = "$env:TEMP\w567-clouds", $Lane = 5872, $Before = '')
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path "$PSScriptRoot\..").Path
. "$PSScriptRoot\testenv.ps1"
$exe = "$root\build\release\pegasus.exe"
New-Item -ItemType Directory -Force $Out | Out-Null
$env:PEGASUS_SHOT_BIG = '1'
Remove-Item env:PEGASUS_MUTANT -ErrorAction SilentlyContinue
$lr = 'C:\src\factory\tools\loaded-run.ps1'
# the eye and the point looked at, centimetres, then the field of view in degrees
$views = @{ '20' = '-2200,160,49900,-2200,3580,40503,70'; 'zenith' = '-2200,160,49900,-2200,10160,49899,70' }
function Take($name, $clouds, $v) {
  $file = "$Out\$name.png"
  Remove-Item $file -ErrorAction SilentlyContinue
  if ($clouds) { $env:PEGASUS_CLOUDS = $clouds } else { Remove-Item env:PEGASUS_CLOUDS -ErrorAction SilentlyContinue }
  & pwsh -NoProfile -File $lr -LrBuild -LrLane $Lane -LrCores 2 $exe --no-audio --world "$root\worlds\island.ddd" --shot $file --shot-view $v --shot-after 30 | Out-Null
  Remove-Item env:PEGASUS_CLOUDS -ErrorAction SilentlyContinue
  if (-not (Test-Path $file)) { throw "no picture $file" }
  $file
}
function Differ($a, $b, $tol = 0) { $o = & python -I "$PSScriptRoot\shotdiff.py" $a $b --tol $tol; if ($o -match 'differing=(\d+) of (\d+)') { [int]$Matches[1], [int]$Matches[2] } else { throw "shotdiff: $o" } }
function SameBytes($a, $b) { (Get-FileHash $a).Hash -eq (Get-FileHash $b).Hash }
$ok = $true
# the first shot with a person file shows the "Walk, Use, Menu" hint panel and the later ones do not (the file remembers): one warm-up shot
# with no clouds, so that the pictures compared below are all taken with the same chrome
$null = Take 'warmup' '' $views['20']
foreach ($k in '20', 'zenith') {
  $v = $views[$k]
  $none = Take "clouds-$k-none" '' $v
  $clear = Take "clouds-$k-clear" 'clear' $v
  $fairA = Take "clouds-$k-fair" 'fair' $v
  $fairB = Take "clouds-$k-fair2" 'fair' $v
  $over = Take "clouds-$k-overcast" 'overcast' $v
  # cover 0 is nearly none, not none: the low layer's density passes 0 here and there (a mean of 0.0003 at the zenith, more near the horizon, where a
  # pixel's ray crosses a vast stretch of the plane), so under 1% of the pixels may differ by more than 2 levels of 255 (a cloud's alpha of 1e-4 over the sky moves a pixel one level by rounding)
  $n0, $total = Differ $none $clear 2
  Write-Output "${k}: cover 0 differs from no clouds in $n0 of $total pixels"
  if ($n0 -gt $total / 100) { Write-Output "FAIL ${k}: cover 0 draws cloud over more than 1% of the picture"; $ok = $false }
  $n, $total = Differ $none $fairA
  Write-Output "${k}: fair differs from no clouds in $n of $total pixels"
  if ($n -lt $total / 50) { Write-Output "FAIL ${k}: fair draws (almost) nothing"; $ok = $false }
  if (SameBytes $fairA $fairB) { Write-Output "${k}: two fair pictures are identical" } else { $n2, $t2 = Differ $fairA $fairB; Write-Output "FAIL ${k}: two fair pictures differ in $n2 pixels"; $ok = $false }
  $n3, $t3 = Differ $none $over
  Write-Output "${k}: overcast differs from no clouds in $n3 of $t3 pixels"
  if ($k -eq 'zenith' -and $n3 -lt $t3 * 0.9) { Write-Output "FAIL zenith: overcast covers under 90% of the scene"; $ok = $false }
}
# W751: worlds with clouds of their own (tools\fixtures\clouds-*.ddd), from the ground under a sky of their own. -Before is a folder of
# pictures of clouds-one and clouds-two taken before a change (the same names): each must then be the same picture. They are taken in
# one fixed order with a person file of their own, so that the same pictures show the same chrome.
$env:PEGASUS_BROWSER_FILE = "$Out\person-own.txt"
Remove-Item $env:PEGASUS_BROWSER_FILE -ErrorAction SilentlyContinue
$own = @{ '20' = '0,160,0,0,3580,-9397,70'; 'zenith' = '0,160,0,0,10160,-1,70' }
function TakeWorld($name, $world, $v, $after = 30) {
  $file = "$Out\$name.png"
  Remove-Item $file -ErrorAction SilentlyContinue
  & pwsh -NoProfile -File $lr -LrBuild -LrLane $Lane -LrCores 2 $exe --no-audio --world "$root\tools\fixtures\$world.ddd" --shot $file --shot-view $v --shot-after $after | Out-Null
  if (-not (Test-Path $file)) { throw "no picture $file" }
  $file
}
$null = TakeWorld 'warmup' 'clouds-one' $own['20']
foreach ($w in 'clouds-one', 'clouds-two') {
  foreach ($k in '20', 'zenith') {
    $p = TakeWorld "$w-$k" $w $own[$k]
    if ($Before) {
      $n, $total = Differ "$Before\$w-$k.png" $p 2
      $exact, $total = Differ "$Before\$w-$k.png" $p
      Write-Output "$w ${k}: differs from the picture before the change in $n of $total pixels by more than 2 levels ($exact at all)"
      # (a shader recompiled from different code rounds differently, and near the horizon a lattice cell flips here and there:
      # measured 0.31% and 0.24% of the pixels looking up at 20 degrees, 0 at the zenith; the old arithmetic reading the new
      # block gives 0 everywhere, so the numbers sent are the same)
      if ($n -gt $total / 200) { Write-Output "FAIL $w ${k}: not as before"; $ok = $false }
    }
  }
}
foreach ($w in 'clouds-turned', 'clouds-four') {
  foreach ($k in '20', 'zenith') {
    $p = TakeWorld "$w-$k" $w $own[$k]
    $n, $total = Differ "$Out\clouds-two-$k.png" $p
    Write-Output "$w ${k}: differs from clouds-two in $n of $total pixels"
    if ($n -lt $total / 50) { Write-Output "FAIL $w ${k}: the same picture as two unturned layers"; $ok = $false }
  }
}
# drift: 1800 steps (30 s) on, the drifting world's picture has moved; the still one's has not
foreach ($k in '20', 'zenith') {
  $a = TakeWorld "clouds-drift-$k" 'clouds-drift' $own[$k]
  $b = TakeWorld "clouds-drift-$k-later" 'clouds-drift' $own[$k] 1830
  $n, $total = Differ $a $b 2
  Write-Output "drift ${k}: 30 s later differs in $n of $total pixels by more than 2 levels"
  if ($n -lt $total / 50) { Write-Output "FAIL drift ${k}: did not move"; $ok = $false }
  $c = TakeWorld "clouds-two-$k-later" 'clouds-two' $own[$k] 1830
  $n, $total = Differ "$Out\clouds-two-$k.png" $c 2
  Write-Output "still ${k}: 30 s later differs in $n of $total pixels by more than 2 levels"
  if ($n -gt $total / 1000) { Write-Output "FAIL still ${k}: moved without a drift"; $ok = $false }
}
# three layers (big and small cumulus under cirrus drawn out five times): a picture to look at, unlike the two-layer one
$p = TakeWorld 'clouds-three-20' 'clouds-three' $own['20']
$n, $total = Differ "$Out\clouds-two-20.png" $p
Write-Output "clouds-three 20: differs from clouds-two in $n of $total pixels"
if ($n -lt $total / 50) { Write-Output "FAIL clouds-three: the same picture as two layers"; $ok = $false }
# a full cover: red and opaque, so any clear sky above the horizon shows (rows 110 to 430 of the view up are over 8 degrees, above the
# horizon's fade; the whole scene looking at the zenith)
foreach ($k in '20', 'zenith') {
  $p = TakeWorld "clouds-full-$k" 'clouds-full' $own[$k]
  $last = if ($k -eq '20') { 430 } else { 620 }
  $o = & python -I "$PSScriptRoot\shotred.py" $p 110 $last
  Write-Output "full cover ${k}: $o (rows 110-$last)"
  if ($o -notmatch '^notred=0 ') { Write-Output "FAIL full cover ${k}: clear sky"; $ok = $false }
}
# W753: one number moves clouds and fog together (fixtures\clouds-formula.ddd, its `storm` written at 0, 0.5 and 1), and a tint
# over the sky parts changes neither
$env:PEGASUS_SHOT_BIG = ''
function Shot($name, $text, $v) {
  $world = "$Out\$name.ddd"
  Set-Content -NoNewline -Path $world -Value $text
  $file = "$Out\$name.png"
  Remove-Item $file -ErrorAction SilentlyContinue
  & pwsh -NoProfile -File $lr -LrBuild -LrLane $Lane -LrCores 2 $exe --no-audio --world $world --shot $file --shot-size 640x360 --shot-view $v --shot-after 30 | Out-Null
  if (-not (Test-Path $file)) { throw "no picture $file" }
  $file
}
# W767: at night a closed cover does not brighten the picture (fixtures\clouds-night.ddd against itself at cover 0, mostly sky)
$night = Get-Content -Raw "$PSScriptRoot\fixtures\clouds-night.ddd"
if ($night -notmatch 'cover: 1,') { throw 'clouds-night.ddd has no cover to clear' }
$clearNight = $night.Replace('cover: 1,', 'cover: 0,')
function Luma($p) {
  $o = & python -I "$PSScriptRoot\shotmean.py" $p 0 0 640 360
  if ($o -notmatch 'red=([\d.]+) green=([\d.]+) blue=([\d.]+)') { throw "shotmean: $o" }
  [math]::Round(0.2126 * [double]$Matches[1] + 0.7152 * [double]$Matches[2] + 0.0722 * [double]$Matches[3], 1)
}
$null = Shot 'night-warmup' $clearNight $own['20']
foreach ($k in '20', 'zenith') {
  $a = Shot "night-$k-clear" $clearNight $own[$k]
  $b = Shot "night-$k-overcast" $night $own[$k]
  $ya = Luma $a; $yb = Luma $b
  Write-Output "night ${k}: mean luma clear $ya, overcast $yb"
  if ($yb -gt $ya) { Write-Output "FAIL night ${k}: overcast is brighter than clear"; $ok = $false }
}
$formula = Get-Content -Raw "$PSScriptRoot\fixtures\clouds-formula.ddd"
function Storm($s) { $formula.Replace('var storm: number = 0.5;', "var storm: number = $s;") }
$look = $views['20']
$null = Shot 'storm-warmup' (Storm '0.0') $look
$s0 = Shot 'storm-0' (Storm '0.0') $look
$s5 = Shot 'storm-half' (Storm '0.5') $look
$s1 = Shot 'storm-1' (Storm '1.0') $look
foreach ($pair in @(@('0 to half', $s0, $s5), @('half to 1', $s5, $s1))) {
  $n, $total = Differ $pair[1] $pair[2] 2
  Write-Output "storm $($pair[0]): differs in $n of $total pixels"
  if ($n -lt $total / 4) { Write-Output "FAIL storm $($pair[0]): clouds and fog did not move"; $ok = $false }
}
$tinted = (Storm '0.5') -replace '(?s)(  part clouds: .*?part haze: [^\n]*\n)', "  part shade: box(width: 0.1, height: 0.1, depth: 0.1), material: matte(srgb(90, 90, 90)), at: (0, 0, 0), tint: 0.1 {`n`$1  }`n"
if ($tinted -notmatch 'tint: 0\.1') { throw 'the tinted world was not written' }
$st = Shot 'storm-half-tinted' $tinted $look
$n, $total = Differ $s5 $st 2
Write-Output "storm half under a tint of 0.1: differs in $n of $total pixels"
if ($n -gt $total / 1000) { Write-Output "FAIL a tint over the sky parts changed the picture"; $ok = $false }
# W753: in a world with no skyDome, the lawn darkens steadily as cover rises through the change from the metered exposure to
# the fixed one (a box of lawn, low on the right of the view from the island's path)
$plain = Get-Content -Raw "$root\worlds\island.ddd"
$last = $null
foreach ($c in '0.40', '0.45', '0.50', '0.55', '0.60', '0.65', '0.70', '0.75', '0.80') {
  $sky = "part clouds: cloudLayers([cloudLayer(altitude: 1800 m, thickness: 200 m, cover: $c, density: 1, scale: 2500 m)]), at: around(camera, rotation: world);"
  $text = $plain.Replace('// the sky is made from the sun', "// the sky is made from the sun`n  $sky")
  $p = Shot "lawn-$c" $text '-1600,750,36500,-1600,850,32500,75'
  $o = & python -I "$PSScriptRoot\shotmean.py" $p 400 270 620 340
  if ($o -notmatch 'green=([\d.]+)') { throw "shotmean: $o" }
  $green = [double]$Matches[1]
  Write-Output "lawn at cover ${c}: $o"
  if ($null -ne $last -and ($green -gt $last + 1 -or [math]::Round($last - $green, 1) -gt 8)) { Write-Output "FAIL lawn at cover ${c}: green $last to $green"; $ok = $false }
  $last = $green
}
if ($ok) { Write-Output "cloud-test: ok" }
exit $(if ($ok) { 0 } else { 1 })
