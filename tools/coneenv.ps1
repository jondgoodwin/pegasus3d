# Which Cone tree Pegasus's scripts use, and where its compiler, standard library, OpenSSL and SDL are: decided here only.
# Dot-sourced by the build and package-test scripts, tools\merge-checks.ps1, pegasus\tools\testenv.ps1 (so by the test scripts)
# and the few other scripts that run the built programs.
# The Cone tree is CONE_ROOT when set (set it before running a script to use another tree); else the official version the
# repository's cone-toolchain.toml names (cone = "<40-digit commit>"), in C:\src\cone-official\<its first 9 digits>, where a
# version that is missing or unfinished (no version.json) is an error; else, with no such file, C:\src\cone.
# Leaves $snap (the Cone tree) for the caller; sets CONGO_HOME (where congo finds the conescript package, by its config.toml),
# CONEC, CONESTD and CONE_DEPS, and adds SDL and OpenSSL to LIB and PATH once, however often it is loaded.
$snap = & {
  if ($env:CONE_ROOT) { return $env:CONE_ROOT }
  $file = [IO.Path]::GetFullPath("$PSScriptRoot\..\cone-toolchain.toml")
  if (-not (Test-Path $file)) { return 'C:\src\cone' }
  # the one place that turns the value of cone into a version folder
  $value = if ((Get-Content -Raw $file) -cmatch '(?m)^[ \t]*cone[ \t]*=[ \t]*["'']?([^"''#\r\n]*)') { $Matches[1].Trim() } else { '' }
  if ($value -notmatch '^[0-9a-f]{40}$') { throw "${file}: cone = `"$value`" is not a 40-digit commit" }
  $dir = "C:\src\cone-official\$($value.Substring(0, 9))"
  if (-not (Test-Path "$dir\version.json")) { throw "${file}: Cone $value is not installed: $dir is missing or has no version.json" }
  $dir
}
$env:CONGO_HOME = "$PSScriptRoot\congo-home"
$env:CONEC = "$snap\build\x64-release\conec.exe"
$env:CONESTD = "$snap\build\x64-release\conestd.lib"
$env:CONE_DEPS = "$snap\deps"
& {   # (a scope of its own: nothing but $snap is left in the caller's)
  foreach ($name in 'LIB', 'PATH') {
    foreach ($dir in 'C:\libs\SDL3-3.4.16\lib\x64', "$snap\deps\openssl") {
      $now = [Environment]::GetEnvironmentVariable($name)
      if (($now -split ';') -notcontains $dir) { [Environment]::SetEnvironmentVariable($name, $(if ($now) { "$now;$dir" } else { $dir })) }
    }
  }
}
