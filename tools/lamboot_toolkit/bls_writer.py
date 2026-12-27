"""Host-side BLS Type 1 writer and entry validator for offline repair.

Engine 2 of `lamboot-repair --offline`: it reads a mounted guest tree as DATA
and writes Boot Loader Specification Type 1 entries. It executes nothing from
the guest. The same validator checks the output of engine 1 (the sandboxed
`kernel-install`), so entries from either engine pass one gate before the host
copies them to the guest's ESP.

Subcommands (all print tab-separated lines, every name made printable):

  write     ROOT ESP -> staging       exit 0 wrote, 3 nothing to write, 6 refused
  stage     ROOT ESP -> staging       copy the valid existing entries in
  validate  staging                   exit 0 clean, 4 anything wrong
  install   staging -> ESP (+ root)   exit 0, 4 invalid, 6 target refused
  probe     ROOT                      kernel-install path, mount points, kernels
  compare   two staging trees         exit 0 equal, 2 differences

Staging layout: `esp/loader/entries/*.conf` (copied to the ESP) and
`boot-loader/entries/*.conf` (copied to ROOT/boot/loader/entries).
"""
from __future__ import annotations

import errno
import os
import re
import stat
import sys
from dataclasses import dataclass, field
from typing import Optional

try:
    from .exitcodes import (EXIT_ERROR, EXIT_NOOP, EXIT_NOT_APPLICABLE,
                            EXIT_OK, EXIT_PARTIAL, EXIT_UNSAFE,
                            ToolkitArgumentParser)
except ImportError:  # run as a script
    sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    from lamboot_toolkit.exitcodes import (EXIT_ERROR, EXIT_NOOP,  # type: ignore
                                           EXIT_NOT_APPLICABLE, EXIT_OK,
                                           EXIT_PARTIAL, EXIT_UNSAFE,
                                           ToolkitArgumentParser)

MAX_SMALL_FILE = 65536
MAX_ENTRY_BYTES = 8192
MAX_ENTRIES = 64
MAX_OPTIONS = 4096
MAX_LINKS = 16
HOMES = {"esp": ("esp", "loader", "entries"),
         "boot": ("boot-loader", "entries")}

NAME_RE = re.compile(r"[A-Za-z0-9][A-Za-z0-9._+@~-]{0,199}\.conf")
VERSION_RE = re.compile(r"[A-Za-z0-9][A-Za-z0-9._+~:-]{0,127}")
SORTKEY_RE = re.compile(r"[A-Za-z0-9][A-Za-z0-9._+~-]{0,63}")
MACHINE_ID_RE = re.compile(r"[0-9a-f]{32}")
PATH_RE = re.compile(r"/[A-Za-z0-9._+@~:/-]{1,400}")
KEYS_ONE = {"title", "version", "machine-id", "sort-key", "architecture",
            "efi", "uki", "uki-url", "profile"}
KEYS_MANY = {"linux", "initrd", "options", "devicetree", "devicetree-overlay"}
PATH_KEYS = {"linux", "initrd", "devicetree", "devicetree-overlay", "efi", "uki"}
EXTRA_KEYS = {"grub_users", "grub_arg", "grub_class"}


class Refused(Exception):
    """The writer won't proceed; the message says what is missing or unsafe."""


def printable(text: object, limit: int = 300) -> str:
    """Names from a guest are hostile: control characters become '?'."""
    out = []
    for ch in str(text)[:limit]:
        out.append(ch if (ch.isprintable() and ch not in "\t\n\r") else "?")
    return "".join(out)


def _close_all(fds) -> None:
    for fd in fds:
        try:
            os.close(fd)
        except OSError:
            pass


