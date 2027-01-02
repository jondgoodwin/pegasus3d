# Covers: pegasus/src/playeractor.cone, pegasuscore/src/loaderactor.cone, pegasuscore/src/worldimage.cone, pegasuscore/src/messages.cone, conescript/src/understand.cone, conescript/src/parser.cone, pegasus/tools/fixtures/scenes.ddd, pegasus/tools/fixtures/scenes-space.ddd, pegasus/tools/fixtures/scenes-far/garden.ddd, pegasus/tools/fixtures/scenes-broken.ddd
# A world's scenes (W791): every address "x.ddd#scene[.waypoint]" opens cold and builds only what it names; a scene's file is
# not read before it is asked for; the menu's one list goes there and back, on the screen and (PEGASUS_XR_SIM) in the headset;
# a portal names a scene, and a portal in a scene is read from its own file's folder; Back returns to where the person stood;
# a scene's file changed reloads the scene; a scene with no file leaves the person where they are.
# Usage: scenes-test.ps1
# Build first: pegasus (release).
$out = Join-Path (Split-Path -Parent $PSScriptRoot) "build\run-scenes"
New-Item -ItemType Directory -Force $out | Out-Null
Remove-Item "$out\*" -Recurse -Force -ErrorAction SilentlyContinue
. (Join-Path $PSScriptRoot 'drive-lib.ps1')   # $pg, $exe, $fail, Check, Run-Script, Start-Window
$env:PEGASUS_MESH_CACHE = Join-Path $env:TEMP "scenes-test-cache-$PID"

# a copy of the three worlds, so that the reload check can change a file
$w = Join-Path $out 'w'
New-Item -ItemType Directory -Force "$w\scenes-far" | Out-Null
foreach ($f in 'scenes.ddd', 'scenes-space.ddd', 'scenes-far\garden.ddd', 'scenes-broken.ddd') { Copy-Item (Join-Path $PSScriptRoot "fixtures\$f") (Join-Path $w $f) }
$isle = "$w\scenes.ddd"

# ---- every address, opened cold, without a window ----
function Invoke-Address($name, $address, $more = @()) {
  $p = Start-Process -FilePath $exe -ArgumentList (@("--no-audio", "--world", $address, "--steps", "900") + $more) -WorkingDirectory $pg -RedirectStandardOutput "$out\$name.log" -RedirectStandardError "$out\$name.err" -PassThru -WindowStyle Hidden
  if (-not $p.WaitForExit(120000)) { Write-Host "TIMEOUT: pid $($p.Id)"; Stop-Process -Id $p.Id -Force }
  @(Get-Content "$out\$name.log")
}
$plain = Invoke-Address 'plain' $isle @('--no-proximity')   # (nothing near prepares a scene)
Check 'the world opens at its first waypoint' ([bool]($plain -match 'feet \(-4\.000, 0\.020'))
Check 'its four scenes are listed' ([bool]($plain -match 'names 4 scenes: space garden gone broken'))
Check 'no scene file is read before it is asked for' (-not ($plain -match 'scenes-space\.ddd|garden\.ddd|scenes-missing'))
$a = Invoke-Address 'space' "$isle#space"
Check "a scene's address opens its first waypoint" ([bool]($a -match 'feet \(-3\.000, 0\.020'))
Check 'only the scene is built' (($a -match 'loader: world .*scenes-space\.ddd: \d+ parts') -and -not ($a -match 'loader: world .*scenes\.ddd: \d+ parts'))
Check "a scene's own scene lines do nothing, and are told at their line" ((-not ($a -match 'scenes: .*junk')) -and [bool]($a -match 'scenes-space\.ddd line 7: a scene line does nothing'))
$a = Invoke-Address 'dock' "$isle#space.dock"
Check "a scene's waypoint in an address" ([bool]($a -match "the person arrives at 'dock'"))
$a = Invoke-Address 'lodge' "$isle#lodge"
Check "a waypoint's address as before, with no second reading" (($a -match "the person arrives at 'lodge'") -and -not ($a -match 'the file of .* names'))
$a = Invoke-Address 'nothing' "$isle#nothing"
Check 'a name that is neither is told and lands at the first' ([bool]($a -match "no waypoint named 'nothing': the person is at the first one"))
$a = Invoke-Address 'space-nothing' "$isle#space.nothing"
Check '... in a scene too' ([bool]($a -match "no waypoint named 'nothing': the person is at the first one") -and [bool]($a -match 'feet \(-3\.000, 0\.020'))

