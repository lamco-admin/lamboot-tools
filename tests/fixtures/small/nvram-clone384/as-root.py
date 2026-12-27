"""Run lamboot-nvram's own main() as root with only the root check replaced.

The tests never use sudo: efibootmgr, lsblk and unshare are stubs on PATH that
record every call, and the lock file sits in the scratch directory. Usage:
as-root.py LOCKFILE ARGS...
"""
import os
import sys

import shutil

# The suite's power fence must be up before a tool runs as if root: see
# tests/support/power-fence.bash.
_fence = os.environ.get("LBT_POWER_FENCE_DIR", "")
_found = shutil.which("systemctl") or ""
if not _fence or (_found and os.path.realpath(_found).startswith(("/usr/", "/bin/", "/sbin/"))):
    sys.stderr.write("as-root.py: the power fence is not active; run this through the bats suite\n")
    sys.exit(98)

HERE = os.path.dirname(os.path.realpath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "..", "..", "..", "tools"))

from lamboot_nvram import cli  # noqa: E402

lock = sys.argv[1]
cli._is_root = lambda: True
cli.runlock.lock_path = lambda: lock
sys.exit(cli.main(sys.argv[2:]))