class GuestTree:
    """Read-only view of a mounted guest tree with chroot semantics.

    Every lookup walks the path one component at a time with dir_fd. A symlink
    is followed only inside the tree: an absolute target restarts at the tree's
    root, `..` pops a stack of already opened directories and refuses to pop
    past the root, and no `..` is ever handed to the kernel.
    """

    def __init__(self, path: str):
        self.path = path
        self.root_fd = os.open(path, os.O_RDONLY | os.O_DIRECTORY | os.O_CLOEXEC)

    def close(self) -> None:
        _close_all([self.root_fd])

    def _walk(self, rel: str, follow_last: bool = True):
        """Returns (parent_fd, name, lstat, fds_to_close); name is None for a directory."""
        if "\0" in rel:
            raise Refused("path contains a NUL byte")
        queue = [p for p in rel.split("/") if p not in ("", ".")]
        dirs = [self.root_fd]
        opened: list[int] = []
        links = 0
        try:
            while queue:
                name = queue.pop(0)
                if name in ("", "."):
                    continue
                if name == "..":
                    if len(dirs) == 1:
                        raise Refused(f"'{printable(rel)}' climbs out of the tree")
                    fd = dirs.pop()
                    opened.remove(fd)
                    os.close(fd)
                    continue
                st = os.stat(name, dir_fd=dirs[-1], follow_symlinks=False)
                if stat.S_ISLNK(st.st_mode) and (queue or follow_last):
                    links += 1
                    if links > MAX_LINKS:
                        raise Refused(f"too many symbolic links in '{printable(rel)}'")
                    target = os.readlink(name, dir_fd=dirs[-1])
                    parts = [p for p in target.split("/") if p not in ("", ".")]
                    if target.startswith("/"):
                        for fd in dirs[1:]:
                            opened.remove(fd)
                            os.close(fd)
                        dirs = [self.root_fd]
                    queue = parts + queue
                    continue
                if stat.S_ISDIR(st.st_mode):
                    fd = os.open(name, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW | os.O_CLOEXEC,
                                 dir_fd=dirs[-1])
                    dirs.append(fd)
                    opened.append(fd)
                    continue
                if queue:
                    raise NotADirectoryError(name)
                keep = dirs[-1]
                to_close = [fd for fd in opened if fd != keep]
                _close_all(to_close)
                opened = [keep] if keep != self.root_fd else []
                return keep, name, st, opened
            keep = dirs[-1]
            _close_all([fd for fd in opened if fd != keep])
            return keep, None, os.fstat(keep), ([keep] if keep != self.root_fd else [])
        except BaseException:
            _close_all(opened)
            raise

    def kind(self, rel: str, follow_last: bool = True) -> Optional[str]:
        """'file', 'dir', 'link', 'other' or None when missing."""
        try:
            fd, name, st, fds = self._walk(rel, follow_last)
        except (FileNotFoundError, NotADirectoryError, Refused, OSError):
            return None
        _close_all(fds)
        mode = st.st_mode
        if name is None or stat.S_ISDIR(mode):
            return "dir"
        if stat.S_ISREG(mode):
            return "file"
        if stat.S_ISLNK(mode):
            return "link"
        return "other"

    def read(self, rel: str, max_bytes: int = MAX_SMALL_FILE) -> bytes:
        fd, name, st, fds = self._walk(rel)
        try:
            if name is None or not stat.S_ISREG(st.st_mode):
                raise Refused(f"'{printable(rel)}' is not a regular file")
            if st.st_size > max_bytes:
                raise Refused(f"'{printable(rel)}' is larger than {max_bytes} bytes")
            ffd = os.open(name, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK | os.O_CLOEXEC, dir_fd=fd)
            try:
                if not stat.S_ISREG(os.fstat(ffd).st_mode):
                    raise Refused(f"'{printable(rel)}' changed while it was read")
                return os.read(ffd, max_bytes + 1)[:max_bytes]
            finally:
                os.close(ffd)
        finally:
            _close_all(fds)

    def read_text(self, rel: str, max_bytes: int = MAX_SMALL_FILE) -> Optional[str]:
        try:
            return self.read(rel, max_bytes).decode("utf-8", errors="replace")
        except (FileNotFoundError, NotADirectoryError, Refused, OSError):
            return None

    def listdir(self, rel: str) -> list[str]:
        try:
            fd, name, st, fds = self._walk(rel)
        except (FileNotFoundError, NotADirectoryError):
            return []
        try:
            if name is not None:
                return []
            return sorted(os.listdir(fd))
        finally:
            _close_all(fds)

    def pread(self, rel: str, length: int, offset: int) -> bytes:
        fd, name, st, fds = self._walk(rel)
        try:
            if name is None or not stat.S_ISREG(st.st_mode):
                return b""
            ffd = os.open(name, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK | os.O_CLOEXEC, dir_fd=fd)
            try:
                return os.pread(ffd, length, offset)
            finally:
                os.close(ffd)
        finally:
            _close_all(fds)


def strict_dir(base_fd: int, parts, create: bool = False) -> int:
    """Open parts under base_fd refusing every symlink; returns an owned fd."""
    cur = os.dup(base_fd)
    try:
        for part in parts:
            try:
                nxt = os.open(part, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW | os.O_CLOEXEC, dir_fd=cur)
            except FileNotFoundError:
                if not create:
                    raise
                os.mkdir(part, 0o755, dir_fd=cur)
                nxt = os.open(part, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW | os.O_CLOEXEC, dir_fd=cur)
            except OSError as exc:
                if exc.errno in (errno.ELOOP, errno.ENOTDIR):
                    raise Refused(f"'{printable(part)}' is a symbolic link or not a directory; "
                                  "refusing to write through it") from exc
                raise
            os.close(cur)
            cur = nxt
        return cur
    except BaseException:
        os.close(cur)
        raise


def atomic_write(dir_fd: int, name: str, data: bytes) -> None:
    tmp = f".{name}.lbtmp{os.getpid()}"
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW | os.O_CLOEXEC, 0o644, dir_fd=dir_fd)
    try:
        try:
            os.write(fd, data)
            os.fsync(fd)
        finally:
            os.close(fd)
        os.rename(tmp, name, src_dir_fd=dir_fd, dst_dir_fd=dir_fd)
    except BaseException:
        try:
            os.unlink(tmp, dir_fd=dir_fd)
        except OSError:
            pass
        raise
    try:
        os.fsync(dir_fd)
    except OSError:
        pass


# ── Parsing guest data ───────────────────────────────────────────────────

def parse_assignments(text: str) -> dict:
    """KEY=VALUE lines as os-release and /etc/default/grub write them.

    Only literal values count: a value that needs the shell (a dollar sign, a
    backtick, a backslash) is dropped, never evaluated.
    """
    out: dict[str, str] = {}
    for line in text.splitlines():
        line = line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, _, value = line.partition("=")
        key = key.strip()
        if not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", key):
            continue
        value = value.strip()
        if len(value) >= 2 and value[0] == value[-1] and value[0] in "\"'":
            value = value[1:-1]
        elif re.search(r"\s", value):
            continue
        if any(c in value for c in "$`\\") or any(ord(c) < 32 for c in value):
            continue
        out[key] = value
    return out


def clean_options(text: str) -> str:
    text = " ".join(text.split())
    if not text or len(text) > MAX_OPTIONS:
        raise Refused("kernel command line is empty or too long")
    if any(ord(c) < 32 or ord(c) == 127 for c in text):
        raise Refused("kernel command line contains control characters")
    return text


def read_cmdline_file(tree: GuestTree, rel: str) -> Optional[str]:
    text = tree.read_text(rel)
    if text is None:
        return None
    lines = [ln for ln in text.splitlines() if ln.strip() and not ln.lstrip().startswith("#")]
    if not lines:
        return None
    try:
        return clean_options(" ".join(lines))
    except Refused:
        return None


