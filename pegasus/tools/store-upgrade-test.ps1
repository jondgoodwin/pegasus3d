# Covers: pegasuscore/src/namedstore.cone, worldstore/src/*.cone, pegasus/worlds/gallery.ddd, pegasus/worlds/gallery.state.ddd, pegasus/tools/store-dump.py, pegasus/tools/store-seed.py
# The world store's upgrade at open (W311): a gallery served with --store, then started again on an edited copy of the world.
#   pwsh tools\store-upgrade-test.ps1 [-Mutant NAME]
# A first server makes the store; the test writes the fields into it (shot, tally, bonus; only a click can set a world field,
# and shooting a real bird is gallery-store-test.ps1's); a second server starts on a world, edited or not, and says what it holds.
# (a) a field added  (b) two fields reordered  (c) a field removed  (d) a field's type changed  (e) the copy made before
# (f) a store of another world  (g) parts reordered under a part field  (h) a part field's target removed
# -Mutant runs every server with PEGASUS_MUTANT=NAME; the run must then FAIL: store-by-position, store-part-slot.
param([string]$Mutant = '')
$here = Split-Path -Parent $PSCommandPath
$srvExe = Join-Path $here '..\..\pegasusserver\build\release\pegasus-server.exe'
if (-not (Test-Path -LiteralPath $srvExe -PathType Leaf)) { Write-Output "FAIL: no server exe: looked for $([IO.Path]::GetFullPath($srvExe)) (build pegasusserver)"; exit 1 }
$worlds = (Resolve-Path (Join-Path $here '..\worlds')).Path
. "$PSScriptRoot\..\..\tools\coneenv.ps1"
$tmp = Join-Path $env:TEMP "store-upgrade-test-$PID"
New-Item -ItemType Directory -Force $tmp | Out-Null
$env:PEGASUS_MESH_CACHE = Join-Path $tmp 'cache'
$failed = 0
$serial = 0
function Check($what, $ok) { if ($ok) { Write-Output "PASS: $what" } else { Write-Output "FAIL: $what"; $script:failed++ } }

$ddd = Get-Content (Join-Path $worlds 'gallery.ddd') -Raw
$state = Get-Content (Join-Path $worlds 'gallery.state.ddd') -Raw
$shotLine = [regex]::Match($state, '(?m)^field shot: part[^\r\n]*').Value
$tally = 'field tally: number = 1, mutable: true;'
$bonus = 'field bonus: number = 2, mutable: true;'

# A copy of the gallery in its own folder: the fields declared as 'fields', 'rules' added to the state file, the world edited by 'edit'
# What a click would have set: written into the store the first server made (see store-seed.py)
function Seed($db, [string[]]$sets) { python (Join-Path $here 'store-seed.py') $db @sets }
function Make-World($name, [string[]]$fields, [scriptblock]$edit) {
  $dir = Join-Path $tmp $name
  New-Item -ItemType Directory -Force $dir | Out-Null
  $w = $ddd; if ($edit) { $w = & $edit $w }
  Set-Content (Join-Path $dir 'gallery.ddd') $w -NoNewline
  Set-Content (Join-Path $dir 'gallery.state.ddd') ($state.Replace($shotLine, ($fields -join "`n")) ) -NoNewline
  Join-Path $dir 'gallery.ddd'
}
# One server run of 'world' on the store 'db', 90 steps; its output
function Run($world, $db) {
  $script:serial++
  $so = Join-Path $tmp "s-$script:serial.out"
  if ($Mutant -ne '') { $env:PEGASUS_MUTANT = $Mutant }
  $p = Start-Process $srvExe -ArgumentList @('--world', $world, '--port', '0', '--loopback', '--dev-names', '--steps', '90', '--store', $db) -RedirectStandardOutput $so -RedirectStandardError "$so.err" -PassThru -WindowStyle Hidden
  Remove-Item Env:\PEGASUS_MUTANT -ErrorAction SilentlyContinue
  if (-not $p.WaitForExit(60000)) { Stop-Process -Id $p.Id -Force; Write-Output "   TIMEOUT pid $($p.Id)" }
  (Get-Content $so -Raw) + (Get-Content "$so.err" -Raw)
}
function Says($text) { ($text -split "`r?`n") | Where-Object { $_ -match '^(store:|pegasus-server: (store|no store))' } }
function Has($text, $field, $value) { $text -match "(?m)^store: field $field = $([regex]::Escape($value))\r?$" }
function Dump($db) { @(python (Join-Path $here 'store-dump.py') $db) }
function Fresh($case) { $db = Join-Path $tmp "$case.db"; Copy-Item (Join-Path $tmp 'base.db') $db; $db }
function Copies($db) { @(Get-ChildItem "$db.before-*" -ErrorAction SilentlyContinue | Where-Object { $_.Name -notmatch '-(wal|shm)$' }) }

