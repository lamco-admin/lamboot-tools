"""UEFI NVRAM boot-entry model: parse, classify, and decide removals.

Pure data logic (the part that justified Python over bash): parse the two boot
-entry sources — live ``efibootmgr -v`` and offline ``virt-fw-vars --print`` (a
stopped VM's efidisk) — into a typed model, then classify each ``Boot####`` for
hygiene. Shelling out to the actual tools lives in :mod:`lamboot_nvram.cli`; this
module is side-effect-free and unit-testable against captured output.

Classification categories (SPEC-LAMBOOT-BOOT-AUDIT-AND-HYGIENE §7):
  * ``duplicate``       — same loader on the same partition target; keep one
  * ``orphan-bootorder``— BootOrder references a Boot#### that doesn't exist
  * ``dangling``        — the target partition is not present (live only)
  * ``dead-os``         — the partition exists, the loader is gone from it and
                          ``\\EFI\\<vendor>\\`` is on no ESP at all

Absolute guards: BootCurrent and the head of BootOrder (the active default) are
never proposed for removal, and BootOrder is rewritten free of any deleted num.

Evidence rule: an entry is only ever called duplicate, dangling or dead on
positive evidence. A loader path the parser can't read is ``unknown``, which is
neither "no loader" nor a match for anything.
"""
from __future__ import annotations

import dataclasses
import re
import struct
import uuid
from typing import Callable, Optional

CAT_DUPLICATE = "duplicate"
CAT_ORPHAN_BOOTORDER = "orphan-bootorder"
CAT_DANGLING = "dangling"
CAT_DEAD_OS = "dead-os"
ALL_CATEGORIES = (CAT_DUPLICATE, CAT_ORPHAN_BOOTORDER, CAT_DANGLING, CAT_DEAD_OS)


LOADER_KNOWN = "known"      # a loader file path was read from the entry
LOADER_NONE = "none"        # the device path was read in full and names no file
LOADER_UNKNOWN = "unknown"  # a path may be there but this parser can't read it


@dataclasses.dataclass
class BootEntry:
    num: str                       # 4-hex, e.g. "0005"
    label: str
    active: bool = True            # the efibootmgr '*'
    loader_path: str = ""          # e.g. \EFI\LamBoot\lambootx64.efi
    part_guid: str = ""            # PARTUUID as lsblk prints it (GPT GUID, or MBR sig-nn)
    part_nr: str = ""              # partition number, when present
    is_firmware: bool = False      # FvVol/FvFile builtin (never hygiene-removed)
    raw: str = ""
    loader_state: str = ""         # LOADER_*; derived from loader_path when left empty
    dp_hex: str = ""               # the `dp:` line of -v output, kept for a later raw restore
    options: "Optional[str]" = None  # the entry's optional data as hex; None when the source can't say

    def __post_init__(self) -> None:
        if not self.loader_state:
            self.loader_state = LOADER_KNOWN if self.loader_path else LOADER_UNKNOWN

    def target_key(self) -> str:
        """Identity for de-duplication: same loader on the same partition with
        the same options; two kernel command lines are two entries."""
        part = self.part_guid or self.part_nr or "?"
        return f"{part.lower()}::{self.loader_path.lower()}::{self.options}"


@dataclasses.dataclass
class Nvram:
    boot_current: Optional[str]
    boot_order: "list[str]"
    entries: "list[BootEntry]"
    boot_next: Optional[str] = None

    def by_num(self, num: str) -> Optional[BootEntry]:
        for e in self.entries:
            if e.num == num:
                return e
        return None


# ── Device paths ────────────────────────────────────────────────────────────

