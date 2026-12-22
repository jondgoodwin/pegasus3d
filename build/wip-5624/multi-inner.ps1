param([string]$Exe, [string]$World, [string]$Dir, [string]$ViewList)
. C:\src\pegasus3d-wt-5608\pegasus\tools\testenv.ps1
$env:PEGASUS_BROWSER_FILE = 'C:\src\zz-lanes\5624\browser.txt'
$first = $true
foreach ($v in ($ViewList -split ';')) {
  $n, $view = $v -split '=', 2
  $c = $view -split ','
  $view = (($c[0..5] | ForEach-Object { [int][math]::Round([double]::Parse($_, [Globalization.CultureInfo]::InvariantCulture) * 100) }) + @($c[6])) -join ','
  $out = "$Dir\$n.bmp"
  $sw = [Diagnostics.Stopwatch]::StartNew()
  $p = Start-Process -FilePath $Exe -ArgumentList @('--world', $World, '--shot', $out, '--shot-view', $view) -WorkingDirectory (Split-Path $Exe) -NoNewWindow -PassThru -RedirectStandardOutput "$out.log" -RedirectStandardError "$out.err"
  $p.WaitForExit(240000) | Out-Null
  if (-not $p.HasExited) { $p.Kill(); "$n TIMEOUT" }
  "$n exit $($p.ExitCode) in $([int]$sw.Elapsed.TotalSeconds) s"
  if ($first) { Get-Content "$out.log" | Select-String 'problem|dropped|ddd:' | ForEach-Object { $_.Line.Substring(0, [Math]::Min(400, $_.Line.Length)) } | Select-Object -First 25; $first = $false }
}