def fstab_entries(tree: GuestTree) -> list[tuple[str, str, str, str]]:
    text = tree.read_text("etc/fstab") or ""
    rows = []
    for line in text.splitlines():
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        cols = line.split()
        if len(cols) >= 3:
            rows.append((cols[0], cols[1], cols[2], cols[3] if len(cols) > 3 else ""))
    return rows


def root_from_fstab(tree: GuestTree) -> Optional[str]:
    for spec, mp, fstype, opts in fstab_entries(tree):
        if mp != "/":
            continue
        if not re.fullmatch(r"(UUID|PARTUUID|LABEL|PARTLABEL)=[A-Za-z0-9._:-]+", spec):
            return None
        out = f"root={spec}"
        if fstype == "btrfs":
            m = re.search(r"(?:^|,)subvol=([A-Za-z0-9._/@-]+)", opts)
            if m:
                out += f" rootflags=subvol={m.group(1).lstrip('/')}"
        return out
    return None


# ── Entry text ───────────────────────────────────────────────────────────

@dataclass
class Entry:
    home: str                      # "esp" or "boot"
    name: str                      # file name, ends in .conf
    fields: list = field(default_factory=list)   # [(key, value)]
    text: str = ""

    def get(self, key: str, default: str = "") -> str:
        for k, v in self.fields:
            if k == key:
                return v
        return default

    def all(self, key: str) -> list[str]:
        return [v for k, v in self.fields if k == key]


def render_entry(fields: list, header: Optional[str] = None) -> str:
    lines = ["# Boot Loader Specification type#1 entry"]
    if header:
        lines.append(f"# {header}")
    width = 10
    for key, value in fields:
        lines.append(f"{key.ljust(width)} {value}")
    return "\n".join(lines) + "\n"


def parse_entry_text(text: str) -> tuple[list, list[str]]:
    """Returns (fields, problems). Strict: known keys, no control characters."""
    fields: list[tuple[str, str]] = []
    problems: list[str] = []
    for n, raw in enumerate(text.split("\n"), 1):
        if n == len(text.split("\n")) and raw == "":
            continue
        if any((ord(c) < 32 and c != "\t") or ord(c) == 127 for c in raw):
            problems.append(f"line {n}: control character")
            continue
        line = raw.strip(" \t")
        if not line:
            continue
        if line.startswith("#"):
            continue
        parts = re.split(r"[ \t]+", line, maxsplit=1)
        key = parts[0]
        value = parts[1].strip() if len(parts) > 1 else ""
        if key not in KEYS_ONE | KEYS_MANY | EXTRA_KEYS:
            problems.append(f"line {n}: unknown key '{printable(key, 40)}'")
            continue
        fields.append((key, value))
    return fields, problems


def check_entry_fields(fields: list, allow_no_initrd: bool = False) -> list[str]:
    problems: list[str] = []
    seen: dict[str, int] = {}
    for key, value in fields:
        seen[key] = seen.get(key, 0) + 1
        if key in KEYS_ONE and seen[key] > 1:
            problems.append(f"'{key}' appears twice")
        if key in EXTRA_KEYS:
            if not value or len(value) > 200:
                problems.append(f"'{key}' has a bad value")
            continue
        if not value:
            problems.append(f"'{key}' is empty")
            continue
        if key == "title" and len(value) > 200:
            problems.append("title is longer than 200 characters")
        elif key == "version" and not VERSION_RE.fullmatch(value):
            problems.append("version has characters a version never has")
        elif key == "machine-id" and not MACHINE_ID_RE.fullmatch(value):
            problems.append("machine-id is not 32 lowercase hex digits")
        elif key == "sort-key" and not SORTKEY_RE.fullmatch(value):
            problems.append("sort-key has unexpected characters")
        elif key == "options" and len(value) > MAX_OPTIONS:
            problems.append("options is too long")
        elif key in PATH_KEYS:
            if not PATH_RE.fullmatch(value):
                problems.append(f"{key} path has unexpected characters or is not absolute")
            elif any(p in ("..", ".") for p in value.split("/")) or "//" in value:
                problems.append(f"{key} path has a '.', '..' or empty component")
    if "linux" not in seen and "uki" not in seen and "efi" not in seen:
        problems.append("no linux line")
    if "linux" in seen and "initrd" not in seen and not allow_no_initrd:
        problems.append("a linux line with no initrd line: a kernel started without its "
                        "initramfs can't find the root device")
    return problems


def validate_entry(name: str, data: bytes, allow_no_initrd: bool = False):
    """Returns (Entry or None, problems)."""
    problems: list[str] = []
    if not NAME_RE.fullmatch(name):
        problems.append("file name is not an entry name")
    if len(data) > MAX_ENTRY_BYTES:
        return None, problems + [f"larger than {MAX_ENTRY_BYTES} bytes"]
    if b"\0" in data:
        return None, problems + ["NUL byte"]
    try:
        text = data.decode("utf-8")
    except UnicodeDecodeError:
        return None, problems + ["not valid UTF-8"]
    fields, bad = parse_entry_text(text)
    problems += bad
    problems += check_entry_fields(fields, allow_no_initrd)
    return Entry("", name, fields, text), problems


# ── Staging validation ───────────────────────────────────────────────────

def _list_entries_dir(stage_fd: int, home: str):
    """Open the entries directory of a home in staging; None when absent."""
    try:
        return strict_dir(stage_fd, HOMES[home])
    except FileNotFoundError:
        return None