def decode_device_path(hex_text: str) -> "Optional[list[tuple[int, int, bytes]]]":
    """Decode the bytes of a ``dp:`` line into (type, subtype, payload) nodes.

    Returns None for anything that isn't a clean sequence of nodes ending in the
    end-of-path node, so a caller never mistakes a damaged line for a path.
    """
    try:
        raw = bytes(int(t, 16) for t in re.split(r"[\s/]+", hex_text.strip()) if t)
    except ValueError:
        return None
    nodes: "list[tuple[int, int, bytes]]" = []
    pos = 0
    while pos + 4 <= len(raw):
        ntype, nsub, nlen = raw[pos], raw[pos + 1], struct.unpack_from("<H", raw, pos + 2)[0]
        if nlen < 4 or pos + nlen > len(raw):
            return None
        if ntype == 0x7F and nsub == 0xFF:
            return nodes
        nodes.append((ntype, nsub, raw[pos + 4:pos + nlen]))
        pos += nlen
    return None


def _ucs2_text(payload: bytes) -> "Optional[str]":
    try:
        text = payload.decode("utf-16-le")
    except UnicodeDecodeError:
        return None
    return text.split("\x00", 1)[0]


def _partition_from_node(payload: bytes) -> "Optional[tuple[str, str]]":
    """(partition number, PARTUUID) from a media hard-drive node, else None."""
    if len(payload) < 38:
        return None
    nr = struct.unpack_from("<I", payload, 0)[0]
    sig, mbr_type, sig_type = payload[20:36], payload[36], payload[37]
    del mbr_type
    if sig_type == 2:
        return str(nr), str(uuid.UUID(bytes_le=bytes(sig))).lower()
    if sig_type == 1:
        return str(nr), f"{struct.unpack_from('<I', sig, 0)[0]:08x}-{nr:02x}"
    return str(nr), ""


_HD_TEXT = re.compile(r"HD\((\d+),(GPT|MBR),([^,)]+),", re.I)
_FILE_FORM = re.compile(r"File\((\\[^)]*)\)", re.I)
_EFI_PATH = re.compile(r"\\[^\t\n]*?\.efi", re.I)


def _path_from_text(devpath: str) -> "tuple[str, str]":
    """(loader path, state) from the printed device path.

    Handles ``/File(\\x.efi)``, ``/\\x.efi`` after any node, and a bare
    ``\\x.efi``. No backslash anywhere means the path names no file; a
    backslash that no form here explains is ``unknown``.
    """
    m = _FILE_FORM.search(devpath)
    if m:
        return m.group(1), LOADER_KNOWN
    if "\\" not in devpath:
        return "", LOADER_NONE
    m = _EFI_PATH.search(devpath)
    if m:
        return m.group(0), LOADER_KNOWN
    return "", LOADER_UNKNOWN


def _hd_from_text(devpath: str) -> "tuple[str, str]":
    m = _HD_TEXT.search(devpath)
    if not m:
        return "", ""
    nr, kind, ident = m.group(1), m.group(2).upper(), m.group(3)
    if kind == "GPT":
        return nr, ident.lower()
    try:
        return nr, f"{int(ident, 16):08x}-{int(nr):02x}"
    except ValueError:
        return nr, ""


def _identify(devpath: str, dp_hex: str) -> "tuple[str, str, str, str]":
    """(loader path, loader state, partition number, PARTUUID) for one entry.

    The ``dp:`` bytes win when they decode cleanly: they carry the exact
    FilePath and hard-drive nodes whatever form the text took. The printed text
    is the fallback.
    """
    nodes = decode_device_path(dp_hex) if dp_hex else None
    if nodes is not None:
        paths = [t for ntype, nsub, pl in nodes if (ntype, nsub) == (4, 4)
                 for t in [_ucs2_text(pl)] if t is not None]
        bad_path = any((ntype, nsub) == (4, 4) and _ucs2_text(pl) is None
                       for ntype, nsub, pl in nodes)
        part_nr, part_id = "", ""
        for ntype, nsub, pl in nodes:
            if (ntype, nsub) == (4, 1):
                got = _partition_from_node(pl)
                if got:
                    part_nr, part_id = got
        if paths and not bad_path:
            return "".join(paths), LOADER_KNOWN, part_nr, part_id
        if bad_path:
            return "", LOADER_UNKNOWN, part_nr, part_id
        return "", LOADER_NONE, part_nr, part_id
    path, state = _path_from_text(devpath)
    part_nr, part_id = _hd_from_text(devpath)
    return path, state, part_nr, part_id


