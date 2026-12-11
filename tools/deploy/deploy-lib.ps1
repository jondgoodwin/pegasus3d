# The pure parts of deploy.ps1 (W423): no ssh, no clock, nothing written. tools\deploy\test-deploy.ps1 tests them.

# A commit name that is safe to put into a remote command: 7 to 40 hex digits and nothing else
function Test-DeployHash([string]$Hash) {
  return ($Hash -cmatch '^[0-9a-f]{7,40}$')
}

# The directory name a deploy tree gets on the box: the first 7 digits of the full hash
function Get-TreeName([string]$FullHash) {
  if (-not (Test-DeployHash $FullHash)) { throw "not a hash: $FullHash" }
  return $FullHash.Substring(0, 7)
}

# Which deploy trees to delete. $Trees: objects with Name and Time (newest has the largest Time). The newest $Keep stay, and so
# does every name in $Protect (the tree 'current' points at, the one it replaced, the one being built): returns the names to delete.
function Get-PruneList($Trees, [int]$Keep, [string[]]$Protect) {
  $sorted = @($Trees | Sort-Object { [double]$_.Time } -Descending)
  $out = @()
  for ($i = 0; $i -lt $sorted.Count; $i++) {
    if ($i -lt $Keep) { continue }
    if ($Protect -contains $sorted[$i].Name) { continue } # CHECK:protect
    $out += $sorted[$i].Name
  }
  return $out
}

# Paths (as 'git archive' lists them, with forward slashes) that must never travel to the box: the server key directory and its keys,
# the account service's database, the SMTP env file, the worlds' stores. tools/deploy/env/*.env are the flags only, and are allowed.
function Find-SecretFiles([string[]]$Paths) {
  $hits = @()
  foreach ($p in $Paths) {
    $q = $p.Trim().Replace('\', '/')
    if ($q -match '^tools/deploy/env/[^/]+\.env$') { continue }
    $leaf = ($q -split '/')[-1]
    if ($q -match '(^|/)serverkey/' -or $q -match '(^|/)(keys|secrets)/' -or $leaf -match '\.(key|sec|pem)$' -or
        $leaf -match '^id_(rsa|ed25519|ecdsa)' -or $leaf -match '\.env$' -or ($leaf -match 'smtp' -and $leaf -notmatch '\.(py|cone|ps1|md|sh)$') -or
        $leaf -match '^accounts\.db' -or $leaf -match '\.store(-wal|-shm)?$') { $hits += $q }
  }
  return $hits
}

# Text of a unit as 'systemctl cat' prints it, or of the repo's file, made comparable: line ends, the '# /etc/...' first line, trailing space
function ConvertTo-UnitText([string]$Text) {
  $lines = @(($Text -replace "`r", '') -split "`n" | ForEach-Object { $_.TrimEnd() })
  if ($lines.Count -gt 0 -and $lines[0] -match '^# /etc/') { $lines = @($lines | Select-Object -Skip 1) }
  while ($lines.Count -gt 0 -and $lines[-1] -eq '') { $lines = @($lines | Select-Object -First ($lines.Count - 1)) }
  return ($lines -join "`n")
}

# The lines that differ between what is on the box and what the repo has: '- ' for the box's, '+ ' for the repo's. Empty when equal.
function Get-UnitDiff([string]$OnBox, [string]$InRepo) {
  $a = @((ConvertTo-UnitText $OnBox) -split "`n")
  $b = @((ConvertTo-UnitText $InRepo) -split "`n")
  # a longest-common-subsequence diff, in order (the files are a few dozen lines)
  $n = $a.Count; $m = $b.Count
  $t = New-Object 'int[,]' ($n + 1), ($m + 1)
  for ($i = $n - 1; $i -ge 0; $i--) {
    for ($j = $m - 1; $j -ge 0; $j--) {
      if ($a[$i] -ceq $b[$j]) { $t[$i, $j] = $t[($i + 1), ($j + 1)] + 1 }
      else { $t[$i, $j] = [Math]::Max($t[($i + 1), $j], $t[$i, ($j + 1)]) }
    }
  }
  $out = @(); $i = 0; $j = 0
  while ($i -lt $n -or $j -lt $m) {
    if ($i -lt $n -and $j -lt $m -and $a[$i] -ceq $b[$j]) { $i++; $j++ }
    elseif ($i -lt $n -and ($j -ge $m -or $t[($i + 1), $j] -ge $t[$i, ($j + 1)])) { $out += "- $($a[$i])"; $i++ }
    else { $out += "+ $($b[$j])"; $j++ }
  }
  return $out
}

# Which units a -What list restarts, in the order they restart (one at a time)
function Get-UnitsFor([string[]]$What) {
  $map = [ordered]@{ server = @('pegasus-world-hubserver', 'pegasus-world-chess'); accounts = @('pegasus-accounts'); worlds = @() }
  $out = @()
  foreach ($w in $What) {
    if (-not $map.Contains($w)) { throw "-What: '$w' is not one of server, accounts, worlds" }
    $out += $map[$w]
  }
  return $out
}
