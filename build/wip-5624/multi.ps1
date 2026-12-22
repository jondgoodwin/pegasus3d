# usage: multi.ps1 -Exe <exe> -Views 'name=view;name2=view2'   (runs through loaded-run once)
param([string]$Exe = 'C:\src\pegasus3d-wt-5608\pegasus\build\release\pegasus.exe', [string]$Views, [string]$World = 'C:\src\pegasus3d-wt-5608\pegasus\worlds\island-things.ddd', [string]$Dir = 'C:\src\zz-island-things')
pwsh -NoProfile -File C:\src\factory\tools\loaded-run.ps1 -LrBuild -LrLane 5624 -LrCores 2 pwsh -NoProfile -File C:\src\zz-lanes\5624\multi-inner.ps1 $Exe $World $Dir $Views
