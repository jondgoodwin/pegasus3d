# Tests of the pure parts of deploy.ps1 (W423): hash checks, the keep-3 prune list, secret files in an archive, the unit diff.
# usage: test-deploy.ps1 [-Lib path]   (the mutant script runs it against a changed copy of deploy-lib.ps1). Exit 0 if all pass.
param([string]$Lib = "$PSScriptRoot\deploy-lib.ps1")
. $Lib
$script:fails = @()
function Check([string]$name, [bool]$ok) { if ($ok) { Write-Host "ok   $name" } else { Write-Host "FAIL $name"; $script:fails += $name } }
function T([int]$n, [string]$name) { [pscustomobject]@{ Name = $name; Time = $n } }

# hashes
Check 'hash: 7 hex ok' (Test-DeployHash '4747491')
Check 'hash: full ok' (Test-DeployHash ('a' * 40))
Check 'hash: too short' (-not (Test-DeployHash 'abc12'))
Check 'hash: not hex' (-not (Test-DeployHash '47474g1'))
Check 'hash: shell text refused' (-not (Test-DeployHash '4747491; rm -rf ~'))
Check 'hash: uppercase refused' (-not (Test-DeployHash 'ABCDEF1'))
Check 'tree name: first 7' ((Get-TreeName ('1234567' + 'abcdef0123456789abcdef0123456789a')) -eq '1234567')

# pruning: keep the newest 3, never the protected ones
$trees = @((T 10 'aaaaaaa'), (T 20 'bbbbbbb'), (T 30 'ccccccc'), (T 40 'ddddddd'), (T 50 'eeeeeee'))
$p = @(Get-PruneList $trees 3 @())
Check 'prune: the two oldest go' (($p -join ',') -eq 'bbbbbbb,aaaaaaa' -or ($p -join ',') -eq 'aaaaaaa,bbbbbbb')
Check 'prune: three or fewer: nothing' (@(Get-PruneList $trees[0..2] 3 @()).Count -eq 0)
$p = @(Get-PruneList $trees 3 @('aaaaaaa'))   # the current tree is the OLDEST
Check 'prune: the current tree is kept though oldest' ($p -notcontains 'aaaaaaa')
Check 'prune: the other old tree still goes' ($p -contains 'bbbbbbb')
$p = @(Get-PruneList $trees 3 @('bbbbbbb', 'aaaaaaa'))
Check 'prune: both protected: nothing goes' ($p.Count -eq 0)
$u = @(Get-PruneList @((T 50 'eeeeeee'), (T 10 'aaaaaaa'), (T 40 'ddddddd'), (T 30 'ccccccc'), (T 20 'bbbbbbb')) 3 @()) | Sort-Object
Check 'prune: unsorted input' (($u -join ',') -eq 'aaaaaaa,bbbbbbb')

# secret files
$ok = @('pegasusserver/src/serverkey.cone', 'accountservice/src/main.cone', 'tools/deploy/env/accounts.env', 'tools/deploy/units/pegasus-accounts.service',
        'guidebrowser/worlds/board.ddd', 'accounts/src/accounts.cone', 'mailsend/src/mailsend.cone')
Check 'secrets: ordinary sources pass' (@(Find-SecretFiles $ok).Count -eq 0)
Check 'secrets: a source file named for smtp passes (W396 fake-smtp.py)' (@(Find-SecretFiles @('accountservice/tools/fake-smtp.py')).Count -eq 0)
foreach ($s in @('pegasusserver/serverkey/serverkey.key', 'x/live/keys/a', 'secrets/pegasus-smtp.env', 'a/b.pem', 'accounts.db', 'x/accounts.db-wal', 'hub.store', 'hub.store-wal', 'a/server.sec', 'env/other.env', 'tools/deploy/env/sub/x.env', 'home/id_ed25519_azure', 'a/smtp-settings.txt')) {
  Check "secrets: refuses $s" (@(Find-SecretFiles @($s)).Count -eq 1)
}
Check 'secrets: reports every hit' (@(Find-SecretFiles @('a.key', 'ok.cone', 'b.sec')).Count -eq 2)
# the real repo at HEAD must itself pass, and the deploy folder's own files
$repo = [IO.Path]::GetFullPath("$PSScriptRoot\..\..")
$tracked = @(& git -C $repo ls-tree -r --name-only HEAD)
Check 'secrets: this repo at HEAD has none' (@(Find-SecretFiles $tracked).Count -eq 0)

# the unit diff
$unit = Get-Content -Raw "$PSScriptRoot\units\pegasus-accounts.service"
$boxCat = "# /etc/systemd/system/pegasus-accounts.service`r`n" + ($unit -replace "`n", "`r`n") + "`r`n"
Check 'diff: the same text, after the # /etc line and CRLF, is no diff' (@(Get-UnitDiff $boxCat $unit).Count -eq 0)
$d = @(Get-UnitDiff ($unit -replace 'MemoryMax=768M', 'MemoryMax=512M') $unit)
Check 'diff: one changed line shows as - and +' ($d.Count -eq 2 -and ($d -contains '- MemoryMax=512M') -and ($d -contains '+ MemoryMax=768M'))
Check 'diff: a missing file is all +' (@(Get-UnitDiff '' $unit | Where-Object { $_ -like '+ *' }).Count -ge 20)
Check 'diff: env one-liner' (@(Get-UnitDiff "PEGASUS_FLAGS=--dev-names`n" "PEGASUS_FLAGS=--dev-names --allow-guests`n").Count -eq 2)

# which units a -What restarts
Check 'units: server = hub then chess' ((Get-UnitsFor @('server')) -join ',' -eq 'pegasus-world-hubserver,pegasus-world-chess')
Check 'units: worlds restarts none' (@(Get-UnitsFor @('worlds')).Count -eq 0)
Check 'units: unknown refused' ($(try { Get-UnitsFor @('island'); $false } catch { $true }))

# the repo's unit files carry no secret and keep the keys on the box
foreach ($f in Get-ChildItem "$PSScriptRoot\units\*.service") {
  $t = Get-Content -Raw $f.FullName
  Check "unit $($f.Name): EnvironmentFile and current/bin" ($t -match 'EnvironmentFile=/etc/pegasus/' -and $t -match '/pegasus/current/bin/')
}
Check 'env: accounts has the approved-only line commented, with a placeholder' ((Get-Content -Raw "$PSScriptRoot\env\accounts.env") -match '(?m)^# ACCOUNT_FLAGS=--approved-only --owner OWNER_EMAIL_HERE( --first-party \S+)?\r?$')
Check 'env: no @ address in any env file' (@(Get-ChildItem "$PSScriptRoot\env\*.env" | Where-Object { (Get-Content -Raw $_.FullName) -match '[\w.]+@[\w.]+' }).Count -eq 0)

if ($script:fails.Count -gt 0) { Write-Host "`n$($script:fails.Count) FAILED"; exit 1 }
Write-Host "`nall passed"; exit 0