def validate_staging(stage: str, allow_no_initrd: bool = False):
    """Returns (entries, problems). Anything wrong anywhere means discard the run."""
    problems: list[str] = []
    entries: list[Entry] = []
    try:
        sfd = os.open(stage, os.O_RDONLY | os.O_DIRECTORY | os.O_CLOEXEC)
    except OSError as exc:
        return [], [f"staging directory unreadable: {exc.strerror}"]
    try:
        for home in HOMES:
            try:
                dfd = _list_entries_dir(sfd, home)
            except Refused as exc:
                problems.append(f"{home}: {exc}")
                continue
            except OSError as exc:
                problems.append(f"{home}: {exc.strerror}")
                continue
            if dfd is None:
                continue
            try:
                names = sorted(os.listdir(dfd))
                if len(names) > MAX_ENTRIES:
                    problems.append(f"{home}: more than {MAX_ENTRIES} entries")
                    continue
                for name in names:
                    label = f"{home}/{printable(name, 80)}"
                    try:
                        st = os.stat(name, dir_fd=dfd, follow_symlinks=False)
                    except OSError:
                        problems.append(f"{label}: unreadable")
                        continue
                    if not stat.S_ISREG(st.st_mode):
                        problems.append(f"{label}: not a regular file")
                        continue
                    if st.st_size > MAX_ENTRY_BYTES:
                        problems.append(f"{label}: larger than {MAX_ENTRY_BYTES} bytes")
                        continue
                    if st.st_nlink > 1:
                        problems.append(f"{label}: has more than one hard link")
                        continue
                    try:
                        ffd = os.open(name, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK | os.O_CLOEXEC, dir_fd=dfd)
                    except OSError:
                        problems.append(f"{label}: can't be opened")
                        continue
                    try:
                        data = os.read(ffd, MAX_ENTRY_BYTES + 1)
                    finally:
                        os.close(ffd)
                    entry, bad = validate_entry(name, data, allow_no_initrd)
                    problems += [f"{label}: {p}" for p in bad]
                    if entry is not None and not bad:
                        entry.home = home
                        entries.append(entry)
            finally:
                os.close(dfd)
    finally:
        os.close(sfd)
    return entries, problems


def check_targets(entries: list[Entry], esp: Optional[GuestTree], root: Optional[GuestTree]) -> list[str]:
    """Every linux and initrd path must name a regular file on the target."""
    problems: list[str] = []
    for e in entries:
        for key in ("linux", "initrd"):
            for path in e.all(key):
                rel = path.lstrip("/")
                candidates = []
                if e.home == "esp":
                    candidates = [(esp, rel)]
                    if root is not None and rel.startswith("boot/"):
                        candidates.append((root, rel))
                else:
                    if root is not None:
                        candidates = [(root, "boot/" + rel)]
                if not candidates:
                    continue
                if not any(t is not None and t.kind(r) == "file" for t, r in candidates):
                    problems.append(f"{e.home}/{printable(e.name, 80)}: {key} "
                                    f"{printable(path, 120)} is not a file on the target")
    return problems


def check_roots(entries: list[Entry], esp: GuestTree, root: GuestTree, root_uuid: str) -> list[str]:
    """A new entry must name the target's own root. The guest's kernel-install
    reads it from the running kernel or from findmnt, and in the sandbox those
    answer for the host or not at all."""
    existing = existing_entry_dirs(root, esp)
    have = {(home, name) for home, name, _ in existing}
    known = [root_from_fstab(root) or ""]
    known += [read_cmdline_file(root, r) or "" for r in ("etc/kernel/cmdline", "usr/lib/kernel/cmdline")]
    known += [o for _h, _n, x in existing if x is not None for o in x.all("options")]
    pattern = re.compile(r"(?:^|\s)root=(\S+)")
    good = {v.lower() for text in known for v in pattern.findall(text)}
    good.add(f"uuid={root_uuid.lower()}")
    problems: list[str] = []
    for e in entries:
        if (e.home, e.name) in have:
            continue
        for opt in e.all("options"):
            for spec in pattern.findall(opt):
                if spec.lower() not in good:
                    problems.append(f"{e.home}/{printable(e.name, 80)}: root={printable(spec, 80)} "
                                    "is not the target's root filesystem")
    return problems


# ── Layout and kernels ───────────────────────────────────────────────────

@dataclass
class Kernel:
    version: str
    pkgbase: str = ""


def plan_header() -> str:
    return "Written by lamboot-repair from the host; nothing from the guest was run"


SAFE_VERSION = re.compile(r"[A-Za-z0-9][A-Za-z0-9._+~-]{0,127}")


def discover_kernels(tree: GuestTree):
    """Returns (kernels, skipped[(name, reason)])."""
    kernels: list[Kernel] = []
    skipped: list[tuple[str, str]] = []
    seen = set()
    for base in ("usr/lib/modules", "lib/modules"):
        for name in tree.listdir(base):
            if name in seen:
                continue
            if not SAFE_VERSION.fullmatch(name):
                skipped.append((printable(name), "the directory name has characters a kernel version never has"))
                seen.add(name)
                continue
            if tree.kind(f"{base}/{name}", follow_last=False) != "dir":
                continue
            seen.add(name)
            pkgbase = (tree.read_text(f"{base}/{name}/pkgbase", 256) or "").strip()
            if pkgbase and not SAFE_VERSION.fullmatch(pkgbase):
                pkgbase = ""
            kernels.append(Kernel(name, pkgbase))
    return kernels, skipped


def pe_uname(tree: GuestTree, rel: str) -> Optional[str]:
    """The .uname section of a UKI, read as bytes; nothing is executed."""
    head = tree.pread(rel, 4096, 0)
    if len(head) < 0x40 or head[:2] != b"MZ":
        return None
    pe = int.from_bytes(head[0x3C:0x40], "little")
    if pe + 24 > len(head) or head[pe:pe + 4] != b"PE\0\0":
        return None
    nsec = int.from_bytes(head[pe + 6:pe + 8], "little")
    optsz = int.from_bytes(head[pe + 20:pe + 22], "little")
    table = pe + 24 + optsz
    if nsec > 96:
        return None
    for i in range(nsec):
        off = table + i * 40
        if off + 40 > len(head):
            return None
        if head[off:off + 8].rstrip(b"\0") != b".uname":
            continue
        size = min(int.from_bytes(head[off + 8:off + 12], "little") or
                   int.from_bytes(head[off + 16:off + 20], "little"), 256)
        ptr = int.from_bytes(head[off + 20:off + 24], "little")
        raw = tree.pread(rel, size, ptr).split(b"\0")[0]
        try:
            return raw.decode("ascii").strip() or None
        except UnicodeDecodeError:
            return None
    return None


