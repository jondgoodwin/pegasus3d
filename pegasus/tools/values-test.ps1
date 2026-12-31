# Covers: conescript/src/understand.cone, pegasuscore/src/loaderactor.cone
# W587, driven: (a) `pbr(...)` builds the same material as `physical(...)`: one world written both ways gives the same meshhash lines
# and the same counts of parts and keys; (b) a world with a dependency loop does not load: the loader says so and the world has no parts.
# Headless: no window.   pwsh tools\values-test.ps1
$here = Split-Path -Parent $PSCommandPath
. (Join-Path $here 'testenv.ps1')   # W408: the test window stays off the screen
$exe = (Resolve-Path (Join-Path $here '..\build\release\pegasus.exe')).Path
$env:PEGASUS_MESH_HASHES = '1'
$env:PEGASUS_MESH_CACHE = 'off'
if (-not $env:PEGASUS_BROWSER_FILE) { $env:PEGASUS_BROWSER_FILE = Join-Path $env:TEMP "values-test-browser-$PID.txt" }
$dir = Join-Path $env:TEMP "values-test-$PID"
$null = New-Item -ItemType Directory -Force $dir
$failed = 0
function Check($what, $ok) { if ($ok) { Write-Output "PASS: $what" } else { Write-Output "FAIL: $what"; $script:failed++ } }
function Run-World($name, $text) {
  $path = Join-Path $dir "$name.ddd"
  Set-Content -Path $path -Value $text
  $out = (& $exe --world $path --steps 60 --no-audio 2>&1 | Out-String)
  [pscustomobject]@{ out = $out; code = $LASTEXITCODE }
}
$template = @'
world hello {
  folder materials {
    material stone: MATERIAL(color: srgb(140, 140, 135), roughness: 0.7);
  }
  part block: box(width: 2, height: 1, depth: 2), material: materials.stone;
  waypoint start, at: (0, 0, 6), facing: (0, 0, -1);
}
'@
$old = Run-World 'physical' $template.Replace('MATERIAL', 'physical')
$new = Run-World 'pbr' $template.Replace('MATERIAL', 'pbr')
function Hashes($o) { @($o -split "`r?`n" | Where-Object { $_ -match '^meshhash ' } | Sort-Object -Unique) -join "`n" }
function Counts($o) { @([regex]::Matches($o, '\d+ parts, \d+ distinct mesh keys, \d+ distinct material keys, \d+ problems') | ForEach-Object Value) -join ';' }
Write-Output "physical: $(Counts $old.out) exit $($old.code)"
Write-Output "pbr:      $(Counts $new.out) exit $($new.code)"
Write-Output (Hashes $old.out)
Check 'physical(...) loads with no problem' ($old.out -match '[1-9]\d* parts, \d+ distinct mesh keys, [1-9]\d* distinct material keys, 0 problems' -and $old.code -eq 0)
Check 'pbr(...) gives the same counts as physical(...)' ((Counts $old.out) -eq (Counts $new.out) -and (Counts $new.out) -ne '')
Check 'pbr(...) gives the same meshhash lines (the same content keys) as physical(...)' ((Hashes $old.out) -eq (Hashes $new.out) -and (Hashes $new.out) -ne '')

$loop = @'
world hello {
  folder materials {
    material stone: matte(srgb(140, 140, 135));
  }
  part block: box(width: 2, height: 1, depth: 2), material: materials.stone;
  calc a: number = b + 1;
  calc b: number = a + 1;
  waypoint start, at: (0, 0, 6), facing: (0, 0, -1);
}
'@
$bad = Run-World 'loop' $loop
Write-Output ($bad.out -split "`r?`n" | Where-Object { $_ -match 'loop|loader: world' } | Select-Object -First 4)
Check 'a dependency loop is told once, naming the values in it' ($bad.out -match 'a dependency loop is refused' -and $bad.out -match '\ba\b' -and $bad.out -match '\bb\b')
Check 'a world with a dependency loop does not load: it has no parts' ($bad.out -match 'refused: a dependency loop' -and $bad.out -notmatch '[1-9]\d* parts, \d+ distinct mesh keys')
Remove-Item -Recurse -Force $dir
if ($failed -gt 0) { Write-Output "FAILED: $failed"; exit 1 }
Write-Output 'ok'
