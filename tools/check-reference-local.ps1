# W189: the comparison-only reference loader stays local. Only Render (renderactor.cone), the loader itself, its check and the
# command line (pegasus.cone) may name it: no source of Sim, Player, the Loader, the world reader, the network code or the
# server does, so a reference mesh cannot be in a snapshot, a message, a cache or a world image. Exit 0 if so.
$root = Split-Path -Parent $PSScriptRoot
$allowed = @('pegasus\src\referencestl.cone', 'pegasus\src\referencecheck.cone', 'pegasus\src\renderactor.cone', 'pegasus\src\pegasus.cone')
$names = 'ReferenceSpec|referenceMesh|refSpec|reference-stl|parseDecimals'
$bad = @()
Get-ChildItem -Path $root -Recurse -Filter *.cone -File |
  Where-Object { $_.FullName -notmatch '\\(build|congo-home)\\' } |
  ForEach-Object {
    $rel = $_.FullName.Substring($root.Length + 1)
    if ($allowed -notcontains $rel -and (Select-String -Path $_.FullName -Pattern $names -Quiet)) { $bad += $rel }
  }
if ($bad.Count -gt 0) { Write-Host "check reference stays local: FAILED, named in: $($bad -join ', ')"; exit 1 }
Write-Host "check reference stays local: ok (named only in $($allowed.Count) files of Render, the loader and the command line)"
exit 0