def find_ukis(esp: GuestTree) -> list[tuple[str, Optional[str]]]:
    out = []
    for name in esp.listdir("EFI/Linux"):
        if name.lower().endswith(".efi") and esp.kind(f"EFI/Linux/{name}", follow_last=False) == "file":
            out.append((name, pe_uname(esp, f"EFI/Linux/{name}")))
    return out


def uki_for(kernel: Kernel, os_id: str, ukis) -> Optional[str]:
    for name, uname in ukis:
        stem = name[:-4]
        if uname is not None and uname == kernel.version:
            return name
        if uname is None and (kernel.version in stem or
                              (kernel.pkgbase and stem in (f"{os_id}-{kernel.pkgbase}", kernel.pkgbase))):
            return name
    return None


def detect_esp_mount(root: GuestTree, esp_at: Optional[str]) -> str:
    if esp_at:
        if esp_at not in ("/boot", "/boot/efi", "/efi"):
            raise Refused(f"the ESP mount point '{printable(esp_at)}' is not /boot, /boot/efi or /efi")
        return esp_at
    cands = [mp for _s, mp, fst, _o in fstab_entries(root)
             if fst == "vfat" and mp in ("/boot", "/boot/efi", "/efi")]
    cands = sorted(set(cands))
    if len(cands) == 1:
        return cands[0]
    if len(cands) > 1:
        raise Refused("the guest's fstab mounts a vfat filesystem at more than one of "
                      "/boot, /boot/efi and /efi; pass --esp-at to say which is the ESP")
    for mp in ("/boot/efi", "/efi"):
        if root.kind(mp.lstrip("/")) == "dir":
            return mp
    raise Refused("can't tell where the guest mounts its ESP (no vfat line in fstab, no "
                  "/boot/efi or /efi directory); pass --esp-at")


def existing_entry_dirs(root: Optional[GuestTree], esp: GuestTree):
    """Existing entries as (home, name, Entry|None) read without following links."""
    found = []
    for home, tree, base in (("esp", esp, "loader/entries"), ("boot", root, "boot/loader/entries")):
        if tree is None:
            continue
        parts = base.split("/")
        walk = ""
        ok = True
        for p in parts:
            walk = f"{walk}/{p}" if walk else p
            if tree.kind(walk, follow_last=False) != "dir":
                ok = False
                break
        if not ok:
            continue
        for name in tree.listdir(base):
            if not name.endswith(".conf"):
                continue
            if tree.kind(f"{base}/{name}", follow_last=False) != "file":
                continue
            data = tree.read(f"{base}/{name}", MAX_ENTRY_BYTES)
            entry, bad = validate_entry(name, data, allow_no_initrd=True)
            if entry is not None:
                entry.home = home
            found.append((home, name, entry))
    return found


def determine_options(root: GuestTree, existing, root_uuid: Optional[str]):
    """Returns (options, source) or raises Refused naming what is missing."""
    for rel in ("etc/kernel/cmdline", "usr/lib/kernel/cmdline"):
        cmd = read_cmdline_file(root, rel)
        if cmd and re.search(r"(?:^|\s)root=", cmd):
            return cmd, rel
    seen = {}
    for _home, _name, entry in existing:
        if entry is None:
            continue
        for opt in entry.all("options"):
            if re.search(r"(?:^|\s)root=", opt) and "rescue" not in entry.get("title").lower():
                try:
                    seen[clean_options(opt)] = entry.name
                except Refused:
                    pass
    bases = {re.sub(r"\s+systemd\.machine_id=\S+", "", o) for o in seen}
    if len(bases) == 1:
        opt = sorted(seen)[0]
        return opt, f"existing entry {printable(seen[opt], 60)}"
    if len(bases) > 1:
        raise Refused("the existing entries disagree about the kernel command line; "
                      "add /etc/kernel/cmdline to the guest or pass --root-uuid")
    grub = parse_assignments(root.read_text("etc/default/grub") or "")
    if root_uuid:
        if not re.fullmatch(r"[A-Fa-f0-9-]{8,64}", root_uuid):
            raise Refused("--root-uuid is not a UUID")
        base = f"root=UUID={root_uuid}"
        src = "the root filesystem UUID"
    else:
        base = root_from_fstab(root)
        src = "the guest's fstab"
        if not base:
            raise Refused("can't determine root=: the guest has no /etc/kernel/cmdline with root=, "
                          "no existing entry with options, and no fstab line for / that names a UUID; "
                          "pass --root-uuid")
    extra = " ".join(x for x in (grub.get("GRUB_CMDLINE_LINUX", ""), grub.get("GRUB_CMDLINE_LINUX_DEFAULT", "")) if x)
    return clean_options(f"{base} ro {extra}".strip()), src + (" and /etc/default/grub" if extra else "")


@dataclass
class Plan:
    layout: str = ""
    entries: list = field(default_factory=list)
    skipped: list = field(default_factory=list)
    needs: list = field(default_factory=list)
    notes: list = field(default_factory=list)


