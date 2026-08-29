#!/usr/bin/env python3
"""Run a command with stdout on a real pty, so `[[ -t 1 ]]` is true.

Colour handling and other terminal-only branches are invisible to tests that
capture output through a pipe -- that is how a `$NO_COLOR` unset-variable crash
shipped once. Prints what the command wrote; exits with its status.
"""
import os, pty, select, sys

def main(argv):
    if not argv:
        print("usage: pty.py <command> [args...]", file=sys.stderr)
        return 2
    pid, fd = pty.fork()
    if pid == 0:
        os.execvp(argv[0], argv)          # child: stdout/stderr are the pty
        os._exit(127)
    out = bytearray()
    while True:
        try:
            r, _, _ = select.select([fd], [], [], 10)
        except OSError:
            break
        if not r:
            break
        try:
            chunk = os.read(fd, 4096)
        except OSError:
            break
        if not chunk:
            break
        out += chunk
    os.close(fd)
    status = os.waitpid(pid, 0)[1]
    sys.stdout.write(out.decode("utf-8", "replace"))
    return os.waitstatus_to_exitcode(status) if hasattr(os, "waitstatus_to_exitcode") else (status >> 8)

if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