# ── Parsers ─────────────────────────────────────────────────────────────────

_EFIBOOTMGR_ENTRY = re.compile(r"^Boot([0-9A-Fa-f]{4})(\*?)\s+(.*)$")


def _listed_options(devpath: str, dp_hex: str, data: str) -> "Optional[str]":
    """The optional data as far as the listing tells it. With ``dp:`` lines the
    ``data:`` line is all of it. efibootmgr 17 glues it to the device path with
    unprintable bytes as dots, which can't be turned back into bytes."""
    if dp_hex:
        return data
    return "" if devpath.rstrip().endswith((")", ".efi", ".EFI")) else None


def load_option_data(raw: bytes) -> "Optional[str]":
    """The optional data of an EFI_LOAD_OPTION, as hex."""
    if len(raw) < 8:
        return None
    dp_len = int.from_bytes(raw[4:6], "little")
    end = 6
    while end + 2 <= len(raw) and raw[end:end + 2] != b"\0\0":
        end += 2
    start = end + 2 + dp_len
    return raw[start:].hex() if start <= len(raw) else None


def parse_efibootmgr(text: str) -> Nvram:
    """Parse ``efibootmgr -v`` output (live efivarfs).

    The printed form isn't fixed by efibootmgr's version number: one 18 prints
    ``HD(...)/File(\\EFI\\x.efi)``, another ``HD(...)/\\EFI\\x.efi`` followed by
    ``dp:`` and ``data:`` hex lines. Every form is read; see :func:`_identify`.
    """
    boot_current = None
    boot_next = None
    boot_order: "list[str]" = []
    heads: "list[list]" = []     # [num, star, rest, raw line, dp text, data text]
    for line in text.splitlines():
        if line.startswith("BootCurrent:"):
            boot_current = line.split(":", 1)[1].strip() or None
            continue
        if line.startswith("BootNext:"):
            boot_next = line.split(":", 1)[1].strip().upper() or None
            continue
        if line.startswith("BootOrder:"):
            boot_order = [t.strip() for t in line.split(":", 1)[1].split(",") if t.strip()]
            continue
        m = _EFIBOOTMGR_ENTRY.match(line)
        if m:
            heads.append([m.group(1).upper(), m.group(2), m.group(3), line, "", ""])
            continue
        if heads and line[:1] in (" ", "\t") and line.strip().startswith("dp:"):
            heads[-1][4] = line.strip()[3:].strip()
        elif heads and line[:1] in (" ", "\t") and line.strip().startswith("data:"):
            heads[-1][5] = "".join(line.strip()[5:].split()).lower()
    entries: "list[BootEntry]" = []
    for num, star, rest, raw, dp_hex, data in heads:
        # Label is up to the first tab (device path follows); no tab -> all label.
        if "\t" in rest:
            label, devpath = rest.split("\t", 1)
        else:
            label, devpath = rest, ""
        is_fw = "FvVol(" in devpath or "FvFile(" in devpath
        if is_fw:
            path, state, part_nr, part_id = "", LOADER_NONE, "", ""
        else:
            path, state, part_nr, part_id = _identify(devpath, dp_hex)
        entries.append(BootEntry(
            num=num, label=label.strip(), active=(star == "*"),
            loader_path=path, part_nr=part_nr, part_guid=part_id,
            is_firmware=is_fw, raw=raw, loader_state=state, dp_hex=dp_hex,
            options=_listed_options(devpath, dp_hex, data),
        ))
    return Nvram(boot_current, boot_order, entries, boot_next)


_VFW_ENTRY = re.compile(r"^Boot([0-9A-Fa-f]{4})\s*:\s*boot entry:\s*(.*)$")
_VFW_TITLE = re.compile(r'title="?([^"]*?)"?(?:\s+\w+=|$)')
_VFW_PART = re.compile(r"Partition\(nr=(\d+)\)", re.I)
_VFW_FILEPATH = re.compile(r"FilePath\((\\[^)]*)\)", re.I)
_VFW_OPTDATA = re.compile(r" optdata=([0-9a-fA-F]+)")
_VFW_GUID = re.compile(r"GPT,([0-9a-fA-F-]+)", re.I)