# ---- portals: to a scene by its name, and back to the world from a scene in another folder ----
$a = Invoke-Address 'portal' $isle @('--no-proximity', '--cross-at', '60')
Check 'a portal to: NAME goes to the scene, at its waypoint' (($a -match '\(the scene space of ') -and ($a -match "the person arrives at 'dock'"))
$a = Invoke-Address 'portal-back' "$isle#garden" @('--no-proximity', '--cross-at', '60')
Check "a scene's portal is read from its folder and goes back to the world" ([bool]($a -match "the person arrives at 'lodge'") -and -not ($a -match '\(the scene .* of .*scenes-far'))

# ---- there and back by the menu, in a window (1280x720, UI scale 1: row n of the page of places at y = 230 + 56n) ----
$toPlaces = @('key esc', 'wait-log shell: menu open', 'wait 400', 'click 680 130', 'wait 600')
$walk = @('key w down', 'wait-log player: through the doorway', 'key w up')
Set-Content "$out\menu.drive" (@('wait-log arrival: all parts drawn', 'wait 1000') + $toPlaces + @('shot list-world.bmp', 'click 640 342') + $walk + @(
  'wait-log inhabits zone 1', 'wait 1500') + $toPlaces + @('shot list-space.bmp', 'click 640 398', 'wait-log player: jumped', 'wait 1200') + $toPlaces + @(
  'click 640 454', 'key w down', 'wait-log inhabits zone 2', 'key w up', 'wait 1500') + $toPlaces + @(   # (scene to scene: the garden's row, under the dock's)
  'click 640 286', 'key w down', 'wait-log inhabits zone 3', 'key w up', 'wait 1500', 'shot back-lodge.bmp'))
Set-Content "$out\broken.drive" (@('wait-log arrival: all parts drawn', 'wait 1000') + $toPlaces + @('click 640 510', 'key w down', 'wait-log the doorway closes', 'key w up', 'wait 800', 'shot broken.bmp'))
Set-Content "$out\back.drive" (@('wait-log arrival: all parts drawn', 'wait 1000') + $toPlaces + @('click 640 398') + $walk + @(
  'wait-log inhabits zone 1', 'wait 1500', 'key lalt down', 'key left', 'key lalt up', 'wait-log inhabits zone 2', 'wait 1500', 'shot back.bmp',
  'key lalt down', 'key right', 'key lalt up', 'wait-log inhabits zone 3', 'wait 1000'))
Set-Content "$out\missing.drive" (@('wait-log arrival: all parts drawn', 'wait 1000') + $toPlaces + @('click 640 454', 'key w down', 'wait-log the doorway closes', 'key w up', 'wait 800', 'shot missing.bmp'))
# W793: a world that is not a scene, typed into the address: the same two faults close its doorway at once
foreach ($case in @(@('gone-world', 'nothing.ddd'), @('broken-world', 'scenes-broken.ddd'))) {
  Set-Content "$out\$($case[0]).drive" @('wait-log arrival: all parts drawn', 'wait 1000', 'key ctrl-l', 'wait 500', "type $($w -replace '\\', '/')/$($case[1])", 'wait 300', 'key enter',
    'wait-log a doorway opens', 'wait 1500', 'key w down', 'wait-log the doorway closes', 'key w up', 'wait 500')
}
$r = Run-Script @(
  @{ Name = 'menu'; World = $isle; Script = "$out\menu.drive" },
  @{ Name = 'back'; World = $isle; Script = "$out\back.drive" },
  @{ Name = 'missing'; World = $isle; Script = "$out\missing.drive" },
  @{ Name = 'broken'; World = $isle; Script = "$out\broken.drive" },
  @{ Name = 'gone-world'; World = $isle; Script = "$out\gone-world.drive" },
  @{ Name = 'broken-world'; World = $isle; Script = "$out\broken-world.drive" })
