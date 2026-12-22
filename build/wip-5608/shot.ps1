param([Parameter(Position=0)][string]$World, [Parameter(Position=1)][string]$Out, [Parameter(Position=2)][string]$View, [Parameter(Position=3)][string]$Exe = 'C:\src\pegasus3d-wt-5577-master\pegasus\build\release\pegasus.exe')
. C:\src\pegasus3d-wt-5608\pegasus\tools\testenv.ps1
$env:PEGASUS_BROWSER_FILE = 'C:\src\zz-lanes\5608\browser.txt'
$a = @('--world', $World, '--shot', $Out)
if ($View) { $a += @('--shot-view', $View) }
$sw = [Diagnostics.Stopwatch]::StartNew()
$p = Start-Process -FilePath $Exe -ArgumentList $a -WorkingDirectory (Split-Path $Exe) -NoNewWindow -PassThru -RedirectStandardOutput "$Out.log" -RedirectStandardError "$Out.err"
$p.WaitForExit(240000) | Out-Null
if (-not $p.HasExited) { $p.Kill(); 'TIMEOUT' }
"exit $($p.ExitCode) in $($sw.Elapsed.TotalSeconds) s"
Get-Content "$Out.log" -Tail 12
