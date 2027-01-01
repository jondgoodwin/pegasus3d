# Tests of update.ps1: a pretend repository, web server, Cone and folders in a temporary folder. Nothing real is built,
# installed or restarted: copies of the scripts have C:\src\ rewritten to that folder, and pretend `python` and `ssh`
# come first on PATH. (What runs on the web server has its own test: tools\deploy\test-publish-worlds.sh.)
# usage: update-test.ps1 [-Repo <the tree whose scripts are tested>] [-Keep]      exit 0 if all pass
param([string]$Repo = "$PSScriptRoot\..", [switch]$Keep)
$ErrorActionPreference = 'Stop'
$env:BROWSER_TURN = '1'   # its Pegasus is a stand-in, so no wait for memory (waitmemory.ps1)
$Repo =[IO.Path]::GetFullPath($Repo)
$t = (New-Item -ItemType Directory -Force "$env:TEMP\update-test-$PID").FullName
$main = "$t\pegasus3d"; $standing = "$t\pegasus3d-publish"; $hub = "$t\pegasus-hub"; $box = "$t\box"
$laptopRecord = "$hub\installed.txt"; $serverRecord = "$box\installed"
$script:fails = @()
function Check([string]$Name, [bool]$Ok) {
  if ($Ok) { Write-Host "ok   $Name" }
  else { Write-Host "FAIL $Name"; $script:fails += $Name; $script:out | Select-Object -Last 6 | ForEach-Object { Write-Host "     | $_" } }
}
function Set-Text([string]$File, [string]$Text) { New-Item -ItemType Directory -Force (Split-Path $File) | Out-Null; Set-Content -LiteralPath $File $Text }
function Invoke-Git { git -C $main @args; if ($LASTEXITCODE -ne 0) { throw "git $args failed" } }
function Save-Commit([string]$Message) { Invoke-Git add -A; Invoke-Git commit --quiet -m $Message; git -C $main rev-parse HEAD }

# ---- the pretend machines: what each is asked is a file of its own in calls\ (builds run at once, so one file would lose
# lines); PRETEND_FAIL names what fails; PRETEND_SLEEP slows a build
New-Item -ItemType Directory -Force "$t\calls" | Out-Null
Set-Text "$t\bin\python.ps1" @'
$leaf = Split-Path (Get-Location) -Leaf
Set-Content "$env:PRETEND\calls\$([guid]::NewGuid())" "build $leaf"
if ($env:PRETEND_SLEEP) { Start-Sleep ([int]$env:PRETEND_SLEEP) }
if ($env:PRETEND_FAIL -eq $leaf) { 'pretend: the build failed'; exit 1 }
New-Item -ItemType Directory -Force build\release | Out-Null
Set-Content "build\release\$leaf.exe" (git rev-parse HEAD)
exit 0
'@
Set-Text "$t\bin\ssh.ps1" @'
$command = $args[-1]; $null = @($input)
if ($env:PRETEND_FAIL -eq 'unreachable') { exit 255 }
$installed = "$env:PRETEND\box\installed"
if ($command -match '^bash -s -- (build|install) (\S+) (\S+)$') {
  $do, $commit, $cone = $Matches[1], $Matches[2], $Matches[3]
  Set-Content "$env:PRETEND\calls\$([guid]::NewGuid())" "server-$do $commit $cone"
  if ($env:PRETEND_FAIL -eq "server-$do") { "pretend: the server's $do failed"; exit 1 }
  if ($do -eq 'install') { Set-Content $installed "$commit $cone" }
} elseif (Test-Path $installed) { Get-Content $installed }
exit 0
'@
New-Item -ItemType Directory -Force $box | Out-Null

