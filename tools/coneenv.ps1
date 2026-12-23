# Which Cone tree Pegasus's scripts use, and where its compiler, standard library, OpenSSL and SDL are: decided here only.
# Dot-sourced by the build and package-test scripts, tools\merge-checks.ps1, pegasus\tools\testenv.ps1 (so by the test scripts)
# and the few other scripts that run the built programs. To use another Cone tree, set CONE_ROOT before running a script.
# Leaves $snap (the Cone tree) for the caller; sets CONGO_HOME (where congo finds the conescript package, by its config.toml),
# CONEC, CONESTD and CONE_DEPS, and adds SDL and OpenSSL to LIB and PATH once, however often it is loaded.
$snap = if ($env:CONE_ROOT) { $env:CONE_ROOT } else { 'C:\src\cone' }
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