def parse_virtfw(text: str) -> Nvram:
    """Parse ``virt-fw-vars --print`` output (offline efidisk/OVMF_VARS image)."""
    boot_current = None
    boot_order: "list[str]" = []
    entries: "list[BootEntry]" = []
    for line in text.splitlines():
        s = line.strip()
        if s.startswith("BootCurrent"):
            mm = re.search(r":\s*([0-9A-Fa-f]{4})", s)
            boot_current = mm.group(1).upper() if mm else None
            continue
        if s.startswith("BootOrder"):
            boot_order = [t.strip().upper() for t in re.findall(r"[0-9A-Fa-f]{4}", s.split(":", 1)[1])]
            continue
        m = _VFW_ENTRY.match(s)
        if not m:
            continue
        num, rest = m.group(1).upper(), m.group(2)
        is_fw = "FvName(" in rest or "FvFileName(" in rest or "FvVol(" in rest
        title = _VFW_TITLE.search(rest)
        part = _VFW_PART.search(rest)
        guid = _VFW_GUID.search(rest)
        fp = _VFW_FILEPATH.search(rest)
        if fp:
            state = LOADER_KNOWN
        elif is_fw or "Uri(" in rest or "MAC(" in rest:
            state = LOADER_NONE
        else:
            state = LOADER_UNKNOWN
        entries.append(BootEntry(
            num=num, label=(title.group(1).strip() if title else ""), active=True,
            loader_path=(fp.group(1) if fp else ""),
            part_nr=(part.group(1) if part else ""),
            part_guid=(guid.group(1).lower() if guid else ""),
            is_firmware=is_fw, raw=line, loader_state=state,
            options=(opt.group(1).lower() if (opt := _VFW_OPTDATA.search(rest)) else ""),
        ))
    return Nvram(boot_current, boot_order, entries)


# ── Classification ──────────────────────────────────────────────────────────

@dataclasses.dataclass
class Candidate:
    num: str
    label: str
    category: str
    reason: str
    keep_num: str = ""      # for duplicates: the entry retained
    removable: bool = True  # False: reported only (a dead-os entry whose directory moved)


@dataclasses.dataclass
class EspSet:
    """What the ESPs on this host hold, read before the classification.

    ``trees`` maps a PARTUUID (lowercase) to every path on that ESP, lowercase
    with forward slashes, directories included (FAT matches case-insensitively).
    """
    trees: "dict[str, set[str]]"

    @staticmethod
    def norm(path: str) -> str:
        return path.replace("\\", "/").strip("/").lower()

    def reads_partition(self, partuuid: str) -> bool:
        return partuuid.lower() in self.trees

    def has_file(self, partuuid: str, path: str) -> bool:
        return self.norm(path) in self.trees.get(partuuid.lower(), set())

    def vendor_dir_anywhere(self, vendor: str) -> bool:
        want = f"efi/{vendor.lower()}"
        return any(want in tree for tree in self.trees.values())


def vendor_of(path: str) -> str:
    """``\\EFI\\<vendor>\\x.efi`` gives ``<vendor>``; anything else gives ''."""
    parts = EspSet.norm(path).split("/")
    return parts[1] if len(parts) >= 3 and parts[0] == "efi" else ""


def protected_nums(nv: Nvram) -> "set[str]":
    """Never propose these for removal: BootCurrent, BootNext and the default
    (BootOrder head)."""
    p: "set[str]" = set()
    if nv.boot_current:
        p.add(nv.boot_current.upper())
    if nv.boot_next:
        p.add(nv.boot_next.upper())
    if nv.boot_order:
        p.add(nv.boot_order[0].upper())
    return p