def build_plan(root: GuestTree, esp: GuestTree, esp_at: Optional[str] = None,
               root_uuid: Optional[str] = None) -> Plan:
    plan = Plan()
    osr = parse_assignments(root.read_text("etc/os-release") or root.read_text("usr/lib/os-release") or "")
    os_id = osr.get("ID", "")
    if not SORTKEY_RE.fullmatch(os_id):
        plan.needs.append("os-release has no usable ID")
        return plan
    pretty = osr.get("PRETTY_NAME") or osr.get("NAME")
    if not pretty or any(ord(c) < 32 for c in pretty):
        plan.needs.append("os-release has no PRETTY_NAME or NAME")
        return plan
    mid_raw = (root.read_text("etc/machine-id", 64) or "").strip()
    mid = mid_raw if MACHINE_ID_RE.fullmatch(mid_raw) else ""

    kernels, skipped = discover_kernels(root)
    plan.skipped += skipped
    if not kernels:
        plan.needs.append("no kernel directories under usr/lib/modules")
        return plan

    try:
        esp_mount = detect_esp_mount(root, esp_at)
    except Refused as exc:
        plan.needs.append(str(exc))
        return plan
    existing = existing_entry_dirs(root, esp)
    ukis = find_ukis(esp)

    token = mid
    tok_raw = (root.read_text("etc/kernel/entry-token", 128) or "").strip()
    if tok_raw and SORTKEY_RE.fullmatch(tok_raw):
        token = tok_raw

    def esp_has(ver: str) -> bool:
        return bool(token) and esp.kind(f"{token}/{ver}/linux") == "file"

    if not token:
        for top in esp.listdir(""):
            if MACHINE_ID_RE.fullmatch(top) and any(esp.kind(f"{top}/{k.version}/linux") == "file" for k in kernels):
                plan.needs.append("the ESP keeps kernels under a machine-id directory but the guest's "
                                  "/etc/machine-id is empty or uninitialized")
                return plan
    boot_entries = [n for h, n, _e in existing if h == "boot"]
    if esp_mount == "/boot":
        plan.layout = "esp-is-boot"
    elif any(esp_has(k.version) for k in kernels):
        plan.layout = "esp-token"
    elif boot_entries:
        plan.layout = "boot-bls"
    else:
        plan.layout = "esp-boot-paths"

    todo = []
    for k in kernels:
        uki = uki_for(k, os_id, ukis)
        if uki:
            plan.skipped.append((k.version, f"boots through the UKI EFI/Linux/{printable(uki)}; "
                                            "the UKI is its entry and no Type 1 entry is written"))
            continue
        todo.append(k)
    if not todo:
        return plan

    try:
        options, source = determine_options(root, existing, root_uuid)
    except Refused as exc:
        plan.needs.append(str(exc))
        return plan
    plan.notes.append(f"kernel command line from {source}")

    if plan.layout in ("esp-token", "boot-bls") and not mid:
        plan.needs.append("the guest's /etc/machine-id is empty or uninitialized and this layout names "
                          "its files after it")
        return plan

    for k in todo:
        built = _entry_for(plan.layout, k, root, esp, osr, os_id, pretty, mid, token, options, esp_mount)
        if isinstance(built, str):
            plan.skipped.append((k.version, built))
            continue
        dup = _existing_cover(existing, built)
        if dup:
            plan.skipped.append((k.version, f"already covered by the existing entry {printable(dup, 80)}"))
            continue
        plan.entries.append(built)
    return plan


def _first_file(tree: GuestTree, prefix: str, names: list[str]) -> Optional[str]:
    for n in names:
        if tree.kind(prefix + n, follow_last=False) == "file":
            return n
    return None


def _entry_for(layout, k: Kernel, root, esp, osr, os_id, pretty, mid, token, options, esp_mount):
    ver = k.version
    if layout == "esp-token":
        if esp.kind(f"{token}/{ver}/linux") != "file":
            return "no kernel under the ESP's <token>/<version>/ directory"
        if esp.kind(f"{token}/{ver}/initrd") != "file":
            return ("the ESP holds the kernel but no initrd beside it; an entry without its initramfs "
                    "would not boot")
        fields = [("title", pretty), ("version", ver), ("machine-id", mid), ("sort-key", os_id),
                  ("options", options), ("linux", f"/{token}/{ver}/linux"),
                  ("initrd", f"/{token}/{ver}/initrd")]
        return Entry("esp", f"{token}-{ver}.conf", fields)

    if layout == "esp-is-boot":
        kfs, kprefix = esp, ""
    else:
        kfs, kprefix = root, "boot/"
    kernel_names = [f"vmlinuz-{ver}"] + ([f"vmlinuz-{k.pkgbase}"] if k.pkgbase else [])
    kname = _first_file(kfs, kprefix, kernel_names)
    if not kname:
        return "no kernel image for this version in /boot"
    initrd_names = ([f"initramfs-{k.pkgbase}.img"] if k.pkgbase else []) + [
        f"initrd.img-{ver}", f"initramfs-{ver}.img", f"initrd-{ver}", f"initrd-{ver}.img"]
    iname = _first_file(kfs, kprefix, initrd_names)
    if not iname:
        return ("no initramfs for this kernel in /boot and no UKI; an entry without one panics "
                "at boot, so none is written")
    if layout == "boot-bls":
        lpath, ipath = f"/{kname}", f"/{iname}"
        name = f"{mid}-{ver}.conf"
        title = f"{osr.get('NAME', pretty)} ({ver})"
        if osr.get("VERSION"):
            title += f" {osr['VERSION']}"
        fields = [("title", title), ("version", ver), ("linux", lpath), ("initrd", ipath),
                  ("options", options)]
        return Entry("boot", name, fields)
    pre = "" if layout == "esp-is-boot" else "/boot"
    fields = [("title", f"{pretty} ({ver})"), ("version", ver)]
    if mid:
        fields.append(("machine-id", mid))
    fields += [("sort-key", os_id), ("linux", f"{pre}/{kname}"), ("initrd", f"{pre}/{iname}"),
               ("options", options)]
    return Entry("esp", f"{os_id}-{ver}.conf", fields)


