"""Finding the programs lamboot-nvram runs, and saying what to install.

The shell tools append the sbin directories to PATH (``ensure_admin_path`` in
lib/lamboot-toolkit-lib.sh) because a normal user's PATH lacks them on Debian
and efibootmgr, blkid and sgdisk live there. This does the same, in the same
directories and the same order, so ``lamboot-nvram inventory`` as a normal
user finds /usr/sbin/efibootmgr instead of saying it isn't installed.
"""
from __future__ import annotations

import os
import shutil
from typing import Optional

# Appended, so a directory the caller put first still wins.
ADMIN_DIRS = ("/usr/local/sbin", "/usr/sbin", "/sbin")

FAMILIES = ("apt", "dnf", "zypper", "pacman")

# program -> package per family. A program that no table row names is
# reported without a package, which is honest.
_PACKAGES = {
    "efibootmgr": {"apt": "efibootmgr", "dnf": "efibootmgr", "zypper": "efibootmgr", "pacman": "efibootmgr"},
    "lsblk": {"apt": "util-linux", "dnf": "util-linux", "zypper": "util-linux", "pacman": "util-linux"},
    "findmnt": {"apt": "util-linux", "dnf": "util-linux", "zypper": "util-linux", "pacman": "util-linux"},
    "blkid": {"apt": "util-linux", "dnf": "util-linux", "zypper": "util-linux", "pacman": "util-linux"},
    "unshare": {"apt": "util-linux", "dnf": "util-linux", "zypper": "util-linux", "pacman": "util-linux"},
    "fsck.fat": {"apt": "dosfstools", "dnf": "dosfstools", "zypper": "dosfstools", "pacman": "dosfstools"},
    "mount": {"apt": "mount", "dnf": "util-linux", "zypper": "util-linux", "pacman": "util-linux"},
    "find": {"apt": "findutils", "dnf": "findutils", "zypper": "findutils", "pacman": "findutils"},
    "virt-fw-vars": {"apt": "python3-virt-firmware", "dnf": "python3-virt-firmware",
                     "zypper": "python3-virt-firmware", "pacman": "python-virt-firmware"},
    "mokutil": {"apt": "mokutil", "dnf": "mokutil", "zypper": "mokutil", "pacman": "mokutil"},
    "sgdisk": {"apt": "gdisk", "dnf": "gdisk", "zypper": "gptfdisk", "pacman": "gptfdisk"},
    "age": {"apt": "age", "dnf": "age", "zypper": "age", "pacman": "age"},
    "gpg": {"apt": "gpg", "dnf": "gnupg2", "zypper": "gpg2", "pacman": "gnupg"},
}

_INSTALL = {
    "apt": "sudo apt install {p}",
    "dnf": "sudo dnf install {p}",
    "zypper": "sudo zypper install {p}",
    "pacman": "sudo pacman -S {p}",
}

_FAMILY_NAMES = {"apt": "Debian and Ubuntu", "dnf": "Fedora and RHEL", "zypper": "openSUSE", "pacman": "Arch"}


def ensure_admin_path(dirs: "Optional[tuple[str, ...]]" = None) -> None:
    """Append each existing sbin directory that isn't on PATH yet."""
    parts = [p for p in os.environ.get("PATH", "").split(":") if p]
    for d in (ADMIN_DIRS if dirs is None else dirs):
        if os.path.isdir(d) and d not in parts:
            parts.append(d)
    os.environ["PATH"] = ":".join(parts)


def find(name: str) -> "Optional[str]":
    return shutil.which(name)


def family(os_release: "Optional[str]" = None) -> "Optional[str]":
    """apt, dnf, zypper or pacman for the host, or None when it isn't one of
    them. Reads /etc/os-release (ID, then ID_LIKE) the way the shell library
    does."""
    if os_release is None:
        try:
            with open("/etc/os-release", encoding="utf-8", errors="replace") as fh:
                os_release = fh.read()
        except OSError:
            return None
    ids: "list[str]" = []
    for line in os_release.splitlines():
        key, _, value = line.partition("=")
        if key in ("ID", "ID_LIKE"):
            ids += value.strip().strip('"').lower().split()
    for one in ids:
        if one in ("debian", "ubuntu", "linuxmint", "raspbian", "pop", "kali"):
            return "apt"
        if one in ("fedora", "rhel", "centos", "rocky", "almalinux", "ol", "amzn"):
            return "dnf"
        if one.startswith("opensuse") or one in ("sles", "sled", "suse"):
            return "zypper"
        if one in ("arch", "manjaro", "endeavouros", "cachyos"):
            return "pacman"
    return None


def install_hint(name: str, os_release: "Optional[str]" = None) -> str:
    """How to get ``name``: the host family's command when the family is known,
    else one command per family."""
    row = _PACKAGES.get(name)
    if row is None:
        return f"install the package that provides {name}"
    fam = family(os_release)
    if fam is not None:
        return f"install it with: {_INSTALL[fam].format(p=row[fam])}"
    return "install it with one of: " + "; ".join(
        f"{_INSTALL[f].format(p=row[f])} ({_FAMILY_NAMES[f]})" for f in FAMILIES)


def missing_message(name: str, why: str = "") -> str:
    """The sentence for a program that isn't installed: its name, what it's
    for, and the package per family."""
    return f"{name} isn't installed{f' ({why})' if why else ''}; {install_hint(name)}"
