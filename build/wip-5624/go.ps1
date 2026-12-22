$v = (Get-Content C:\src\zz-lanes\5624\views.txt -Raw).Trim()
pwsh -NoProfile -File C:\src\zz-lanes\5624\multi.ps1 -Exe C:\src\pegasus3d-wt-5608\pegasus\build\release\pegasus.exe -World C:\src\pegasus3d-wt-5608\pegasus\worlds\island-things.ddd -Views $v *> C:\src\zz-lanes\5624\multi.log
