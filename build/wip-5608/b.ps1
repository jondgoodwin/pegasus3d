Set-Location C:\src\pegasus3d-wt-5608
pwsh -NoProfile -File C:\src\factory\tools\loaded-run.ps1 -LrBuild -LrLane 5608 -LrCores 2 pwsh -NoProfile -Command "& sqlitesync/build-lib.ps1; & pegasus/build.ps1" *> C:\src\zz-lanes\5608\build.log