def classify(
    nv: Nvram,
    categories: "tuple[str, ...]" = ALL_CATEGORIES,
    present_partuuids: "Optional[set[str]]" = None,
    esps: "Optional[EspSet]" = None,
) -> "list[Candidate]":
    """Return removal candidates, honoring the absolute protection guards.

    ``present_partuuids`` (lowercased PARTUUIDs that exist on the system)
    enables the ``dangling`` check and ``esps`` the ``dead-os`` check; pass None
    to skip either (offline mode, or a helper that isn't there). An entry whose
    loader path is unknown is never a duplicate or dead-os candidate.
    """
    return classify_with_notes(nv, categories, present_partuuids, esps)[0]


def classify_with_notes(
    nv: Nvram,
    categories: "tuple[str, ...]" = ALL_CATEGORIES,
    present_partuuids: "Optional[set[str]]" = None,
    esps: "Optional[EspSet]" = None,
) -> "tuple[list[Candidate], list[str]]":
    """:func:`classify` plus one note per entry a check had to leave out."""
    protected = protected_nums(nv)
    real = [e for e in nv.entries if not e.is_firmware]
    out: "list[Candidate]" = []
    notes: "list[str]" = []

    for e in real:
        if e.loader_state == LOADER_UNKNOWN:
            notes.append(f"Boot{e.num} {e.label}".strip()
                         + ": loader path can't be determined; not checked for duplicates or dead-os")

    if CAT_DUPLICATE in categories:
        groups: "dict[str, list[BootEntry]]" = {}
        starts = [e for e in real if e.loader_state == LOADER_KNOWN and e.loader_path]
        for e in starts:
            if e.options is not None:
                groups.setdefault(e.target_key(), []).append(e)
            elif any(o is not e and o.part_guid.lower() == e.part_guid.lower()
                     and o.loader_path.lower() == e.loader_path.lower() for o in starts):
                notes.append(f"Boot{e.num} {e.label}".strip()
                             + ": its options can't be read here, so it wasn't compared for duplicates")
        for key, grp in groups.items():
            if len(grp) < 2:
                continue
            # Keep a protected entry if the group has one, else the BootOrder-
            # earliest, else the lowest num. Flag the others.
            keep = _pick_keeper(grp, nv)
            for e in grp:
                if e.num == keep.num or e.num in protected:
                    continue
                out.append(Candidate(e.num, e.label, CAT_DUPLICATE,
                                     f"duplicate of Boot{keep.num} ({e.loader_path})",
                                     keep_num=keep.num))

    if CAT_ORPHAN_BOOTORDER in categories:
        nums = {e.num for e in nv.entries}
        for ref in nv.boot_order:
            if ref.upper() not in nums:
                # An orphan BootOrder ref is not an entry to delete (it has none);
                # it's a BootOrder repair. Surface it as a candidate keyed on the
                # dangling ref so clean can rewrite BootOrder.
                out.append(Candidate(ref.upper(), "(missing)", CAT_ORPHAN_BOOTORDER,
                                     f"BootOrder references Boot{ref.upper()} which has no entry"))

    if CAT_DANGLING in categories and present_partuuids is not None:
        for e in real:
            if e.num in protected or not e.part_guid:
                continue
            if e.part_guid.lower() not in present_partuuids:
                out.append(Candidate(e.num, e.label, CAT_DANGLING,
                                     f"target partition {e.part_guid} is not present"))

    if CAT_DEAD_OS in categories and esps is not None:
        flagged = {c.num for c in out}
        for e in real:
            if e.num in protected or e.num in flagged or e.loader_state != LOADER_KNOWN:
                continue
            if not e.part_guid:
                continue
            if present_partuuids is not None and e.part_guid.lower() not in present_partuuids:
                continue
            if not esps.reads_partition(e.part_guid):
                notes.append(f"Boot{e.num} {e.label}".strip()
                             + f": partition {e.part_guid} isn't an ESP that was read; dead-os not evaluated")
                continue
            if esps.has_file(e.part_guid, e.loader_path):
                continue
            vendor = vendor_of(e.loader_path)
            if not vendor:
                continue
            if esps.vendor_dir_anywhere(vendor):
                if not esps.has_file(e.part_guid, "EFI/" + vendor):
                    out.append(Candidate(
                        e.num, e.label, CAT_DEAD_OS,
                        f"{e.loader_path} is gone from its partition but \\EFI\\{vendor}\\ "
                        "exists on another ESP (moved); not removed",
                        removable=False))
                continue
            out.append(Candidate(e.num, e.label, CAT_DEAD_OS,
                                 f"\\EFI\\{vendor}\\ is absent from every ESP"))

    return out, notes


