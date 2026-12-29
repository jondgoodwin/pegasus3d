# Is a file in the installed copy (the hub) the person's own? A world changed in Pegasus is saved only there, so content that was never
# in the repository is theirs, and is left alone. Dot-sourced by hub-refresh.ps1 and tools\world.ps1.
function Test-HubEdited([string]$Repo, [string]$Rel, [string]$File) {
  $blob = git -C $Repo hash-object "--path=pegasus/$($Rel -replace '\\', '/')" $File
  git -C $Repo cat-file -e "$blob" 2>$null
  $LASTEXITCODE -ne 0
}
