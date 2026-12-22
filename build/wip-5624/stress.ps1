$cut = 'C:\src\zz-lanes\5624\cut'
Remove-Item -Recurse -Force $cut -ErrorAction SilentlyContinue
$env:PEGASUS_BROWSER_FILE = 'C:\src\zz-lanes\5624\browser.txt'
python C:\src\pegasus3d-wt-5608\pegasus\tools\splitworld.py C:\src\pegasus3d-wt-5608\pegasus\worlds\island-things.ddd $cut island-things
Get-ChildItem $cut | Select-Object Name, Length
pwsh -NoProfile -File C:\src\pegasus3d-wt-5608\pegasus\tools\stress-test.ps1 -Condition slowed -Runs 3 -World "$cut\island-things.world" -Keep C:\src\zz-lanes\5624\stresskeep
