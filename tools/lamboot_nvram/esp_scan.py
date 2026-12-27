"""Read what every ESP on the host holds, for the ``dead-os`` check.

A mounted ESP is walked in place. An unmounted one is mounted read-only
(``ro,nosuid,nodev,noexec``) inside a private mount namespace, so the host's
mount table never changes and a crash can't leave it mounted. If any ESP can't
be read the whole scan is "not evaluated": "this vendor directory is on no ESP"
is only true when every ESP was looked at.
"""
from __future__ import annotations

import os
import re
import shutil
import subprocess
import tempfile
from typing import Optional

from . import programs
from .model import EspSet

ESP_PARTTYPE = "c12a7328-f81f-11d2-ba4b-00a0c93ec93b"
_PAIR = re.compile(r'(\w+)="((?:[^"\\]|\\.)*)"')
_HEX_ESCAPE = re.compile(r"\\x([0-9a-fA-F]{2})")

# Run inside the new mount namespace: $1 is the partition, $2 the mount point.
_LIST_SCRIPT = (
    'mount -o ro,nosuid,nodev,noexec -- "$1" "$2" || exit 3; '
    'find "$2" \\( -path "$2/EFI" -o -path "$2/EFI/*" \\) -printf "%P\\n"'
)


def _unescape(text: str) -> str:
    return _HEX_ESCAPE.sub(lambda m: chr(int(m.group(1), 16)), text)


def _walk_mounted(mountpoint: str) -> "set[str]":
    base = os.path.join(mountpoint, "EFI")
    seen = {"efi"}
    for dirpath, dirnames, filenames in os.walk(base, onerror=_raise):
        rel = os.path.relpath(dirpath, mountpoint).replace(os.sep, "/").lower()
        seen.add(rel)
        for n in dirnames + filenames:
            seen.add(f"{rel}/{n}".lower())
    return seen


def _raise(err: OSError) -> None:
    raise err


def _walk_unmounted(device: str) -> "set[str]":
    mnt = tempfile.mkdtemp(prefix="lamboot-nvram-esp.")
    try:
        r = subprocess.run(
            ["unshare", "--mount", "--propagation", "private", "--",
             "sh", "-c", _LIST_SCRIPT, "sh", device, mnt],
            capture_output=True, text=True, check=False)
        if r.returncode != 0:
            raise OSError(r.stderr.strip() or f"mount of {device} failed")
        return {ln.strip().lower() for ln in r.stdout.splitlines() if ln.strip()}
    finally:
        try:
            os.rmdir(mnt)
        except OSError:
            shutil.rmtree(mnt, ignore_errors=True)


def read_esps() -> "tuple[Optional[EspSet], str]":
    """(every ESP's contents, "") or (None, why it can't be known)."""
    try:
        r = subprocess.run(["lsblk", "-Pno", "NAME,PARTUUID,PARTTYPE,MOUNTPOINT"],
                           capture_output=True, text=True, check=False)
    except FileNotFoundError:
        return None, programs.missing_message("lsblk", "it finds the ESP partitions")
    if r.returncode != 0:
        return None, "lsblk failed"
    trees: "dict[str, set[str]]" = {}
    for line in r.stdout.splitlines():
        f = {k: _unescape(v) for k, v in _PAIR.findall(line)}
        if f.get("PARTTYPE", "").lower() != ESP_PARTTYPE or not f.get("PARTUUID"):
            continue
        try:
            if f.get("MOUNTPOINT"):
                tree = _walk_mounted(f["MOUNTPOINT"])
            else:
                if os.geteuid() != 0:
                    return None, f"reading the unmounted ESP /dev/{f.get('NAME', '?')} needs root"
                if programs.find("unshare") is None:
                    return None, programs.missing_message("unshare", "it mounts an unmounted ESP out of sight of the system, so those can't be read")
                tree = _walk_unmounted(f"/dev/{f['NAME']}")
        except OSError as exc:
            return None, f"the ESP /dev/{f.get('NAME', '?')} can't be read ({exc.strerror or exc})"
        trees[f["PARTUUID"].lower()] = tree
    if not trees:
        return None, "no ESP partition was found"
    return EspSet(trees), ""
