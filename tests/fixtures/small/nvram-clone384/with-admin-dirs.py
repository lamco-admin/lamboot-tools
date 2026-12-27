"""Run lamboot-nvram's main() with the sbin directories it searches replaced.

A test can't put a stub into the real /usr/sbin, so this stands in for it:
with-admin-dirs.py DIR[:DIR...] ARGS... runs the tool as it is, with DIR as the
only "sbin" directory. Everything else, including the PATH the caller set, is
the tool's own behavior.
"""
import os
import sys

HERE = os.path.dirname(os.path.realpath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "..", "..", "..", "tools"))

from lamboot_nvram import cli, programs  # noqa: E402

programs.ADMIN_DIRS = tuple(sys.argv[1].split(":"))
sys.exit(cli.main(sys.argv[2:]))
