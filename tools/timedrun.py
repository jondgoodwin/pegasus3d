"""Runs a program with a time limit: a run that does not finish is killed with its child processes and reported, not waited for.

    code, out, why = timedrun.run(cmd, timeout, cwd=..., env=...)

code is the exit code, or -1 if the run was killed at the limit; out is its standard output (bytes); why is "" for a run
that finished, otherwise "killed after N s: it did not exit" (the tools print it as the FAIL's reason). The limit is a
limit on a hang (a window that never reaches its exit frame), so it is generous: it is not a speed check.
"""
import subprocess


def run(cmd, timeout, cwd=None, env=None, stderr=subprocess.DEVNULL):
    proc = subprocess.Popen(cmd, cwd=cwd, env=env, stdout=subprocess.PIPE, stderr=stderr)
    try:
        out, _ = proc.communicate(timeout=timeout)
        return proc.returncode, out, ""
    except subprocess.TimeoutExpired:
        # the whole tree: a window program has helper processes that would keep the output pipe open
        subprocess.run(["taskkill", "/F", "/T", "/PID", str(proc.pid)], capture_output=True)
        try:
            out, _ = proc.communicate(timeout=10)
        except subprocess.TimeoutExpired:
            out = b""
        return -1, out or b"", f"killed after {timeout} s: it did not exit"
