. C:\src\pegasus3d-wt-5608\pegasus\tools\testenv.ps1
$exe = 'C:\src\pegasus3d\browser\build\release\browser.exe'
$p = Start-Process -FilePath $exe -ArgumentList @('--gallery','C:\src\zz-lanes\5624\old.shots.toml','--shots','C:\src\zz-island-things\old') -WorkingDirectory (Split-Path $exe) -NoNewWindow -PassThru -RedirectStandardOutput 'C:\src\zz-lanes\5624\old.out' -RedirectStandardError 'C:\src\zz-lanes\5624\old.err'
$p.WaitForExit(400000) | Out-Null
if (-not $p.HasExited) { $p.Kill(); 'TIMEOUT' }
"exit $($p.ExitCode)"
