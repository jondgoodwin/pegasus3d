# W445: writes the test world's PNGs (pegasus\worlds\textures\): thatch, stone, tile (128 px) and big (5000 x 5000: over the 4096 limit)
Add-Type -AssemblyName System.Drawing
$dir = Join-Path $PSScriptRoot "..\worlds\textures"
New-Item -ItemType Directory -Force $dir | Out-Null
function Save($bmp, $name) { $bmp.Save((Join-Path $dir $name), [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose() }
# thatch: straw-yellow vertical strands, a dark seam every 32 px
$b = New-Object System.Drawing.Bitmap 128,128
$r = New-Object System.Random 7
for ($x=0;$x -lt 128;$x++) { for ($y=0;$y -lt 128;$y++) { $v = 150 + $r.Next(0,60) - ($(if ($y % 32 -lt 3) {70} else {0})); $b.SetPixel($x,$y,[System.Drawing.Color]::FromArgb([Math]::Max(0,$v),[Math]::Max(0,$v-30),30)) } }
Save $b "thatch.png"
# stone: grey blocks with dark mortar
$b = New-Object System.Drawing.Bitmap 128,128
for ($x=0;$x -lt 128;$x++) { for ($y=0;$y -lt 128;$y++) { $row = [Math]::Floor($y/32); $xs = ($x + $(if ($row % 2) {32} else {0})) % 64; $mortar = ($y % 32 -lt 3) -or ($xs -lt 3); $v = if ($mortar) {60} else {130 + (($x*7+$y*13) % 25)}; $b.SetPixel($x,$y,[System.Drawing.Color]::FromArgb($v,$v,$v+4)) } }
Save $b "stone.png"
# tile: red and cream checks
$b = New-Object System.Drawing.Bitmap 128,128
for ($x=0;$x -lt 128;$x++) { for ($y=0;$y -lt 128;$y++) { $c = if ((([Math]::Floor($x/32)) + ([Math]::Floor($y/32))) % 2) { [System.Drawing.Color]::FromArgb(170,60,50) } else { [System.Drawing.Color]::FromArgb(235,225,200) }; $b.SetPixel($x,$y,$c) } }
Save $b "tile.png"
# big: 5000 x 5000 flat blue, over the limit
$b = New-Object System.Drawing.Bitmap 5000,5000
$g = [System.Drawing.Graphics]::FromImage($b); $g.Clear([System.Drawing.Color]::FromArgb(40,80,200)); $g.Dispose()
Save $b "big.png"
# W552: logo: an orange card with a letter-shaped dark band and a round transparent hole (alpha 0), for `cutOut:` (the hole shows what is behind)
$b = New-Object System.Drawing.Bitmap 256,256
for ($x=0;$x -lt 256;$x++) { for ($y=0;$y -lt 256;$y++) {
  $dx = $x - 128; $dy = $y - 128; $d = [Math]::Sqrt($dx*$dx + $dy*$dy)
  if ($d -lt 70) { $c = [System.Drawing.Color]::FromArgb(0, 0, 0, 0) }
  elseif ($d -lt 84) { $c = [System.Drawing.Color]::FromArgb(255, 40, 40, 60) }
  elseif ($x -lt 8 -or $y -lt 8 -or $x -gt 247 -or $y -gt 247) { $c = [System.Drawing.Color]::FromArgb(255, 40, 40, 60) }
  else { $c = [System.Drawing.Color]::FromArgb(255, 240, 150, 40) }
  $b.SetPixel($x, $y, $c) } }
Save $b "logo.png"
# W552: leaf: a green leaf shape (an ellipse with a darker midrib) with transparent surroundings
$b = New-Object System.Drawing.Bitmap 256,256
for ($x=0;$x -lt 256;$x++) { for ($y=0;$y -lt 256;$y++) {
  $dx = ($x - 128) / 70.0; $dy = ($y - 128) / 118.0
  if ($dx*$dx + $dy*$dy -lt 1) {
    $rib = [Math]::Abs($x - 128) -lt 3
    $v = if ($rib) { 60 } else { 110 + (($x * 5 + $y * 3) % 30) }
    $c = [System.Drawing.Color]::FromArgb(255, [Math]::Max(0, $v - 60), $v + 40, 30)
  } else { $c = [System.Drawing.Color]::FromArgb(0, 0, 0, 0) }
  $b.SetPixel($x, $y, $c) } }
Save $b "leaf.png"
