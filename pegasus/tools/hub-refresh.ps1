# Refresh C:\src\pegasus-hub\ (W233), the fixed place of pegasus.exe that Quest Link's "Pegasus" entry starts: Link keeps one
# manifest per executable path, with the first command line it saw. Called by tools\update.ps1, which installs the servers with it.
# Only two folders' builds go there: -Root must be a repository's own checkout (its .git is a folder; a worktree's is a file) or
# update.ps1 -Commit's standing work tree, C:\src\pegasus3d-publish, and the real hub folder is written only from
# C:\src\pegasus3d or that one. -Hub and -OpenXR are for testing it elsewhere.
# worldlint.exe goes with them when it has been built: it is run from there, and the world checks look for it there.
param([Parameter(Mandatory = $true)][string]$Root, [string]$Hub = 'C:\src\pegasus-hub', [string]$OpenXR = 'C:\src\openxr\openxr_loader_windows-1.1.65\x64\bin\openxr_loader.dll')
$ErrorActionPreference = 'Stop'
$Root = [IO.Path]::GetFullPath($Root).TrimEnd('\')
$Hub = [IO.Path]::GetFullPath($Hub).TrimEnd('\')
$standing = $Root -eq 'C:\src\pegasus3d-publish'
if (-not $standing -and -not (Test-Path (Join-Path $Root '.git') -PathType Container)) { Write-Output "hub: $Root is not a main checkout; $Hub is left as it is"; exit 0 }
if ($Hub -eq 'C:\src\pegasus-hub' -and -not $standing -and $Root -ne 'C:\src\pegasus3d') { Write-Output "hub: only C:\src\pegasus3d and C:\src\pegasus3d-publish write $Hub (this is $Root)"; exit 0 }
$release = Join-Path $Root 'pegasus\build\release'
$files = @(Join-Path $release 'pegasus.exe') + @(Get-ChildItem $release -Filter *.dll | ForEach-Object FullName)
if (Test-Path $OpenXR) { $files += $OpenXR } else { Write-Output "hub: no $OpenXR (a launch file's path line must then find it)" }
$linter = Join-Path $Root 'worldlint\build\release\worldlint.exe'
if (Test-Path $linter) { $files += $linter }
New-Item -ItemType Directory -Force $Hub | Out-Null
# A running program can't be overwritten but can be moved: the open Pegasus carries on from old-in-use, and the next start is the new one
$aside = (New-Item -ItemType Directory -Force (Join-Path $Hub 'old-in-use')).FullName
Get-ChildItem $aside -File | Remove-Item -Force -ErrorAction SilentlyContinue      # one still running stays
try {
  foreach ($f in $files) {
    $to = Join-Path $Hub (Split-Path $f -Leaf)
    if (Test-Path $to) {
      if ((Get-FileHash $to).Hash -eq (Get-FileHash $f).Hash) { continue }
      Move-Item $to (Join-Path $aside "$(Get-Date -Format yyyyMMdd-HHmmss)-$(Split-Path $f -Leaf)")
    }
    Copy-Item $f $to
  }
} catch { Write-Output "hub: NOT refreshed: $($_.Exception.Message)"; exit 1 }
# W465: the executable finds its input table at <its folder>\data (inputTablePath), so the hub carries a copy
$table = Join-Path $Root 'pegasus\data\input-bindings.map'
if (Test-Path $table) {
  New-Item -ItemType Directory -Force (Join-Path $Hub 'data') | Out-Null
  try { Copy-Item $table (Join-Path $Hub 'data') -Force } catch { Write-Output "hub: input table NOT copied: $($_.Exception.Message)"; exit 1 }
}
# The web3d mark in the menu's header (picture.cone webIconPath): the same data folder
$mark = Join-Path $Root 'pegasus\data\web3dmark.png'
if (-not (Test-Path $mark)) { Write-Output "hub: no $mark : the menu would have no mark"; exit 1 }
New-Item -ItemType Directory -Force (Join-Path $Hub 'data') | Out-Null
try { Copy-Item $mark (Join-Path $Hub 'data') -Force } catch { Write-Output "hub: the mark NOT copied: $($_.Exception.Message)"; exit 1 }
# The menus' and panels' letters (surface.cone loadFace: a fonts folder beside the executable). Without them the headset shows no menu and
# no list of worlds (14 Dec: the real headset run said "xrpanel: Inter could not be read")
$fonts = Join-Path $Root 'pegasus\fonts'
if (-not (Test-Path $fonts)) { Write-Output "hub: no $fonts : the headset would have no menus"; exit 1 }
New-Item -ItemType Directory -Force (Join-Path $Hub 'fonts') | Out-Null
try { Copy-Item (Join-Path $fonts '*') (Join-Path $Hub 'fonts') -Force } catch { Write-Output "hub: fonts NOT copied: $($_.Exception.Message)"; exit 1 }
Write-Output "hub: $Hub refreshed ($($files.Count) files)"
# W468: Find a world's list (worlds\directory.txt) and the worlds it names are found beside the executable, so the hub carries them too.
# W653: and the marketplace beside them, which worlds import as ../../marketplace/... Added and overwritten, never deleted: the hub holds
# worlds that master hasn't. A file changed in Pegasus (hub-edited.ps1) is left as it is, and named.
$kept = @()
. (Join-Path $PSScriptRoot 'hub-edited.ps1')
foreach ($name in 'worlds', 'marketplace') {
  $from = Join-Path $Root "pegasus\$name"
  if (-not (Test-Path $from)) { continue }
  foreach ($f in Get-ChildItem $from -Recurse -File) {
    $rel = "$name$($f.FullName.Substring($from.Length))"
    $to = Join-Path $Hub $rel
    if (Test-Path $to) {
      if ((Get-FileHash $to).Hash -eq (Get-FileHash $f.FullName).Hash) { continue }
      if (Test-HubEdited $Root $rel $to) { $kept += $rel; continue }
    }
    New-Item -ItemType Directory -Force (Split-Path $to) | Out-Null
    try { Copy-Item $f.FullName $to -Force } catch { Write-Output "hub: $rel NOT copied: $($_.Exception.Message)"; exit 1 }
  }
}
if ($kept) { Write-Output "hub: kept, because they were changed in $Hub and that change isn't in the repository:"; $kept | ForEach-Object { Write-Output "  $_" } }
exit 0
