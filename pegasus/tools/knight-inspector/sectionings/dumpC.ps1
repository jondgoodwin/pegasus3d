$env:PEGASUS_DUMP_POLY = "C:\src\zz-w273\bundleC"
. "$PSScriptRoot\..\..\..\..\tools\coneenv.ps1"
Set-Location C:\src\pegasus3d-wt-w261\pegasus
$sw = [Diagnostics.Stopwatch]::StartNew()
$p = Start-Process -FilePath build\release\pegasus.exe -ArgumentList '--steps','300','--world','C:\src\zz-w273\stagesC.ddd' -PassThru -NoNewWindow -RedirectStandardOutput C:\src\zz-w273\dumpC.log
$p.PriorityClass = 'BelowNormal'
$p.WaitForExit()
"elapsed s: " + $sw.Elapsed.TotalSeconds | Out-File C:\src\zz-w273\dumpC.time
