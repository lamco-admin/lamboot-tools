"""The machine-wide run lock, shared with the shell tools.

The same file, the same holder line and the same flock as ``acquire_run_lock``
in ``lib/lamboot-toolkit-lib.sh``, so a Python changer (``lamboot-nvram``) and a
shell changer (repair, migrate) on one host can't overlap. Root uses
``/run/lamboot-tools.lock``; a non-root run (a test) uses ``LAMBOOT_LOCK_FILE``,
else ``$XDG_RUNTIME_DIR`` or ``$TMPDIR`` or ``/tmp``. A held lock is exit 8
(``EXIT_BUSY``), a lock that can't be opened is exit 7: not knowing never means
"go ahead".
"""
from __future__ import annotations

import fcntl
import os
from typing import Optional

ROOT_LOCK_FILE = "/run/lamboot-tools.lock"


class LockBusy(Exception):
    """Another run holds the lock; ``holder`` is its "pid N, who" line."""

    def __init__(self, holder: str) -> None:
        super().__init__(holder or "unknown")
        self.holder = holder or "unknown"


class LockUnavailable(Exception):
    """The lock file can't be opened; the caller exits 7."""


_held: "Optional[int]" = None


def lock_path() -> str:
    if os.geteuid() == 0:
        return ROOT_LOCK_FILE
    override = os.environ.get("LAMBOOT_LOCK_FILE")
    if override:
        return override
    base = os.environ.get("XDG_RUNTIME_DIR") or os.environ.get("TMPDIR") or "/tmp"
    return f"{base}/lamboot-tools.lock"


def acquire(who: str, *, dry_run: bool = False) -> None:
    """Take the lock for this process. A dry run changes nothing and takes none;
    a second call in one process is a no-op. The lock is released when the
    process exits (or by ``release``)."""
    global _held
    if dry_run or _held is not None:
        return
    path = lock_path()
    try:
        fd = os.open(path, os.O_RDWR | os.O_CREAT | os.O_APPEND, 0o600)
    except OSError as exc:
        raise LockUnavailable(f"cannot open the lock file {path}: {exc.strerror}") from exc
    try:
        fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        try:
            lines = os.read(fd, 200).decode("utf-8", "replace").splitlines()
            holder = lines[0] if lines else ""
        except OSError:
            holder = ""
        os.close(fd)
        raise LockBusy(holder)
    try:
        os.ftruncate(fd, 0)
        os.write(fd, f"pid {os.getpid()}, {who}\n".encode())
    except OSError:
        pass
    _held = fd


def release() -> None:
    global _held
    if _held is not None:
        os.close(_held)
        _held = None