try {
  $three = @($shotLine, $tally, $bonus)
  $seed = Make-World 'seed' $three
  $out = Run $seed (Join-Path $tmp 'base.db')
  Seed (Join-Path $tmp 'base.db') 'shot:0=@grave', 'tally:1=7', 'bonus:2=9'
  $rows = Dump (Join-Path $tmp 'base.db')
  $rows | Where-Object { $_ -match '^field ' } | ForEach-Object { "   seeded: $_" }
  # (W434: and the world's hidden clock, `clock.now`, which every store holds after the world's own fields)
  Check 'the first server made the store, and the three fields and the clock are in it' ((@($rows | Where-Object { $_ -match '^field ' }).Count -eq 4) -and (@($rows | Where-Object { $_ -match '^field clock\.now ' }).Count -eq 1))
  $same = Make-World 'same' $three

  $db = Fresh 'same'; $t = Run $same $db
  Check 'control: the same world again reads shot, tally and bonus back, and copies nothing' ((Has $t 'shot' 'grave') -and (Has $t 'tally' '7.0') -and (Has $t 'bonus' '9.0') -and (Copies $db).Count -eq 0)

  # (a), (e)
  $added = Make-World 'added' ($three + 'field extra: number = 5, mutable: true;')
  $db = Fresh 'a'; $t = Run $added $db; Says $t | ForEach-Object { "   (a) $_" }
  Check '(a) a field added: the old values back, the new field at its default' ((Has $t 'shot' 'grave') -and (Has $t 'tally' '7.0') -and (Has $t 'bonus' '9.0') -and (Has $t 'extra' '5.0'))
  $c = Copies $db
  Check '(e) the before-copy exists' ($c.Count -eq 1)
  if ($c.Count -eq 1) {
    $t = Run $same $c[0].FullName
    Check '(e) the before-copy opens as the old world: same values, nothing to upgrade' ((Has $t 'tally' '7.0') -and (Has $t 'bonus' '9.0') -and ($t -notmatch 'the world changed'))
  } else { Check '(e) the before-copy opens as the old world' $false }

  # (b)
  $swapped = Make-World 'swapped' @($shotLine, $bonus, $tally)
  $db = Fresh 'b'; $t = Run $swapped $db; Says $t | ForEach-Object { "   (b) $_" }
  Check '(b) two fields reordered: the values follow the names' ((Has $t 'tally' '7.0') -and (Has $t 'bonus' '9.0'))

  # (c)
  $removed = Make-World 'removed' @($shotLine, $tally)
  $db = Fresh 'c'; $t = Run $removed $db; Says $t | ForEach-Object { "   (c) $_" }
  $kept = @(python -c "import sqlite3,struct,sys; d=sqlite3.connect(sys.argv[1]); [print(s, struct.unpack('<d', struct.pack('<q', v))[0]) for s, v in d.execute('select s.name, f.value from retired_field f join retired_schema s on s.num = f.num')]" $db)
  "   (c) retired_field: $($kept -join '; ')"
  Check '(c) a field removed: its row is in retired_field, the others are read' (($kept -contains 'bonus 9.0') -and (Has $t 'tally' '7.0'))

  # (d)
  $typed = Make-World 'typed' @($shotLine, 'field tally: bool = false, mutable: true;', $bonus)
  $db = Fresh 'd'; $t = Run $typed $db; Says $t | ForEach-Object { "   (d) $_" }
  Check "(d) a field's type changed: the server refuses, naming the field, and copies nothing" (($t -match "pegasus-server: store .*'tally'") -and ($t -match 'no store, no service') -and (Copies $db).Count -eq 0)

  # (f)
  $other = Make-World 'other' $three { param($w) $w -replace '(?m)^world gallery\b', 'world elsewhere' }
  $db = Fresh 'f'; $t = Run $other $db; Says $t | ForEach-Object { "   (f) $_" }
  Check '(f) a store of another world refuses' (($t -match "of the world 'gallery'") -and ($t -match 'no store, no service'))

  # (g)
  $moved = Make-World 'moved' $three { param($w) $g = [regex]::Match($w, '(?m)^  part grave:[^\n]*\n').Value; $w.Replace($g, '') -replace '(?m)^  part flock\b', ($g + '  part flock') }
  $db = Fresh 'g'; $t = Run $moved $db; Says $t | ForEach-Object { "   (g) $_" }
  Check '(g) parts reordered in the file: the part field still points at the same part' (Has $t 'shot' 'grave')

  # (h)
  $seedLeg = Make-World 'seedleg' $three
  $db = Join-Path $tmp 'h.db'; $null = Run $seedLeg $db
  Seed $db 'shot:0=@scoreboard.legL', 'tally:1=7'
  $noLeg = Make-World 'noleg' $three { param($w) $w -replace '(?m)^    part legL:[^\n]*\n', '' }
  $t = Run $noLeg $db; Says $t | ForEach-Object { "   (h) $_" }
  Check '(h) the target removed: the field loads as None, with a line naming the field and the old path' ((Has $t 'shot' 'none') -and ($t -match "shot.*scoreboard\.legL") -and (Has $t 'tally' '7.0'))
}
finally {
  if ($env:STORE_LOGS) { New-Item -ItemType Directory -Force $env:STORE_LOGS | Out-Null; Copy-Item (Join-Path $tmp '*.out*') $env:STORE_LOGS -Force }
  Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
}
if ($failed -eq 0) { Write-Output 'store-upgrade-test: all passed'; exit 0 } else { Write-Output "store-upgrade-test: $failed FAILED"; exit 1 }