# ---- the pretend repository: its scripts are the tested tree's, with C:\src\ rewritten
git init --quiet --bare -b master "$t\origin.git"
git clone --quiet "$t\origin.git" $main 2>$null
Invoke-Git config user.email test@example.invalid; Invoke-Git config user.name test; Invoke-Git config core.autocrlf false
foreach ($f in 'tools\update.ps1', 'tools\update-server.sh', 'tools\coneenv.ps1', 'tools\waitmemory.ps1', 'pegasus\tools\hub-refresh.ps1', 'pegasus\tools\hub-edited.ps1') {
  Set-Text "$main\$f" (Get-Content -Raw "$Repo\$f").Replace('C:\src\', "$t\").TrimEnd()
}
Set-Text "$main\.gitignore" 'build/'
Set-Text "$main\pegasus\data\web3dmark.png" 'mark'
Set-Text "$main\pegasus\data\input-bindings.map" 'table'
Set-Text "$main\pegasus\fonts\a.ttf" 'letters'
Set-Text "$main\pegasus\src\main.cone" 'one'
Set-Text "$main\worldlint\src\main.cone" 'one'
# c0: a commit from before -Commit, whose hub-refresh.ps1 knows nothing of the standing folder
$refresh = (Get-Content -Raw "$main\pegasus\tools\hub-refresh.ps1").TrimEnd()
Set-Text "$main\pegasus\tools\hub-refresh.ps1" 'exit 0'
$c0 = Save-Commit c0
Set-Text "$main\pegasus\tools\hub-refresh.ps1" $refresh
$c1 = Save-Commit c1
Set-Text "$main\pegasus\src\main.cone" 'two'; $c2 = Save-Commit c2
Set-Text "$main\pegasus\src\main.cone" 'three'; $c3 = Save-Commit c3
Invoke-Git push --quiet origin master
Invoke-Git checkout --quiet -b side $c1
Set-Text "$main\pegasus\src\main.cone" 'aside'; $off = Save-Commit off
Invoke-Git push --quiet origin side
Invoke-Git checkout --quiet master
$cone = 'a' * 40; $cone2 = 'b' * 40
Set-Text "$t\cone-official\official.txt" $cone

$env:PRETEND = $t
$env:PATH = "$t\bin;$env:PATH"
$env:TEMP = (New-Item -ItemType Directory -Force "$t\temp").FullName
$pwsh = (Get-Process -Id $PID).Path
$updater = "$main\tools\update.ps1"
function Clear-Calls { Get-ChildItem "$t\calls" -File | Remove-Item }
function Test-Called { @(Get-ChildItem "$t\calls" -File).Count -gt 0 }
function Invoke-Update {     # runs $updater with the arguments given; leaves $out, $code and $calls
  Clear-Calls
  $script:out = @(& $pwsh -NoProfile -File $updater @args 2>&1 | ForEach-Object { "$_" })
  $script:code = $LASTEXITCODE
  $script:calls = @(Get-ChildItem "$t\calls" -File | Get-Content)
}
function Start-Update([string]$Log) {     # the same, beside this script
  Clear-Calls
  $p = Start-Process $pwsh -ArgumentList '-NoProfile', '-File', $updater, '-Commit', $c3 -NoNewWindow -PassThru -RedirectStandardOutput "$t\$Log"
  $null = $p.Handle      # without it the exit code is lost
  $p
}
function Get-Last { "$($script:out[-1])" }
function Get-Count([string]$Pattern) { @($script:calls -match $Pattern).Count }
function Get-Record([string]$Where) { if (Test-Path $Where) { "$(Get-Content $Where -TotalCount 1)".Trim() } }
function Set-Records([string]$Laptop, [string]$Server) { Set-Text $laptopRecord $Laptop; Set-Text $serverRecord $Server }

try {
  # ---- a commit that isn't on master
  Invoke-Update -Commit $off
  Check 'not on master: refused, nothing built' ($code -ne 0 -and $calls.Count -eq 0 -and (Get-Last) -match 'not in origin/master')
  Invoke-Update -Commit ('0' * 40)
  Check 'unknown commit: refused' ($code -ne 0 -and $calls.Count -eq 0 -and (Get-Last) -match 'not in origin/master')
  Invoke-Update -Commit master
  Check 'not 40 hex: refused' ($code -ne 0 -and $calls.Count -eq 0 -and (Get-Last) -match 'not a 40-digit')

  # ---- the first install: from the standing folder; the main checkout is neither moved nor asked to be clean
  Invoke-Git reset --quiet --hard $c1
  Add-Content "$main\pegasus\src\main.cone" 'not committed'
  Invoke-Update -Commit $c2
  Check 'first install: exit 0, both built and installed' ($code -eq 0 -and (Get-Count '^build pegasus') -eq 1 -and (Get-Count '^build worldlint') -eq 1 -and (Get-Count '^server-build') -eq 1 -and (Get-Count '^server-install') -eq 1)
  Check 'first install: the hub has Pegasus and the linter of that commit' ((Get-Record "$hub\pegasus.exe") -eq $c2 -and (Get-Record "$hub\worldlint.exe") -eq $c2)
  Check 'first install: both sides record the commit and Cone' ((Get-Record $laptopRecord) -eq "$c2 $cone" -and (Get-Record $serverRecord) -eq "$c2 $cone")
  Check 'first install: the standing folder is a detached work tree at the commit' ((Test-Path "$standing\.git" -PathType Leaf) -and (git -C $standing rev-parse HEAD) -eq $c2 -and -not (git -C $standing branch --show-current))
  Check 'first install: the main checkout is where and as it was' ((git -C $main rev-parse HEAD) -eq $c1 -and (git -C $main status --porcelain) -match 'main.cone')

  # ---- the same, and an older one
  Invoke-Update -Commit $c2
  Check 'same: exit 0, nothing built or restarted' ($code -eq 0 -and $calls.Count -eq 0 -and (Get-Last) -match 'Nothing to do')
  Invoke-Update -Commit $c1
  Check 'older: exit 0, nothing built, both commits named' ($code -eq 0 -and $calls.Count -eq 0 -and (Get-Last) -match $c1.Substring(0, 8) -and (Get-Last) -match $c2.Substring(0, 8))
  Set-Records "$c1 $cone" $c3
  Invoke-Update -Commit $c2
  Check 'newer on the server, its Cone unrecorded: passed over, nothing overwritten' ($code -eq 0 -and $calls.Count -eq 0 -and (Get-Record $serverRecord) -eq $c3)
  Set-Records "$c3 $cone" "$c1 $cone"
  Invoke-Update -Commit $c2
  Check 'newer on the laptop, older server: nothing installed, and both said' ($code -eq 0 -and $calls.Count -eq 0 -and (Get-Last) -match 'laptop has' -and (Get-Last) -match 'the other side is older')
  Set-Records "$off $cone" "$c2 $cone"
  Invoke-Update -Commit $c3
  Check 'installed neither before nor after: nonzero' ($code -ne 0 -and $calls.Count -eq 0 -and (Get-Last) -match 'neither before nor after')

  # ---- one side behind, or without a record, or with another Cone
  Set-Records "$c2 $cone" "$c1 $cone"
  Invoke-Update -Commit $c2
  Check 'server behind: only the server is built and installed' ($code -eq 0 -and (Get-Count '^build ') -eq 0 -and (Get-Count '^server-install') -eq 1 -and (Get-Record $serverRecord) -eq "$c2 $cone")
  Set-Records "$c1 $cone" "$c2 $cone"
  Invoke-Update -Commit $c2
  Check 'laptop behind: only the laptop is built and installed' ($code -eq 0 -and (Get-Count '^build ') -eq 2 -and (Get-Count '^server-') -eq 0 -and (Get-Record $laptopRecord) -eq "$c2 $cone" -and (Get-Record "$hub\pegasus.exe") -eq $c2)
  Remove-Item $laptopRecord
  Invoke-Update -Commit $c2
  Check 'no record on the laptop: brought up' ($code -eq 0 -and (Get-Count '^build ') -eq 2 -and (Get-Count '^server-') -eq 0)
  Set-Text $serverRecord $c2
  Invoke-Update -Commit $c2
  Check 'server record without a Cone: brought up' ($code -eq 0 -and (Get-Count '^server-install') -eq 1 -and (Get-Record $serverRecord) -eq "$c2 $cone")
  Invoke-Update -Commit $c2 -Cone $cone2
  Check 'another Cone: both again' ($code -eq 0 -and (Get-Count '^build ') -eq 2 -and (Get-Count "^server-install $c2 $cone2") -eq 1 -and (Get-Record $laptopRecord) -eq "$c2 $cone2")

  # ---- what fails installs nothing, or says which part is in place
  foreach ($what in 'pegasus', 'worldlint', 'server-build') {
    Set-Records "$c1 $cone" "$c1 $cone"
    $env:PRETEND_FAIL = $what
    Invoke-Update -Commit $c2
    Check "failed build ($what): nonzero, nothing installed" ($code -ne 0 -and (Get-Count '^server-install') -eq 0 -and (Get-Record $laptopRecord) -eq "$c1 $cone" -and (Get-Record $serverRecord) -eq "$c1 $cone" -and (Get-Last) -match 'NOTHING INSTALLED')
  }
  $env:PRETEND_FAIL = 'server-install'
  Invoke-Update -Commit $c2
  Check 'failed server install: nonzero, the laptop untouched' ($code -ne 0 -and (Get-Record $laptopRecord) -eq "$c1 $cone")
  $env:PRETEND_FAIL = 'unreachable'
  Invoke-Update -Commit $c2
  Check 'server unreachable: nonzero, nothing built' ($code -ne 0 -and (Get-Count '^build ') -eq 0 -and (Get-Last) -match 'NOTHING INSTALLED')
  $env:PRETEND_FAIL = ''
  Set-Records "$c1 $cone" "$c1 $cone"
  Set-Text "$hub\data\input-bindings.map" 'an old table'
  $held = [IO.File]::Open("$hub\data\input-bindings.map", 'Open', 'Read', 'None')      # hub-refresh can't write it
  Invoke-Update -Commit $c2
  $held.Dispose()
  Check 'failed hub refresh: nonzero, the laptop has no record' ($code -ne 0 -and -not (Test-Path $laptopRecord) -and (Get-Record $serverRecord) -eq "$c2 $cone")

  # ---- the standing folder and old commits
  Add-Content "$standing\pegasus\src\main.cone" 'changed by hand'
  Set-Records "$c1 $cone" "$c1 $cone"
  Invoke-Update -Commit $c2
  Check 'standing folder with changes: stops and says so' ($code -ne 0 -and $calls.Count -eq 0 -and (Get-Last) -match 'has changes')
  git -C $standing checkout --quiet -- .
  Remove-Item $laptopRecord, $serverRecord
  Invoke-Update -Commit $c0
  Check 'a commit from before -Commit: refused before anything is built' ($code -ne 0 -and $calls.Count -eq 0 -and -not (Test-Path $laptopRecord) -and (Get-Last) -match 'older than')

  # ---- -BuildOnly, without -Commit, and from elsewhere
  Set-Records "$c3 $cone" "$c3 $cone"
  Invoke-Update -Commit $c2 -BuildOnly
  Check '-Commit -BuildOnly: builds both whatever is installed, installs nothing' ($code -eq 0 -and (Get-Count '^build ') -eq 2 -and (Get-Count '^server-build') -eq 1 -and (Get-Count '^server-install') -eq 0 -and (Get-Record $laptopRecord) -eq "$c3 $cone")
  Invoke-Git checkout --quiet -- .
  Invoke-Git reset --quiet --hard $c1
  Invoke-Update
  Check 'without -Commit: the latest master, installed from the main checkout and recorded' ($code -eq 0 -and (git -C $main rev-parse HEAD) -eq $c3 -and (Get-Record $laptopRecord) -eq "$c3 $cone" -and (Get-Record $serverRecord) -eq "$c3 $cone")
  Invoke-Git worktree add --quiet --detach "$t\lane" $c3
  $updater = "$t\lane\tools\update.ps1"
  Invoke-Update -Commit $c3
  Check 'another work tree still does not install' ($code -ne 0 -and $calls.Count -eq 0)
  $updater = "$main\tools\update.ps1"

  # ---- one at a time
  Set-Records "$c2 $cone" "$c2 $cone"
  $held = [IO.File]::Open("$t\pegasus-update.lock", 'OpenOrCreate', 'ReadWrite', 'None')
  $second = Start-Update second.log
  Start-Sleep 6
  Check 'a second run waits' (-not $second.HasExited -and -not (Test-Called))
  $held.Dispose()
  Check 'and goes on when the first has ended' ($second.WaitForExit(120000) -and $second.ExitCode -eq 0 -and (Get-Record $laptopRecord) -eq "$c3 $cone")

  $updater = "$main\tools\update-impatient.ps1"
  Set-Text $updater ((Get-Content -Raw "$main\tools\update.ps1") -replace '(?m)^\$lockSeconds = \d+', '$lockSeconds = 3')
  $held = [IO.File]::Open("$t\pegasus-update.lock", 'OpenOrCreate', 'ReadWrite', 'None')
  Invoke-Update -Commit $c3
  Check 'a wait that runs out: nonzero, with a line that says why' ($code -ne 0 -and $calls.Count -eq 0 -and (Get-Last) -match 'another update.ps1')
  $held.Dispose()
  $updater = "$main\tools\update.ps1"

  Set-Records "$c2 $cone" "$c2 $cone"
  $env:PRETEND_SLEEP = '60'
  $killed = Start-Update killed.log
  foreach ($i in 1..120) { if (Test-Called) { break }; Start-Sleep -Milliseconds 500 }
  Stop-Process -Id $killed.Id -Force
  $killed.WaitForExit()
  $env:PRETEND_SLEEP = ''
  $began = Get-Date
  Invoke-Update -Commit $c3
  Check 'a lock left by a killed program does not block' ($code -eq 0 -and ((Get-Date) - $began).TotalSeconds -lt 45 -and (Get-Record $laptopRecord) -eq "$c3 $cone")
} finally {
  if ($Keep) { Write-Host "kept: $t" }
  else { Set-Location $Repo; Remove-Item $t -Recurse -Force -ErrorAction SilentlyContinue }
}
if ($script:fails) { Write-Host "$($script:fails.Count) FAILED"; exit 1 }
Write-Host 'all passed'
exit 0