def _pick_keeper(grp: "list[BootEntry]", nv: Nvram) -> BootEntry:
    for e in grp:
        if e.num == (nv.boot_current or "").upper():
            return e
    order_index = {n.upper(): i for i, n in enumerate(nv.boot_order)}
    return min(grp, key=lambda e: (order_index.get(e.num, 10**6), e.num))


@dataclasses.dataclass
class RestorePlan:
    entries: "list[BootEntry]"                       # to re-create, under the number they will get
    skipped: "list[tuple[BootEntry, str]]"           # (entry, why it can't be)
    moved: "dict[str, str]" = dataclasses.field(default_factory=dict)  # backup number -> number now


def _same_entry(saved: BootEntry, now: BootEntry) -> bool:
    """Partition, loader path and options agree; the number doesn't say."""
    if not saved.loader_path or saved.loader_path.lower() != now.loader_path.lower():
        return False
    if saved.part_guid and now.part_guid and saved.part_guid.lower() != now.part_guid.lower():
        return False
    return saved.options is None or now.options is None or saved.options == now.options


def restore_plan(backup: Nvram, current: Nvram) -> RestorePlan:
    """Entries present in the backup but missing now (non-firmware): the set a
    `restore` re-creates, and those it can't, each with the reason.
    """
    cur = {e.num: e for e in current.entries}
    plan = RestorePlan([], [])
    claimed: "set[str]" = set()
    missing: "list[BootEntry]" = []
    saved = [e for e in backup.entries if not e.is_firmware]
    # Those still under their own number first: two entries may start the same
    # thing, and one mustn't take the other's.
    own = {e.num for e in saved if e.num in cur and _same_entry(e, cur[e.num])}
    claimed |= own
    for e in saved:
        if e.num in own:
            continue
        found = next((n.num for n in current.entries if n.num not in claimed and _same_entry(e, n)), None)
        if found:
            claimed.add(found)
            plan.moved[e.num] = found
        elif not e.loader_path and e.num in cur:
            continue
        else:
            missing.append(e)
    taken = set(cur) | {e.num for e in backup.entries}
    for e in missing:
        if e.loader_state != LOADER_KNOWN or not e.loader_path:
            if e.loader_state == LOADER_NONE:
                plan.skipped.append((e, "no loader file in its device path (the firmware rebuilds entries like it)"))
            else:
                plan.skipped.append((e, "loader path can't be determined from the backup"))
        elif not e.part_guid or not e.part_nr:
            plan.skipped.append((e, "the backup doesn't say which partition it was on"))
        else:
            if e.num in cur:
                free = next(f"{i:04X}" for i in range(0x10000) if f"{i:04X}" not in taken)
                taken.add(free)
                plan.moved[e.num] = free
                e = dataclasses.replace(e, num=free)
            plan.entries.append(e)
    return plan


def order_after_restore(
    backup_order: "list[str]", current_order: "list[str]", restored: "list[str]",
) -> "list[str]":
    """BootOrder with each restored entry back where the backup had it.

    The current order keeps its own sequence. A restored entry goes right after
    the nearest earlier backup-order entry that is in the result, or first when
    it was first. An entry the backup's order didn't list is left out of the
    order, as it was.
    """
    result = [n.upper() for n in current_order]
    back = [n.upper() for n in backup_order]
    for num in (n.upper() for n in restored):
        if num not in back or num in result:
            continue
        idx = back.index(num)
        pos = 0
        for prev in reversed(back[:idx]):
            if prev in result:
                pos = result.index(prev) + 1
                break
        result.insert(pos, num)
    return result
