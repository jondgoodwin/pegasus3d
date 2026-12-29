# A change to a world, tested in seconds and seen at once, with nothing compiled (Jon, 29 Dec 2026). The changed files are those under
# pegasus\worlds and pegasus\marketplace that differ from where this tree's branch left origin/master, uncommitted and new ones too.
#   pwsh -NoProfile -File tools\world.ps1 -Show
#       opens every world the change affects with the installed Pegasus, off screen; if all open cleanly, copies the changed files
#       into the installed copy, so an open Pegasus reloads them. No test scripts. Then says where the change laid a surface in the
#       same place as another (opened.ps1 Find-Flicker): it is shown all the same, but -Keep refuses it.
#   pwsh -NoProfile -File tools\world.ps1 -PutBack
#       puts origin/master's versions of the changed files back into the installed copy. This tree is left as it is.
#   pwsh -NoProfile -File tools\world.ps1 -Keep "message"
#       commits the changed files, brings the branch up to date with origin/master, runs tools\merge-checks.ps1 and pushes to master.
# -Show and -PutBack leave a file the person changed in Pegasus alone, and refuse (pegasus\tools\hub-edited.ps1).
# -Hub is for testing. Exit 0 = done; anything else = refused or failed, and the lines say why.
param([switch]$Show, [switch]$PutBack, [string]$Keep = '', [string]$Hub = 'C:\src\pegasus-hub')
$ErrorActionPreference = 'Stop'
$tree = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..')).TrimEnd('\')
$Hub = [IO.Path]::GetFullPath($Hub).TrimEnd('\')
$folders = 'pegasus/worlds', 'pegasus/marketplace'
function Stop-World([string[]]$Why) { $Why | ForEach-Object { Write-Host $_ }; exit 1 }
function Invoke-Git([string[]]$A) {
  $out = @(& git -C $tree -c core.quotepath=false @A)
  if ($LASTEXITCODE) { Stop-World "world: git $($A -join ' ') failed (exit $LASTEXITCODE)" }
  $out
}
# what differs from $Since in the working tree, untracked files too
function Get-Changed([string]$Since, [string[]]$Paths) {
  @(@(Invoke-Git (@('diff', '--name-only', '--no-renames', $Since, '--') + $Paths)) +
    @(Invoke-Git (@('ls-files', '--others', '--exclude-standard', '--') + $Paths)) | Where-Object { $_ } | Sort-Object -Unique)
}
if (([int][bool]$Show + [int][bool]$PutBack + [int][bool]$Keep) -ne 1) { Stop-World 'world: give one of -Show, -PutBack, -Keep "message"' }
$base = Invoke-Git 'merge-base', 'origin/master', 'HEAD'

if ($Keep) {
  $outside = @(Get-Changed $base | Where-Object { $_ -notmatch '^pegasus/(worlds|marketplace)/' })
  if ($outside) { Stop-World (@('world: refused, the branch changes files outside pegasus/worlds and pegasus/marketplace:') + ($outside | ForEach-Object { "  $_" })) }
  if (Get-Changed 'HEAD' $folders) {
    $null = Invoke-Git (@('add', '-A', '--') + @($folders | Where-Object { Test-Path "$tree\$_" }))
    & git -C $tree diff --cached --quiet
    if ($LASTEXITCODE) { $null = Invoke-Git 'commit', '-q', '-m', $Keep }
  }
  if (-not (Invoke-Git 'rev-list', 'origin/master..HEAD')) { Stop-World 'world: nothing to keep' }
  function Update-Branch {
    $null = Invoke-Git 'fetch', '-q', 'origin'
    & git -C $tree rebase -q origin/master 2>&1 | Out-Null
    if ($LASTEXITCODE) {
      $files = @(Invoke-Git 'diff', '--name-only', '--diff-filter=U')
      & git -C $tree rebase --abort 2>&1 | Out-Null
      Stop-World (@('world: conflict with origin/master, nothing pushed:') + ($files | ForEach-Object { "  $_" }))
    }
  }
  function Invoke-Checks {
    & (Get-Process -Id $PID).Path -NoProfile -File "$tree\tools\merge-checks.ps1" -Since origin/master | Out-Host
    if ($LASTEXITCODE) { Stop-World 'world: the checks failed, nothing pushed (the commit stays on the branch)' }
  }
  Update-Branch
  Invoke-Checks
  $said = & git -C $tree push -q origin HEAD:master 2>&1
  if ($LASTEXITCODE) {
    $seen = Invoke-Git 'rev-parse', 'origin/master'
    Update-Branch
    if ((Invoke-Git 'rev-parse', 'origin/master') -eq $seen) { Stop-World (@('world: the push was refused:') + @($said | ForEach-Object { "  $_" })) }
    if (Invoke-Git (@('diff', '--name-only', $seen, 'origin/master', '--') + $folders)) { Invoke-Checks }
    $said = & git -C $tree push -q origin HEAD:master 2>&1
    if ($LASTEXITCODE) { Stop-World (@('world: the push was refused again:') + @($said | ForEach-Object { "  $_" })) }
  }
  "world: kept, master is $(Invoke-Git 'rev-parse', '--short', 'HEAD')"
  exit 0
}

$changed = Get-Changed $base $folders
if (-not $changed) { 'world: nothing changed under pegasus/worlds or pegasus/marketplace'; exit 0 }
. "$tree\pegasus\tools\hub-edited.ps1"
# before anything is written, or time spent: whose are the files that would be
$theirs = @(foreach ($p in $changed) {
    $rel = $p.Substring('pegasus/'.Length); $from = "$tree\$p"; $to = "$Hub\$rel"
    if (-not (Test-Path -LiteralPath $to -PathType Leaf)) { continue }
    if ((Test-Path -LiteralPath $from -PathType Leaf) -and (Get-FileHash -LiteralPath $from).Hash -eq (Get-FileHash -LiteralPath $to).Hash) { continue }
    if (Test-HubEdited $tree $rel $to) { $p }
  })
if ($theirs) {
  Stop-World (@("world: refused, changed in $Hub and never in the repository (someone's own edit):") +
    ($theirs | ForEach-Object { "  $Hub\$($_.Substring('pegasus/'.Length))" }) + 'Copy it into the worktree first.')
}

if ($PutBack) {
  foreach ($p in $changed) {
    $to = "$Hub\$($p.Substring('pegasus/'.Length))"
    & git -C $tree cat-file -e "origin/master:$p" 2>$null
    if (-not $LASTEXITCODE) {
      New-Item -ItemType Directory -Force (Split-Path $to) | Out-Null
      $g = Start-Process git -ArgumentList '-C', "`"$tree`"", 'cat-file', '--filters', "`"origin/master:$p`"" -RedirectStandardOutput $to -NoNewWindow -Wait -PassThru
      if ($g.ExitCode) { Stop-World "world: could not put back $p" }
      "put back $p"
    } elseif (Test-Path -LiteralPath $to) { Remove-Item -LiteralPath $to -Force; "removed $p (master has no such file)" }
  }
  exit 0
}

$exe = "$Hub\pegasus.exe"
if (-not (Test-Path -LiteralPath $exe)) { Stop-World "world: no $exe (tools\update.ps1 installs it)" }
. "$PSScriptRoot\pick-checks.ps1"
. "$PSScriptRoot\opened.ps1"
$picks = Get-CheckPicks $changed $tree
$bad = $false
if ($picks.Directory) {
  $wrong = @(Test-Directory "$tree\pegasus")
  if ($wrong) { $bad = $true; $wrong } else { 'directory.txt: ok' }
}
if ($picks.Worlds.Count) {
  . "$tree\pegasus\tools\testenv.ps1"   # the window stays away, and the person file is a scratch one
  $out = (New-Item -ItemType Directory -Force (Join-Path $env:TEMP "pegasus-world\$(Split-Path $tree -Leaf)")).FullName
}
foreach ($w in $picks.Worlds) {
  $name = $w -replace '^worlds/|\.ddd$' -replace '[\\/]', '-'
  $shot = "$out\$name.png"; $log = "$out\$name.log"
  Remove-Item -LiteralPath $shot -ErrorAction SilentlyContinue
  $sw = [Diagnostics.Stopwatch]::StartNew()
  $run = Start-Process $exe -ArgumentList @('--world', $w, '--shot', "`"$shot`"", '--no-audio') -WorkingDirectory "$tree\pegasus" -RedirectStandardOutput $log -RedirectStandardError "$log.err" -PassThru -WindowStyle Hidden
  $null = $run.Handle
  if (-not $run.WaitForExit(180000)) { Stop-Process -Id $run.Id -Force; $run.WaitForExit() }
  $seconds = $sw.Elapsed.TotalSeconds
  Get-Content -LiteralPath "$log.err" | Add-Content -LiteralPath $log
  $wrong = @(Test-Opened "$tree\pegasus\$w" $log $run.ExitCode)
  if (-not $wrong -and -not (Test-Path -LiteralPath $shot)) { $wrong = @('no picture was written') }
  '{0}: {1} in {2:N1}s  {3}' -f $w, $(if ($wrong) { 'BAD' } else { 'clean' }), $seconds, $(if (Test-Path -LiteralPath $shot) { $shot } else { $log })
  if ($wrong) { $bad = $true; $wrong | ForEach-Object { "  $_" } }
}
if ($bad) { Stop-World "world: nothing copied. If the world is right, the installed Pegasus may be too old for it: tools\update.ps1 brings it up to date." }
if (-not $picks.Worlds.Count) { 'world: no world to open' }
foreach ($p in $changed) {
  $from = "$tree\$p"; $to = "$Hub\$($p.Substring('pegasus/'.Length))"
  if (Test-Path -LiteralPath $from -PathType Leaf) {
    # (stored as a git object, so that the next run, and hub-refresh.ps1, know this copy is not the person's own edit)
    $null = Invoke-Git 'hash-object', '-w', "--path=$p", $from
    New-Item -ItemType Directory -Force (Split-Path $to) | Out-Null
    Copy-Item -LiteralPath $from $to -Force
    "copied $p"
  } elseif (Test-Path -LiteralPath $to) { Remove-Item -LiteralPath $to -Force; "removed $p" }
}
# after the copy, so that nobody waits for it to see the change
if ($picks.Worlds.Count) {
  $flicker = @(Find-Flicker @($picks.Worlds) $tree $base $Hub)
  if ($flicker) { $flicker; 'world: shown, but -Keep will refuse these' }
}
exit 0
