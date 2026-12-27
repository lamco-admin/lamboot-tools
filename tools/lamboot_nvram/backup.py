"""The pre-change backup of the NVRAM listing, in the library's directory layout.

Without ``--backup-dir`` the backup is made by ``lamboot_toolkit.backup``, the
twin of ``backup_before_mutation``, so it sits in the shared root as
``lamboot-nvram-<run id>`` and verifies and lists like every other tool's.
``--backup-dir DIR`` keeps the meaning it had in released 0.9.2: DIR is the one
exact directory the listing goes into (and that ``restore`` reads), where the
library's option names a root that holds run directories. That form is written
here, in the same layout, because the library has no exact-directory mode.
A backup that can't be written and re-read ends the run with exit 4 before
anything changes.
"""
from __future__ import annotations

import datetime as _dt
import hashlib
import json
import os
import pathlib
import re
import shutil
import socket
import stat
from typing import Optional

from lamboot_toolkit import backup as _toolkit_backup
from lamboot_toolkit.backup import BackupFailed, new_run_id

NVRAM_LISTING = "nvram-efibootmgr.txt"
LEGACY_LISTING = "efibootmgr.pre.txt"   # the name 0.9.x wrote; kept so old tools can read a new backup
_DIR_NAME = re.compile(r"^lamboot-[a-z0-9][a-z0-9-]*?-([0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}-[0-9]{2}-[0-9]{2})(-[0-9a-f]{6})?$")


def default_root() -> pathlib.Path:
    return _toolkit_backup.backup_root()


def _private(path: pathlib.Path) -> bool:
    st = os.lstat(path)
    return (stat.S_ISDIR(st.st_mode) and st.st_uid == os.geteuid()
            and (st.st_mode & 0o077) == 0)