def _existing_cover(existing, new: Entry) -> Optional[str]:
    for _home, name, entry in existing:
        if name == new.name:
            return name
        if entry is None:
            continue
        # The same kernel file is the same boot target, whatever version string
        # the entry carries (Arch names it "linux", the lab saw both on one kernel).
        if new.all("linux") and entry.all("linux") == new.all("linux"):
            return name
    return None


def write_plan(plan: Plan, stage: str) -> list[str]:
    """Write the plan's entries into staging; returns the relative paths."""
    sfd = os.open(stage, os.O_RDONLY | os.O_DIRECTORY | os.O_CLOEXEC)
    wrote = []
    try:
        for e in plan.entries:
            e.text = render_entry(e.fields, plan_header())
            _entry, bad = validate_entry(e.name, e.text.encode(), False)
            if bad:
                raise Refused(f"internal check refused its own entry {printable(e.name, 80)}: {'; '.join(bad)}")
            dfd = strict_dir(sfd, HOMES[e.home], create=True)
            try:
                atomic_write(dfd, e.name, e.text.encode())
            finally:
                os.close(dfd)
            wrote.append("/".join(HOMES[e.home]) + "/" + e.name)
    finally:
        os.close(sfd)
    return wrote


# ── Install ──────────────────────────────────────────────────────────────

def install_staging(stage: str, esp_path: str, root_path: Optional[str], allow_no_initrd: bool = False):
    """Validate, then copy each entry to its home. Returns (results, problems).

    results: [(verb, home, name)] with verb wrote, unchanged, kept or duplicate.
    A validation problem returns no results and copies nothing.
    """
    entries, problems = validate_staging(stage, allow_no_initrd)
    esp = GuestTree(esp_path)
    root = GuestTree(root_path) if root_path else None
    try:
        problems += check_targets(entries, esp, root)
        if problems:
            return [], problems
        existing = existing_entry_dirs(root, esp)
        results = []
        for e in entries:
            if e.home == "boot" and root is None:
                return [], [f"boot/{printable(e.name, 80)}: needs the guest root and none was given"]
            base_fd = esp.root_fd if e.home == "esp" else root.root_fd  # type: ignore[union-attr]
            parts = ("loader", "entries") if e.home == "esp" else ("boot", "loader", "entries")
            dfd = strict_dir(base_fd, parts, create=True)
            try:
                data = e.text.encode()
                try:
                    old_fd = os.open(e.name, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK | os.O_CLOEXEC, dir_fd=dfd)
                except FileNotFoundError:
                    old_fd = -1
                except OSError:
                    results.append(("kept", e.home, e.name))
                    continue
                if old_fd >= 0:
                    try:
                        same = os.read(old_fd, MAX_ENTRY_BYTES + 1) == data
                    finally:
                        os.close(old_fd)
                    results.append(("unchanged" if same else "kept", e.home, e.name))
                    continue
                dup = _existing_cover([x for x in existing if x[0] == e.home], e)
                if dup:
                    results.append(("duplicate", e.home, dup))
                    continue
                atomic_write(dfd, e.name, data)
                results.append(("wrote", e.home, e.name))
            finally:
                os.close(dfd)
        return results, []
    finally:
        esp.close()
        if root:
            root.close()


def probe_root(root_path: str, esp_at: Optional[str] = None) -> list[tuple]:
    """What the sandbox engine needs to know about a root, read as data only."""
    tree = GuestTree(root_path)
    rows: list[tuple] = []
    try:
        tool = None
        for d in ("usr/bin", "usr/sbin", "bin", "sbin"):
            if tree.kind(f"{d}/kernel-install") == "file":
                tool = f"/{d}/kernel-install"
                break
        rows.append(("TOOL", tool or "-"))
        for name in ("dev", "proc", "tmp", "run"):
            rows.append(("MOUNTPOINT", f"/{name}", "ok" if tree.kind(name, follow_last=False) == "dir" else "missing"))
        try:
            at = detect_esp_mount(tree, esp_at)
        except Refused as exc:
            rows.append(("NEED", str(exc)))
            return rows
        rows.append(("ESPAT", at))
        walk, ok = "", True
        for part in at.strip("/").split("/"):
            walk = f"{walk}/{part}" if walk else part
            ok = ok and tree.kind(walk, follow_last=False) == "dir"
        rows.append(("MOUNTPOINT", at, "ok" if ok else "missing"))
        rows.append(("MOUNTPOINT", "/boot/loader",
                     "ok" if at != "/boot" and tree.kind("boot/loader", follow_last=False) == "dir" else "missing"))
        kernels, skipped = discover_kernels(tree)
        for name, why in skipped:
            rows.append(("SKIP", name, why))
        for k in kernels:
            image = "-"
            if tree.kind(f"usr/lib/modules/{k.version}/vmlinuz") == "file":
                image = f"/usr/lib/modules/{k.version}/vmlinuz"
            elif at != "/boot" and tree.kind(f"boot/vmlinuz-{k.version}") == "file":
                image = f"/boot/vmlinuz-{k.version}"
            initrd = "-"
            if at != "/boot":
                names = ([f"initramfs-{k.pkgbase}.img"] if k.pkgbase else []) + [
                    f"initramfs-{k.version}.img", f"initrd.img-{k.version}", f"initrd-{k.version}"]
                found = _first_file(tree, "boot/", names)
                if found:
                    initrd = f"/boot/{found}"
            rows.append(("KERNEL", k.version, image, initrd))
    finally:
        tree.close()
    return rows


