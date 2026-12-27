"""The pre-change backup, in the layout the shell tools use.

``backup_before_mutation`` in ``lib/lamboot-toolkit-lib.sh`` and this module
write and read the same store: a private run directory
``<root>/lamboot-<tool>-<run id>`` holding ``files/<absolute path>`` copies, a
``SHA256SUMS`` list in ``sha256sum --check`` form, a ``MANIFEST.json`` and,
last, ``SUCCESS.flag``. A backup made here verifies in the shell
(``backup_dir_verify``) and one made there verifies here (``verify``). When a
backup can't be written and re-read, ``BackupFailed`` is raised after the
half-made directory is removed, and the caller ends the run with exit 4 before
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
from typing import Mapping, Optional, Sequence, Union

from . import __version__ as TOOLKIT_VERSION

SCHEMA_VERSION = "v1"
NVRAM_LISTING = "nvram-efibootmgr.txt"
_RUN_ID = re.compile(r"^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}-[0-9]{2}-[0-9]{2}-[0-9a-f]{6}$")
_TOOL = re.compile(r"^[a-z0-9][a-z0-9-]*$")
_DIR_NAME = re.compile(r"^lamboot-[a-z0-9][a-z0-9-]*-[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}-[0-9]{2}-[0-9]{2}-[0-9a-f]{6}$")


class BackupFailed(Exception):
    """No backup was made; the caller refuses the run with exit 4."""


def new_run_id(now: "Optional[_dt.datetime]" = None) -> str:
    now = now or _dt.datetime.now(_dt.timezone.utc)
    return f"{now.strftime('%Y-%m-%dT%H-%M-%S')}-{os.urandom(3).hex()}"


def validate_run_id(run_id: str) -> bool:
    return bool(_RUN_ID.match(run_id or ""))


def path_trusted(path: "Union[str, os.PathLike]", mode: "Optional[str]" = None) -> bool:
    """``lamboot_path_trusted``: PATH and every directory above it, symlinks
    resolved, can't be changed by anyone but root (and, in lenient mode, the
    invoking user). A world-writable parent is fine only when sticky."""
    euid = os.geteuid()
    mode = mode or ("strict" if euid == 0 else "lenient")
    real = os.path.realpath(path)
    if not os.path.exists(real):
        return False
    cur = real
    while True:
        try:
            st = os.stat(cur)
        except OSError:
            return False
        if mode == "strict":
            if st.st_uid != 0:
                return False
        elif st.st_uid not in (0, euid):
            return False
        perms = st.st_mode
        writable_by_others = bool(perms & stat.S_IWOTH) or (mode == "strict" and bool(perms & stat.S_IWGRP))
        if writable_by_others and (cur == real or not perms & stat.S_ISVTX):
            return False
        if cur == "/":
            return True
        cur = os.path.dirname(cur)


def backup_root(explicit: "Optional[str]" = None) -> pathlib.Path:
    """``backup_root_dir``: where run directories live. An explicit directory
    (the tool's ``--backup-dir``: absolute, existing, writable by nobody else)
    wins. Otherwise root always uses ``/var/backups``, and the
    ``LAMBOOT_BACKUP_ROOT`` override applies to a non-root run only, so an
    inherited variable can't redirect a root run. Raises BackupFailed for an
    unusable explicit directory."""
    if explicit:
        if not explicit.startswith("/") or not os.path.isdir(explicit):
            raise BackupFailed(f"--backup-dir {explicit} is not an absolute path to an existing directory")
        if not path_trusted(explicit):
            raise BackupFailed(f"--backup-dir {explicit} can be written by someone else")
        return pathlib.Path(explicit.rstrip("/") or "/")
    if os.geteuid() == 0:
        return pathlib.Path("/var/backups")
    return pathlib.Path(os.environ.get("LAMBOOT_BACKUP_ROOT") or "/var/backups")


def dir_validate(path: "Union[str, os.PathLike]", root: "Optional[pathlib.Path]" = None) -> bool:
    """``backup_dir_validate``: a real directory directly under the backup root,
    named ``lamboot-<tool>-<run id>``, owned by the user, with no group or other
    permissions."""
    p = pathlib.Path(path)
    root = root or backup_root()
    try:
        st = os.lstat(p)
    except OSError:
        return False
    return (stat.S_ISDIR(st.st_mode) and p.parent == root and bool(_DIR_NAME.match(p.name))
            and st.st_uid == os.geteuid() and (st.st_mode & 0o077) == 0)


def _sha256(path: "Union[str, os.PathLike]") -> str:
    h = hashlib.sha256()
    with open(path, "rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def _sums_line(digest: str, name: str) -> str:
    """One ``sha256sum`` line. GNU sha256sum marks a name holding a newline or a
    backslash with a leading backslash and writes them escaped, which its
    ``--check`` and ``verify`` below read back."""
    if "\\" in name or "\n" in name:
        return "\\" + digest + "  " + name.replace("\\", "\\\\").replace("\n", "\\n")
    return f"{digest}  {name}"


def _parse_sums_line(line: str) -> "Optional[tuple[str, str]]":
    escaped = line.startswith("\\")
    body = line[1:] if escaped else line
    digest, sep, name = body.partition("  ")
    if not sep or not re.fullmatch(r"[0-9a-f]{64}", digest):
        return None
    if escaped:
        out, i = [], 0
        while i < len(name):
            if name[i] == "\\" and i + 1 < len(name):
                out.append({"\\": "\\", "n": "\n"}.get(name[i + 1], name[i + 1]))
                i += 2
            else:
                out.append(name[i])
                i += 1
        name = "".join(out)
    return digest, name


def verify(directory: "Union[str, os.PathLike]") -> bool:
    """``backup_dir_verify``: a valid directory holding SUCCESS.flag and a
    MANIFEST.json whose SHA256SUMS list (when it has one) matches every stored
    file byte for byte."""
    d = pathlib.Path(directory)
    if not dir_validate(d):
        return False
    if not (d / "SUCCESS.flag").is_file() or not (d / "MANIFEST.json").is_file():
        return False
    sums = d / "SHA256SUMS"
    if not sums.is_file():
        return True
    for line in sums.read_text(encoding="utf-8", errors="surrogateescape").splitlines():
        parsed = _parse_sums_line(line)
        if parsed is None:
            return False
        digest, name = parsed
        target = d / name
        if not target.is_file() or target.is_symlink() or _sha256(target) != digest:
            return False
    return True


def _copy_path(src: str, dest_root: pathlib.Path) -> "list[str]":
    """Copy ``src`` (file, symlink or tree) to ``dest_root/<src>``, keeping
    modes, times and symlinks. Directories are made writable while they are
    filled and given their source mode afterwards, so a read-only source
    directory can't stop its own copy. Returns the regular files copied."""
    files: "list[str]" = []
    dirs: "list[tuple[pathlib.Path, int]]" = []

    def copy_one(path: str) -> None:
        target = dest_root / path.lstrip("/")
        st = os.lstat(path)
        if stat.S_ISDIR(st.st_mode):
            target.mkdir(parents=True, exist_ok=True)
            os.chmod(target, 0o700)
            dirs.append((target, stat.S_IMODE(st.st_mode)))
            for name in sorted(os.listdir(path)):
                copy_one(os.path.join(path, name))
        elif stat.S_ISLNK(st.st_mode):
            target.parent.mkdir(parents=True, exist_ok=True)
            os.symlink(os.readlink(path), target)
        elif stat.S_ISREG(st.st_mode):
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(path, target, follow_symlinks=False)
            files.append(path)
        else:
            raise BackupFailed(f"{path} is not a file, directory or symlink")

    copy_one(src)
    for target, mode in reversed(dirs):
        os.chmod(target, mode)
    return files


def _manifest(
    tool: str, tool_version: str, run_id: str, command: str,
    files: "list[dict]", absent: "list[str]",
    kind: "Optional[str]", disk: "Optional[Mapping[str, object]]",
) -> str:
    doc: "dict[str, object]" = {
        "schema_version": SCHEMA_VERSION,
        "tool": tool,
        "tool_version": tool_version,
        "toolkit_version": TOOLKIT_VERSION,
        "run_id": run_id,
        "timestamp": _dt.datetime.now(_dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "host": socket.gethostname() or "unknown",
        "command": command,
    }
    if kind:
        doc["kind"] = kind
    if disk:
        doc["disk"] = dict(disk)
    if files or absent:
        doc["files"] = files
        doc["absent"] = absent
    return json.dumps(doc, indent=2, ensure_ascii=False) + "\n"


def before_mutation(
    tool: str,
    paths: "Sequence[str]" = (),
    *,
    command: str,
    tool_version: str = "0.0.0",
    nvram_listing: "Optional[str]" = None,
    extra_files: "Optional[Mapping[str, Union[str, bytes]]]" = None,
    kind: "Optional[str]" = None,
    disk: "Optional[Mapping[str, object]]" = None,
    explicit_root: "Optional[str]" = None,
    run_id: "Optional[str]" = None,
    dry_run: bool = False,
) -> pathlib.Path:
    """The one call a mutating tool makes before its first change (after the
    root check and the run lock): the twin of ``backup_before_mutation``.

    ``paths`` are absolute files, trees or symlinks to copy; one that doesn't
    exist yet is recorded as absent. ``nvram_listing`` is the text of
    ``efibootmgr -v`` (stored as nvram-efibootmgr.txt); ``extra_files`` are more
    top-level files by name. ``kind`` and ``disk`` go into the manifest.
    ``explicit_root`` is the tool's ``--backup-dir``. Returns the run directory;
    raises BackupFailed (after removing what it made) when the backup can't be
    written and verified. A dry run only names the directory."""
    if not _TOOL.match(tool or "") or tool.startswith("lamboot-"):
        raise BackupFailed(f"bad tool name '{tool}'")
    if kind is not None and not _TOOL.match(kind):
        raise BackupFailed(f"bad kind '{kind}'")
    for p in paths:
        if not p.startswith("/"):
            raise BackupFailed(f"'{p}' is not an absolute path")
    run_id = run_id or new_run_id()
    if not validate_run_id(run_id):
        raise BackupFailed(f"refusing run id '{run_id}'")
    root = backup_root(explicit_root)
    target = root / f"lamboot-{tool}-{run_id}"
    if dry_run:
        return target
    try:
        root.mkdir(parents=True, exist_ok=True)
    except OSError as exc:
        raise BackupFailed(f"failed to create the backup root {root}: {exc.strerror}") from exc
    created = False
    try:
        if os.path.lexists(target):
            raise BackupFailed(f"{target} already exists; a backup is never overwritten (give every path in one call)")
        os.mkdir(target, 0o700)
        created = True
        if not dir_validate(target, root):
            raise BackupFailed(f"backup dir {target} is not a private directory owned by this user")
        sums: "list[str]" = []
        files_json: "list[dict]" = []
        absent: "list[str]" = []
        files_root = target / "files"
        files_root.mkdir(mode=0o700, exist_ok=True)
        seen: "set[str]" = set()
        for p in paths:
            if p in seen:
                continue
            seen.add(p)
            if not os.path.lexists(p):
                absent.append(p)
                continue
            for src in _copy_path(p, files_root) or []:
                if "\n" in src:
                    raise BackupFailed(f"the name of {src!r} holds a newline, which a backup can't keep safely")
                rel = "files" + src
                digest = _sha256(target / rel)
                if digest != _sha256(src):
                    raise BackupFailed(f"verification failed for {src}: the copy differs from the source")
                sums.append(_sums_line(digest, rel))
                files_json.append({"path": src, "stored": rel, "sha256": digest})
        named: "dict[str, Union[str, bytes]]" = {}
        if nvram_listing is not None:
            named[NVRAM_LISTING] = nvram_listing
        named.update(extra_files or {})
        for name, content in named.items():
            if "/" in name or name in ("", ".", "..", "files", "SHA256SUMS", "MANIFEST.json", "SUCCESS.flag"):
                raise BackupFailed(f"bad backup file name '{name}'")
            fd = os.open(target / name, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
            with os.fdopen(fd, "wb") as fh:
                fh.write(content if isinstance(content, bytes) else content.encode("utf-8"))
            sums.append(_sums_line(_sha256(target / name), name))
        if sums:
            (target / "SHA256SUMS").write_text("\n".join(sums) + "\n", encoding="utf-8", errors="surrogateescape")
        tmp = target / "MANIFEST.json.new"
        tmp.write_text(_manifest(tool, tool_version, run_id, command, files_json, absent, kind, disk), encoding="utf-8")
        os.replace(tmp, target / "MANIFEST.json")
        (target / "SUCCESS.flag").touch()
        if not verify(target):
            raise BackupFailed(f"the finished backup in {target} does not verify")
    except BackupFailed:
        _discard(target, created)
        raise
    except OSError as exc:
        _discard(target, created)
        raise BackupFailed(f"can't write the backup in {target}: {exc.strerror or exc}") from exc
    return target


def _discard(target: pathlib.Path, created: bool) -> None:
    if created:
        for dirpath, dirnames, _ in os.walk(target):
            for name in dirnames:
                try:
                    os.chmod(os.path.join(dirpath, name), 0o700)
                except OSError:
                    pass
        shutil.rmtree(target, ignore_errors=True)