def _sha256(path: pathlib.Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def run_directory(explicit: str) -> "tuple[pathlib.Path, bool]":
    """(directory, created now) for ``--backup-dir DIR``: one exact directory,
    absolute, not a symlink, private, holding no backup yet."""
    d = pathlib.Path(explicit)
    if not d.is_absolute():
        raise BackupFailed(f"--backup-dir {explicit} is not an absolute path")
    if d.is_symlink():
        raise BackupFailed(f"--backup-dir {explicit} is a symlink")
    if d.exists():
        if not _private(d):
            raise BackupFailed(f"--backup-dir {explicit} must be a directory you own that no one else can access (mode 0700)")
        if any((d / n).exists() for n in (NVRAM_LISTING, LEGACY_LISTING, "SUCCESS.flag")):
            raise BackupFailed(f"--backup-dir {explicit} already holds a backup; it is never overwritten")
        return d, False
    if not d.parent.is_dir():
        raise BackupFailed(f"the parent of --backup-dir {explicit} doesn't exist")
    _mkdir_private(d)
    return d, True


def _mkdir_private(d: pathlib.Path) -> None:
    try:
        os.mkdir(d, 0o700)
        os.chmod(d, 0o700)
    except OSError as exc:
        raise BackupFailed(f"can't create {d}: {exc.strerror}") from exc


LOAD_OPTIONS = "nvram-load-options.txt"


def efivar_dir() -> pathlib.Path:
    return pathlib.Path(os.environ.get("LAMBOOT_EFIVARS_DIR") or "/sys/firmware/efi/efivars")


def load_options(listing: str) -> str:
    """``Boot0001 HEX`` for each listed entry whose variable can be read: the
    listing's text doesn't hold an entry's options exactly."""
    out = []
    for num in re.findall(r"^Boot([0-9A-Fa-f]{4})", listing, re.M):
        try:
            raw = (efivar_dir() / f"Boot{num.upper()}-8be4df61-93ca-11d2-aa0d-00e098032b8c").read_bytes()
        except OSError:
            continue
        out.append(f"{num.upper()} {raw[4:].hex()}\n")   # 4 bytes of variable attributes
    return "".join(out)


def save_listing(
    listing: str,
    *,
    explicit_dir: "Optional[str]",
    tool_version: str,
    command: str,
    run_id: "Optional[str]" = None,
) -> pathlib.Path:
    """Write and verify the backup of ``efibootmgr -v``; return its directory.

    Raises BackupFailed, after removing a directory this call made."""
    options = load_options(listing)
    if not explicit_dir:
        return _toolkit_backup.before_mutation(
            "nvram", (), command=command, tool_version=tool_version, nvram_listing=listing,
            extra_files={LEGACY_LISTING: listing, LOAD_OPTIONS: options}, run_id=run_id)
    d, created = run_directory(explicit_dir)
    run_id = run_id or new_run_id()
    try:
        files = {NVRAM_LISTING: listing, LEGACY_LISTING: listing, LOAD_OPTIONS: options}
        for name, text in files.items():
            p = d / name
            fd = os.open(p, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
            with os.fdopen(fd, "w") as fh:
                fh.write(text)
        sums = [(_sha256(d / n), n) for n in files]
        (d / "SHA256SUMS").write_text("".join(f"{h}  {n}\n" for h, n in sums))
        manifest = {
            "schema_version": "v1", "tool": "nvram", "tool_version": tool_version,
            "run_id": run_id, "timestamp": _dt.datetime.now(_dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
            "host": socket.gethostname() or "unknown", "command": command,
            "files": [], "absent": [],
        }
        tmp = d / "MANIFEST.json.new"
        tmp.write_text(json.dumps(manifest, indent=2) + "\n")
        os.replace(tmp, d / "MANIFEST.json")
        (d / "SUCCESS.flag").touch()
        if not verify(d):
            raise BackupFailed(f"the finished backup in {d} does not verify")
    except (OSError, BackupFailed) as exc:
        if created:
            shutil.rmtree(d, ignore_errors=True)
        if isinstance(exc, BackupFailed):
            raise
        raise BackupFailed(f"can't write the backup in {d}: {exc.strerror or exc}") from exc
    return d


def verify(d: pathlib.Path) -> bool:
    if not (d / "SUCCESS.flag").is_file() or not (d / "MANIFEST.json").is_file():
        return False
    sums = d / "SHA256SUMS"
    if not sums.is_file():
        return False
    for line in sums.read_text().splitlines():
        h, _, name = line.partition("  ")
        target = d / name
        if not name or "/" in name or not target.is_file() or _sha256(target) != h:
            return False
    return True


def listing_in(d: pathlib.Path) -> "Optional[pathlib.Path]":
    for name in (NVRAM_LISTING, LEGACY_LISTING):
        if (d / name).is_file():
            return d / name
    return None


def usable_for_restore(d: pathlib.Path) -> "tuple[bool, str]":
    """Is ``d`` a directory a root run may read a boot listing from?"""
    if d.is_symlink() or not d.is_dir():
        return False, f"{d} is not a directory"
    st = os.lstat(d)
    if st.st_uid != os.geteuid() or (st.st_mode & 0o022):
        return False, f"{d} must be owned by you and not writable by others"
    if listing_in(d) is None:
        return False, f"{d} holds no NVRAM listing ({NVRAM_LISTING})"
    if (d / "MANIFEST.json").exists() and not (d / "SUCCESS.flag").exists():
        return False, f"{d} is an unfinished backup (no SUCCESS.flag)"
    return True, ""


def latest(root: "Optional[pathlib.Path]" = None) -> "Optional[pathlib.Path]":
    """The newest usable backup of any lamboot tool that holds an NVRAM listing.

    Ordered by the timestamp in the directory name, across every tool's
    directories (a doctor directory isn't preferred over a newer nvram one),
    and only those that actually contain a listing."""
    root = root or default_root()
    best: "Optional[tuple[str, pathlib.Path]]" = None
    try:
        names = sorted(os.listdir(root))
    except OSError:
        return None
    for name in names:
        m = _DIR_NAME.match(name)
        if not m:
            continue
        d = root / name
        ok, _ = usable_for_restore(d)
        if not ok:
            continue
        key = m.group(1) + (m.group(2) or "")
        if best is None or key > best[0]:
            best = (key, d)
    return best[1] if best else None