def stage_existing(stage: str, esp_path: str, root_path: str) -> int:
    """Copy valid existing entries into staging for a sandboxed run to see."""
    esp = GuestTree(esp_path)
    root = GuestTree(root_path)
    sfd = os.open(stage, os.O_RDONLY | os.O_DIRECTORY | os.O_CLOEXEC)
    count = 0
    try:
        for home, name, entry in existing_entry_dirs(root, esp):
            if entry is None or not NAME_RE.fullmatch(name):
                continue
            _e, bad = validate_entry(name, entry.text.encode())
            if bad:
                continue
            dfd = strict_dir(sfd, HOMES[home], create=True)
            try:
                atomic_write(dfd, name, entry.text.encode())
                count += 1
            finally:
                os.close(dfd)
        for home in ("esp", "boot"):
            dfd = strict_dir(sfd, HOMES[home], create=True)
            os.close(dfd)
    finally:
        os.close(sfd)
        esp.close()
        root.close()
    return count


def compare_staging(a: str, b: str) -> list[str]:
    ea, pa = validate_staging(a, allow_no_initrd=True)
    eb, pb = validate_staging(b, allow_no_initrd=True)
    diffs = [f"first tree: {p}" for p in pa] + [f"second tree: {p}" for p in pb]
    ka = {(e.home, e.get("version")): e for e in ea}
    kb = {(e.home, e.get("version")): e for e in eb}
    for key in sorted(set(ka) | set(kb)):
        x, y = ka.get(key), kb.get(key)
        if x is None or y is None:
            diffs.append(f"{key[1]}: only in the {'first' if y is None else 'second'} tree")
            continue
        for fld in ("title", "machine-id", "sort-key", "linux", "options"):
            if x.get(fld) != y.get(fld):
                diffs.append(f"{key[1]}: {fld} differs")
        if x.all("initrd") != y.all("initrd"):
            diffs.append(f"{key[1]}: initrd differs")
    return [printable(d, 300) for d in diffs]


# ── Command line ─────────────────────────────────────────────────────────

def _say(*cols: object) -> None:
    sys.stdout.write("\t".join(printable(c, 400) for c in cols) + "\n")


def main(argv: Optional[list[str]] = None) -> int:
    p = ToolkitArgumentParser(prog="bls_writer", description=__doc__.split("\n\n")[0])
    sub = p.add_subparsers(dest="cmd", required=True, parser_class=ToolkitArgumentParser)
    w = sub.add_parser("write", help="build entries from a mounted guest tree")
    w.add_argument("--root", required=True)
    w.add_argument("--esp", required=True)
    w.add_argument("--out", required=True)
    w.add_argument("--esp-at")
    w.add_argument("--root-uuid")
    s = sub.add_parser("stage", help="copy the valid existing entries into staging")
    s.add_argument("--root", required=True)
    s.add_argument("--esp", required=True)
    s.add_argument("--out", required=True)
    v = sub.add_parser("validate", help="check a staging tree")
    v.add_argument("--out", required=True)
    v.add_argument("--root")
    v.add_argument("--esp")
    v.add_argument("--root-uuid")
    v.add_argument("--allow-no-initrd", action="store_true")
    i = sub.add_parser("install", help="validate, then copy to the ESP")
    i.add_argument("--out", required=True)
    i.add_argument("--esp", required=True)
    i.add_argument("--root")
    pr = sub.add_parser("probe", help="what the sandbox engine needs, read as data")
    pr.add_argument("--root", required=True)
    pr.add_argument("--esp-at")
    c = sub.add_parser("compare", help="compare two staging trees")
    c.add_argument("--a", required=True)
    c.add_argument("--b", required=True)
    args = p.parse_args(argv)

    try:
        if args.cmd == "write":
            root, esp = GuestTree(args.root), GuestTree(args.esp)
            try:
                plan = build_plan(root, esp, args.esp_at, args.root_uuid)
            finally:
                root.close()
                esp.close()
            _say("LAYOUT", plan.layout or "unknown")
            for note in plan.notes:
                _say("NOTE", note)
            for ver, why in plan.skipped:
                _say("SKIP", ver, why)
            if plan.needs:
                for need in plan.needs:
                    _say("NEED", need)
                return EXIT_NOT_APPLICABLE
            for rel in write_plan(plan, args.out):
                _say("WROTE", rel)
            return EXIT_OK if plan.entries else EXIT_NOOP
        if args.cmd == "stage":
            _say("STAGED", stage_existing(args.out, args.esp, args.root))
            return EXIT_OK
        if args.cmd == "validate":
            entries, problems = validate_staging(args.out, args.allow_no_initrd)
            esp = GuestTree(args.esp) if args.esp else None
            root = GuestTree(args.root) if args.root else None
            if not problems and (esp or root):
                problems += check_targets(entries, esp, root)
            if not problems and esp and root and args.root_uuid:
                problems += check_roots(entries, esp, root, args.root_uuid)
            for e in entries:
                _say("OK", e.home, e.name)
            for pr in problems:
                _say("BAD", pr)
            return EXIT_UNSAFE if problems else EXIT_OK
        if args.cmd == "install":
            results, problems = install_staging(args.out, args.esp, args.root)
            for pr in problems:
                _say("BAD", pr)
            for verb, home, name in results:
                _say(verb.upper(), home, name)
            return EXIT_UNSAFE if problems else EXIT_OK
        if args.cmd == "probe":
            for row in probe_root(args.root, args.esp_at):
                _say(*row)
            return EXIT_OK
        if args.cmd == "compare":
            diffs = compare_staging(args.a, args.b)
            for d in diffs:
                _say("DIFF", d)
            return EXIT_PARTIAL if diffs else EXIT_OK
    except Refused as exc:
        _say("REFUSED", str(exc))
        return EXIT_NOT_APPLICABLE
    except OSError as exc:
        _say("ERROR", f"{exc.strerror or exc}")
        return EXIT_ERROR
    return EXIT_ERROR


if __name__ == "__main__":
    sys.exit(main())