$l = @(Get-Content $r['menu'].Log)
Check 'menu: Space was crossed to through a doorway' (($l -match 'a doorway opens to .*scenes\.ddd#space') -and ($l -match 'through the doorway') -and ($l -match "lists 2 places: 'The hatch'"))
Check 'menu: its other waypoint is jumped to' ([bool]($l -match "the person arrives at 'dock'"))
Check 'menu: from one scene to another, from the same list' (($l -match 'a doorway opens to .*scenes\.ddd#garden') -and ($l -match "lists 1 places: 'The gate'"))
Check "menu: the world's lodge is crossed to from the scene, and landed on" (($l -match 'a doorway opens to .*scenes\.ddd#lodge') -and ($l -match "the person arrives at 'lodge'"))
$l = @(Get-Content $r['back'].Log)
Check 'back: the garden was crossed to' (($l -match 'through the doorway') -and ($l -match "lists 1 places: 'The gate'"))
Check 'Back returns to the world, where the person stood' (($l -match 'travels to .*scenes\.ddd\s*$') -and ($l -match 'back to where the person left'))
Check 'Forward goes to the garden again' (@($l -match '\(the scene garden of').Count -ge 2)
$l = @(Get-Content $r['missing'].Log)
Check 'a scene with no file: the doorway closes and the person stays' (($l -match 'the doorway closes: the world could not be reached') -and -not ($l -match 'inhabits zone'))
Check '... and it is said on the screen' ([bool]($l -match 'browser: toast: Could not open gone'))
$l = @(Get-Content $r['broken'].Log)
# (W793: "could not be reached" is the doorway closed because the world is known not to open, at once; at its limit of 60 s it says
# "did not become ready in time")
Check 'a scene a mistake stops: told at its line, the doorway closes at once and the person stays' (($l -match 'scenes-broken\.ddd:1:1: ') -and ($l -match 'the doorway closes: the world could not be reached') -and -not ($l -match 'inhabits zone'))
foreach ($case in @(@('gone-world', 'a world with no file'), @('broken-world', 'a world a mistake stops'))) {
  $l = @(Get-Content $r[$case[0]].Log)
  Check "$($case[1]), not a scene: the doorway closes at once and the person stays" (($l -match 'the doorway closes: the world could not be reached') -and -not ($l -match 'did not become ready') -and -not ($l -match 'inhabits zone'))
}

# ---- reload: the scene's own file changed reloads the scene in place ----
Set-Content "$out\reload.drive" @('wait-log the world''s file changed', 'wait-log inhabits zone 1', 'wait 500')
$win = Start-Window @{ Name = 'reload'; World = "$isle#space.dock"; Script = "$out\reload.drive" }
try {
  $until = [DateTime]::Now.AddSeconds(60)
  while ([DateTime]::Now -lt $until -and -not (Select-String -Path $win.Log -Pattern 'arrival: all parts drawn' -Quiet -ErrorAction SilentlyContinue)) { Start-Sleep -Milliseconds 200 }
  Start-Sleep -Seconds 3
  Add-Content "$w\scenes-space.ddd" '// changed by the test'
  if (-not $win.Proc.WaitForExit(90000)) { Write-Host 'TIMEOUT: reload'; Stop-Process -Id $win.Proc.Id -Force }
} finally { if (-not $win.Proc.HasExited) { Stop-Process -Id $win.Proc.Id -Force } }
$l = @(Get-Content $win.Log)
Check 'reload: the scene is reloaded, not the world' (($l -match 'reloading it in place') -and (@($l -match 'started for the world .*scenes-space\.ddd').Count -ge 1) -and -not ($l -match 'started for the world [^(]*scenes\.ddd'))

# ---- the headset: the wrist menu's list, choose the scene, walk into the doorway, arrive, come back ----
Set-Content "$out\xr.xrsim" @('wait 3000', 'menu', 'wait 800', 'aim menu Travel', 'pull', 'wait 800', 'say list', 'aim menu Space', 'pull', 'wait 1500',
  'stick up 2500', 'wait 3000', 'say arrived', 'menu', 'wait 800', 'aim menu Travel', 'pull', 'wait 800', 'aim menu The lodge', 'pull', 'wait 1500',
  'stick up 2500', 'wait 3000', 'say back')
$env:PEGASUS_XR_SIM = "$out\xr.xrsim"
$p = Start-Process -FilePath $exe -ArgumentList @('--no-audio', '--world', $isle) -WorkingDirectory $pg -RedirectStandardOutput "$out\xr.log" -RedirectStandardError "$out\xr.err" -PassThru -WindowStyle Hidden
Remove-Item Env:PEGASUS_XR_SIM
if (-not $p.WaitForExit(120000)) { Write-Host "TIMEOUT: pid $($p.Id)"; Stop-Process -Id $p.Id -Force }
$l = @(Get-Content "$out\xr.log")
Check 'headset: Space chosen on the wrist, walked into, arrived' (($l -match 'a doorway opens to .*#space') -and ($l -match 'through the doorway') -and ($l -match 'the person inhabits zone'))
Check 'headset: and back to the lodge' (($l -match 'a doorway opens to .*#lodge') -and ($l -match "the person arrives at 'lodge'"))

if ($fail) { Write-Host "scenes-test: $fail check(s) FAILED" } else { Write-Host 'scenes-test: all checks passed' }
exit $fail
