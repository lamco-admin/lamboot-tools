"""Run a command with a pseudo-terminal as its standard input.

Usage: with-terminal.py ANSWER COMMAND ARGS...

ANSWER is one line typed at the terminal (a newline is added), or the word
EOF for a person who types nothing and presses Ctrl-D: the terminal then ends
the read at once instead of waiting, which keeps the test free of timing. (A
closed master isn't used for this: the slave then stops being a terminal.) The
command's stdout and stderr stay on the caller's pipes. Exit status is the
command's.
"""
import os
import pty
import subprocess
import sys

answer, command = sys.argv[1], sys.argv[2:]
master, slave = pty.openpty()
child = subprocess.Popen(command, stdin=slave)
os.close(slave)
os.write(master, b"\x04" if answer == "EOF" else (answer + "\n").encode())
status = child.wait()
os.close(master)
sys.exit(status)
