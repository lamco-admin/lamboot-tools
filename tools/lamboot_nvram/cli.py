"""lamboot-nvram CLI — inventory + clean + restore over the UEFI NVRAM boot-entry surface."""
from __future__ import annotations

import argparse
import datetime as _dt
import os
import pathlib
import subprocess
import tempfile
import sys
from typing import Optional

from lamboot_toolkit import envelope as env_mod
from lamboot_toolkit import registry as reg_mod
from lamboot_toolkit import confirm, runlock
from lamboot_toolkit.exitcodes import (
    EXIT_OK, EXIT_ERROR, EXIT_PARTIAL, EXIT_NOOP, EXIT_UNSAFE, EXIT_ABORT,
    EXIT_NOT_APPLICABLE, EXIT_PREREQUISITE, EXIT_BUSY, ToolkitArgumentParser,
)

from . import __version__, backup, esp_scan, model, programs

TOOL_NAME = "lamboot-nvram"

_SEV_FOR_CATEGORY = {
    model.CAT_DANGLING: env_mod.SEV_WARNING,
    model.CAT_DUPLICATE: env_mod.SEV_INFO,
    model.CAT_DEAD_OS: env_mod.SEV_WARNING,
    model.CAT_ORPHAN_BOOTORDER: env_mod.SEV_WARNING,
}

# Categories that need a fact from the live system, and what they need.
_NEEDS_PARTITIONS = (model.CAT_DANGLING, model.CAT_DEAD_OS)


# ── data sources ─────────────────────────────────────────────────────────────

# Why the last _read_live() or _read_offline() call returned None; read by _load.
_SOURCE_PROBLEM = ""


def _read_live() -> "Optional[str]":
    global _SOURCE_PROBLEM
    _SOURCE_PROBLEM = ""
    try:
        r = subprocess.run(["efibootmgr", "-v"], capture_output=True, text=True, check=False)
    except FileNotFoundError:
        _SOURCE_PROBLEM = programs.missing_message("efibootmgr", "it reads and writes the boot entries")
        return None
    if r.returncode != 0:
        detail = r.stderr.strip() or f"exit status {r.returncode}"
        _SOURCE_PROBLEM = f"efibootmgr -v failed ({detail}); this needs an EFI-booted system"
        return None
    return r.stdout


def _read_offline(efidisk: str) -> "Optional[str]":
    global _SOURCE_PROBLEM
    _SOURCE_PROBLEM = ""
    try:
        r = subprocess.run(["virt-fw-vars", "--input", efidisk, "--print"],
                           capture_output=True, text=True, check=False)
    except FileNotFoundError:
        _SOURCE_PROBLEM = programs.missing_message("virt-fw-vars", "it reads an offline vars image")
        return None
    if r.returncode != 0:
        _SOURCE_PROBLEM = f"virt-fw-vars couldn't read {efidisk}: {r.stderr.strip() or f'exit status {r.returncode}'}"
        return None
    return r.stdout


# Why the last _present_partuuids() call returned None; read by _load.
_PARTITION_PROBLEM = ""


def _present_partuuids() -> "Optional[set[str]]":
    """PARTUUIDs of the partitions the kernel shows, or None when that can't be
    known. A missing or failing ``lsblk`` and an empty answer are all None: a
    stale or dead entry needs positive evidence, never an empty list."""
    global _PARTITION_PROBLEM
    _PARTITION_PROBLEM = ""
    try:
        r = subprocess.run(["lsblk", "-rno", "PARTUUID"], capture_output=True, text=True, check=False)
    except FileNotFoundError:
        _PARTITION_PROBLEM = programs.missing_message("lsblk", "it lists the partitions, so stale entries can't be told apart without it")
        return None
    if r.returncode != 0:
        _PARTITION_PROBLEM = f"lsblk failed (exit {r.returncode}), so partitions can't be listed"
        return None
    found = {ln.strip().lower() for ln in r.stdout.splitlines() if ln.strip()}
    if not found:
        _PARTITION_PROBLEM = "lsblk lists no partition with a PARTUUID, so nothing can be said about any entry's partition"
        return None
    return found


def _read_esps() -> "tuple[Optional[model.EspSet], str]":
    return esp_scan.read_esps()


class _Loaded:
    def __init__(self, nv: "model.Nvram", partuuids, esps, unavailable: "dict[str, str]") -> None:
        self.nv = nv
        self.partuuids = partuuids
        self.esps = esps
        self.unavailable = unavailable


def _load(args: argparse.Namespace,
          categories: "tuple[str, ...]" = model.ALL_CATEGORIES) -> "tuple[Optional[_Loaded], Optional[str]]":
    """Return (loaded, error_message|None). ``unavailable`` maps a category to
    why it can't be evaluated on this run."""
    if getattr(args, "efidisk", None):
        text = _read_offline(args.efidisk)
        if text is None:
            return None, _SOURCE_PROBLEM or f"could not read efidisk {args.efidisk}"
        why = "offline image: the host's partitions and ESPs say nothing about the guest's"
        return _Loaded(model.parse_virtfw(text), None, None,
                       {c: why for c in _NEEDS_PARTITIONS}), None
    text = _read_live()
    if text is None:
        return None, _SOURCE_PROBLEM or "could not read NVRAM (need efibootmgr and an EFI-booted system)"
    nv = model.parse_efibootmgr(text)
    _read_options(nv, backup.load_options(text))
    unavailable: "dict[str, str]" = {}
    partuuids = _present_partuuids()
    if partuuids is None:
        why = _PARTITION_PROBLEM or "the partition list is unavailable"
        unavailable[model.CAT_DANGLING] = why
        unavailable[model.CAT_DEAD_OS] = why
    esps = None
    if partuuids is not None and model.CAT_DEAD_OS in categories:
        esps, why = _read_esps()
        if esps is None:
            unavailable[model.CAT_DEAD_OS] = why
    return _Loaded(nv, partuuids, esps, unavailable), None


# ── envelope helper ──────────────────────────────────────────────────────────

def _emit(args, exit_code, findings, data, backup_dir: "Optional[str]" = None, actions=None):
    env = env_mod.build(tool=TOOL_NAME, version=__version__, command=env_mod.command_line(tool=TOOL_NAME),
                        exit_code=exit_code, findings=findings, data=data,
                        dry_run=_is_preview(args), backup_dir=backup_dir, actions_taken=actions)
    env_mod.emit(env, sys.stdout)
    return exit_code


def _is_preview(args) -> bool:
    """True when nothing will be changed: no --apply, or --dry-run."""
    if getattr(args, "command", None) == "inventory":
        return False
    return bool(getattr(args, "dry_run", False)) or not getattr(args, "apply", False)


def _err(args, message: str, code: int = EXIT_PREREQUISITE, finding_id: str = "nvram.unavailable",
         title: str = "NVRAM source unavailable") -> int:
    if getattr(args, "json", False):
        f = env_mod.Finding(id=finding_id, category="nvram",
                            severity=env_mod.SEV_ERROR, status="fail",
                            title=title, message=message,
                            remediation=env_mod.remediation(message, "", env_mod.finding_doc_url(finding_id)))
        return _emit(args, code, [f], None)
    print(f"lamboot-nvram: {message}", file=sys.stderr)
    return code


def _candidate_finding(c: "model.Candidate") -> env_mod.Finding:
    fid = f"nvram.{c.category}"
    sev = _SEV_FOR_CATEGORY.get(c.category, env_mod.SEV_WARNING)
    if not c.removable:
        sev = env_mod.SEV_INFO
    cmd = f"sudo lamboot-nvram clean --category {c.category} --apply" if c.removable else ""
    summary = ("Remove the stale entry (a backup is taken first, and 'lamboot-nvram restore' reverses it)"
               if c.removable else "Nothing to do; the vendor directory moved to another ESP")
    return env_mod.Finding(
        id=fid, category="nvram", severity=sev, status="warn",
        title=f"Boot{c.num} {c.label}".strip(),
        message=c.reason,
        context={"num": c.num, "category": c.category, "keep": c.keep_num, "removable": c.removable},
        remediation=env_mod.remediation(summary, cmd, env_mod.finding_doc_url(fid)),
    )


def _failure_title(num: str, label: str, verb: str) -> str:
    return f"Boot{num} {label}".strip() + f" wasn't {verb}"


def _order_failure(finding_id: str, why: str) -> "env_mod.Finding":
    return env_mod.Finding(
        id=finding_id, category="nvram", severity=env_mod.SEV_ERROR, status="fail",
        title="BootOrder wasn't changed", message=why, context={"target": "BootOrder"},
        remediation=env_mod.remediation("Read the reason, fix it, and run the command again; the backup taken first is untouched",
                                 "", env_mod.finding_doc_url(finding_id)))


def _unavailable_findings(unavailable: "dict[str, str]", cats: "tuple[str, ...]") -> "list[env_mod.Finding]":
    return [
        env_mod.Finding(
            id="nvram.category_skipped", category="nvram", severity=env_mod.SEV_INFO, status="skip",
            title=f"Category {c} not evaluated", message=unavailable[c],
            context={"category": c},
        )
        for c in cats if c in unavailable
    ]


def _note_findings(notes: "list[str]") -> "list[env_mod.Finding]":
    return [
        env_mod.Finding(id="nvram.loader_unknown", category="nvram", severity=env_mod.SEV_INFO,
                        status="skip", title="Loader path unknown", message=n, context={})
        for n in notes
    ]


def _entry_loader_text(e: "model.BootEntry") -> str:
    if e.loader_state == model.LOADER_KNOWN:
        return f"  ->  {e.loader_path}"
    if e.loader_state == model.LOADER_UNKNOWN:
        return "  ->  (loader path unknown)"
    return ""


# ── subcommands ──────────────────────────────────────────────────────────────

def cmd_inventory(args: argparse.Namespace) -> int:
    loaded, err = _load(args)
    if err:
        return _err(args, err)
    nv = loaded.nv
    cands, notes = model.classify_with_notes(nv, model.ALL_CATEGORIES, loaded.partuuids, loaded.esps)
    findings = ([_candidate_finding(c) for c in cands]
                + _unavailable_findings(loaded.unavailable, model.ALL_CATEGORIES)
                + _note_findings(notes))

    if args.json:
        data = {
            "boot_current": nv.boot_current,
            "boot_order": nv.boot_order,
            "entries": [
                {"num": e.num, "label": e.label, "active": e.active,
                 "loader": e.loader_path, "loader_state": e.loader_state,
                 "part_guid": e.part_guid, "firmware": e.is_firmware}
                for e in nv.entries
            ],
            "skipped": [{"category": c, "reason": r} for c, r in loaded.unavailable.items()],
        }
        return _emit(args, EXIT_OK, findings, data)

    print(f"BootCurrent: {nv.boot_current or '-'}    BootOrder: {','.join(nv.boot_order) or '-'}")
    flagged = {c.num: c for c in cands if c.removable}
    for e in nv.entries:
        mark = "  "
        if e.is_firmware:
            mark = "fw"
        elif e.num in flagged:
            mark = " !"
        print(f"{mark} Boot{e.num}{'*' if e.active else ' '} {e.label}{_entry_loader_text(e)}")
    _print_skips(loaded.unavailable, model.ALL_CATEGORIES, notes)
    if cands:
        print(f"\n{len(cands)} hygiene candidate(s):")
        for c in cands:
            print(f"  {'!' if c.removable else 'i'} Boot{c.num} [{c.category}] {c.reason}")
    elif not loaded.unavailable and not notes:
        print("\nNo hygiene candidates — NVRAM is clean.")
    else:
        print("\nNo hygiene candidates among the checks that ran.")
    return EXIT_OK


def _print_skips(unavailable: "dict[str, str]", cats: "tuple[str, ...]", notes: "list[str]") -> None:
    skipped = [c for c in cats if c in unavailable]
    if not skipped and not notes:
        return
    print("")
    for c in skipped:
        print(f"  not evaluated: {c}: {unavailable[c]}")
    for n in notes:
        print(f"  not checked: {n}")


def _stdin_is_terminal() -> bool:
    try:
        return bool(sys.stdin.isatty())
    except (AttributeError, ValueError):
        return False


def _confirm_named_operation(question: str, token: str, args) -> int:
    """The confirmation for the operation the user named on the command line
    (clean --apply, restore --apply). 0 go on, 1 stop.

    With no terminal on standard input --apply is the consent, as in released
    0.9.2 (it had no prompt, and scripts ran it bare): the run goes on, after
    the backup and with every refusal unchanged. With a terminal the tool asks
    for TOKEN. --yes answers either way and stdin isn't read; --force doesn't
    answer, because it isn't a parameter of confirm_explicit."""
    yes = bool(getattr(args, "yes", False))
    dry_run = bool(getattr(args, "dry_run", False))
    if not yes and not dry_run and not _stdin_is_terminal():
        print("lamboot-nvram: no terminal on standard input, so --apply is the confirmation "
              "(as in 0.9.2); the NVRAM is backed up first", file=sys.stderr)
        return 0
    rc = confirm.confirm_explicit(question, token, yes=yes, dry_run=dry_run)
    return 0 if rc == confirm.TYPED else 1


def _is_root() -> bool:
    return os.geteuid() == 0


def _guard_changer(args, what: str) -> "Optional[int]":
    """Root, then the run lock. None when the run may go on, else its exit code."""
    if not _is_root():
        return _err(args, f"{what} requires root; rerun with sudo")
    try:
        runlock.acquire(TOOL_NAME)
    except runlock.LockBusy as busy:
        return _err(args, f"another lamboot run is active ({busy.holder}); wait for it to finish",
                    EXIT_BUSY, "nvram.busy", "Another run is active")
    except runlock.LockUnavailable as exc:
        return _err(args, str(exc))
    return None


def _save_backup(args, live: "Optional[str]") -> "tuple[Optional[pathlib.Path], Optional[int]]":
    if live is None:
        return None, _err(args, "no backup was made, so nothing was changed: efibootmgr -v failed",
                          EXIT_UNSAFE, "nvram.backup_failed", "No backup was made")
    try:
        d = backup.save_listing(live, explicit_dir=getattr(args, "backup_dir", None),
                                tool_version=__version__, command=env_mod.command_line(tool=TOOL_NAME))
    except backup.BackupFailed as exc:
        return None, _err(args, f"no backup was made, so nothing was changed: {exc}",
                          EXIT_UNSAFE, "nvram.backup_failed", "No backup was made")
    return d, None


def cmd_clean(args: argparse.Namespace) -> int:
    explicit = bool(args.category)
    cats = tuple(args.category) if args.category else model.ALL_CATEGORIES
    if args.exclude:
        cats = tuple(c for c in cats if c not in args.exclude)
    loaded, err = _load(args, cats)
    if err:
        return _err(args, err)
    nv = loaded.nv

    blocked = [c for c in cats if c in loaded.unavailable]
    if explicit and blocked:
        offline = bool(getattr(args, "efidisk", None))
        return _err(args, f"can't evaluate {', '.join(blocked)}: {loaded.unavailable[blocked[0]]}",
                    EXIT_NOT_APPLICABLE if offline else EXIT_PREREQUISITE)

    cands, notes = model.classify_with_notes(nv, cats, loaded.partuuids, loaded.esps)
    # orphan-bootorder is a BootOrder repair, handled by rewrite; entry deletions
    # are the rest. A reported-only candidate (a moved vendor directory) is neither.
    to_delete = [c for c in cands if c.category != model.CAT_ORPHAN_BOOTORDER and c.removable]
    orphans = [c for c in cands if c.category == model.CAT_ORPHAN_BOOTORDER]
    extra = _unavailable_findings(loaded.unavailable, cats) + _note_findings(notes)

    if not to_delete and not orphans:
        findings = [_candidate_finding(c) for c in cands] + extra
        if args.json:
            return _emit(args, EXIT_NOOP, findings, {"removed": [], "boot_order_repaired": False})
        _print_skips(loaded.unavailable, cats, notes)
        for c in cands:
            print(f"  i Boot{c.num} [{c.category}] {c.reason}")
        print("lamboot-nvram: nothing to clean — NVRAM is already tidy"
              + (" (among the checks that ran)." if loaded.unavailable or notes else "."))
        return EXIT_NOOP

    findings = [_candidate_finding(c) for c in cands] + extra

    # Preview (dry-run is the default; --apply performs the change).
    if _is_preview(args):
        if args.json:
            data = {"would_remove": [c.num for c in to_delete],
                    "would_repair_bootorder": bool(orphans),
                    "skipped": [{"category": c, "reason": r} for c, r in loaded.unavailable.items() if c in cats]}
            return _emit(args, EXIT_OK, findings, data)
        _print_skips(loaded.unavailable, cats, notes)
        print(f"DRY-RUN: would remove {len(to_delete)} entr(y/ies); "
              f"BootOrder repair: {'yes' if orphans else 'no'}  (pass --apply to perform)")
        for c in to_delete:
            print(f"  would delete Boot{c.num} [{c.category}] {c.reason}")
        for c in orphans:
            print(f"  would drop Boot{c.num} from BootOrder ({c.reason})")
        return EXIT_OK

    # --apply path: requires root + a live (efibootmgr) target. Offline write is
    # not yet supported; surface honestly rather than pretend.
    if getattr(args, "efidisk", None):
        return _err(args, "offline --efidisk clean --apply is not yet supported; "
                          "inventory offline, then apply on the live system",
                    code=EXIT_NOT_APPLICABLE)
    refusal = _guard_changer(args, "clean --apply")
    if refusal is not None:
        return refusal

    listing = "\n".join(f"  Boot{c.num} [{c.category}] {c.reason}" for c in to_delete)
    if _confirm_named_operation(f"About to delete {len(to_delete)} boot entr(y/ies) from the firmware:\n{listing}",
                            "clean", args) != 0:
        return _err(args, "declined; nothing was changed", EXIT_ABORT, "nvram.declined", "Declined")

    bdir, refusal = _save_backup(args, _read_live())
    if refusal is not None:
        return refusal
    _log(f"clean --apply categories={','.join(cats)} backup={bdir}", bdir)

    removed, failed, failures = [], [], []
    for c in to_delete:
        r = subprocess.run(["efibootmgr", "-b", c.num, "-B"], capture_output=True, text=True, check=False)
        if r.returncode == 0:
            removed.append(c.num); _log(f"removed Boot{c.num} [{c.category}] {c.reason}", bdir)
        else:
            why = r.stderr.strip() or f"efibootmgr exited with status {r.returncode}"
            failed.append(c.num); _log(f"FAILED to remove Boot{c.num}: {why}", bdir)
            failures.append(env_mod.Finding(
                id="nvram.clean_failed", category="nvram", severity=env_mod.SEV_ERROR, status="fail",
                title=_failure_title(c.num, c.label, "removed"), message=why, context={"num": c.num},
                remediation=env_mod.remediation("Read the reason, fix it, and run the command again; the backup taken first is untouched",
                                         "", env_mod.finding_doc_url("nvram.clean_failed"))))
    # BootOrder is rewritten by efibootmgr -B automatically; for pure orphan refs
    # (no entry) rewrite explicitly to drop them.
    if orphans:
        nums = {e.num for e in model.parse_efibootmgr(_read_live() or "").entries}
        new_order = [n for n in nv.boot_order if n.upper() in nums]
        why = ""
        if new_order:
            r = subprocess.run(["efibootmgr", "-o", ",".join(new_order)],
                               capture_output=True, text=True, check=False)
            if r.returncode != 0:
                why = r.stderr.strip() or f"efibootmgr exited with status {r.returncode}"
        else:
            why = "no number in it belongs to an entry, and lamboot-nvram doesn't write an empty BootOrder"
        if why:
            _log(f"FAILED to change BootOrder: {why}", bdir)
            failures.append(_order_failure("nvram.clean_failed", why))
        else:
            _log(f"BootOrder set to {','.join(new_order)}", bdir)

    code = EXIT_OK if not failures else EXIT_PARTIAL
    if args.json:
        data = {"removed": removed, "failed": failed, "backup_dir": str(bdir)}
        return _emit(args, code, findings + failures, data, backup_dir=str(bdir),
                     actions=[{"action": "remove", "target": f"Boot{n}", "backup_ref": str(bdir)} for n in removed])
    for f in failures:
        print(f"lamboot-nvram: {f.title}: {f.message}", file=sys.stderr)
    print(f"removed {len(removed)} entr(y/ies)" + (f", {len(failed)} failed" if failed else "")
          + f"; backup at {bdir}")
    return code


# ── logging + restore ─────────────────────────────────────────────────────────

_LOG = pathlib.Path("/var/log/lamboot/lamboot-nvram.log")


def _log(msg: str, backup_dir: "Optional[pathlib.Path]" = None) -> None:
    """Append an audit line to the system log and (when applying) the backup dir.

    Every mutating action is logged so a clean/restore is itself auditable —
    best-effort: a non-writable log location never blocks the operation.
    """
    ts = _dt.datetime.now().strftime("%Y-%m-%dT%H:%M:%S")
    line = f"{ts} lamboot-nvram: {msg}\n"
    for target in (_LOG, (backup_dir / "actions.log") if backup_dir else None):
        if target is None:
            continue
        try:
            target.parent.mkdir(parents=True, exist_ok=True)
            with target.open("a") as fh:
                fh.write(line)
        except OSError:
            pass


def _disk_for_partuuid(partuuid: str) -> "tuple[Optional[str], Optional[str]]":
    """Resolve a PARTUUID to (disk_device, partition_number) for efibootmgr."""
    try:
        r = subprocess.run(["lsblk", "-rno", "NAME,PARTUUID,PKNAME"],
                           capture_output=True, text=True, check=False)
    except FileNotFoundError:
        return None, None
    for ln in r.stdout.splitlines():
        cols = ln.split()
        if len(cols) >= 2 and cols[1].lower() == partuuid.lower():
            name = cols[0]
            disk = cols[2] if len(cols) >= 3 and cols[2] else name.rstrip("0123456789p")
            partnum = name[len(disk):].lstrip("p")
            return f"/dev/{disk}", (partnum if partnum.isdigit() else None)
    return None, None


def _restore_source(args) -> "tuple[Optional[pathlib.Path], str]":
    if args.backup_dir:
        bdir = pathlib.Path(args.backup_dir)
        ok, why = backup.usable_for_restore(bdir)
        return (bdir if ok else None), why
    bdir = backup.latest()
    if bdir is None:
        return None, f"no NVRAM backup found (looked in {backup.default_root()})"
    return bdir, ""


def _read_options(nv: "model.Nvram", text: str) -> None:
    """Take each entry's options from ``Boot0001 HEX`` lines where there are any."""
    raw = dict(line.split(" ", 1) for line in text.splitlines() if " " in line)
    for e in nv.entries:
        try:
            data = model.load_option_data(bytes.fromhex(raw.get(e.num, "")))
        except ValueError:
            data = None
        if data is not None:
            e.options = data


# Loaders that start without options. Anything else may be a kernel, which
# can't boot without its command line.
_PLAIN_LOADERS = ("shim", "grub", "systemd-boot", "bootmgfw", "lamboot", "boot", "mmx64", "mmaa64", "fbx64", "fbaa64")


def _starts_by_itself(loader: str) -> bool:
    name = loader.rsplit("\\", 1)[-1].lower()
    return name.endswith(".efi") and name.startswith(_PLAIN_LOADERS)


def _create_entry(e: "model.BootEntry", disk: str, partnum: str) -> "subprocess.CompletedProcess":
    # -C creates the entry without touching BootOrder; the order is set once
    # later, so no entry lands first just because it was created last.
    argv = ["efibootmgr", "-C", "-b", e.num, "-d", disk, "-p", partnum,
            "-l", e.loader_path, "-L", e.label or f"Restored-{e.num}"]
    if not e.options:
        return subprocess.run(argv, capture_output=True, text=True, check=False)
    with tempfile.NamedTemporaryFile(prefix="lamboot-nvram-options-") as fh:
        fh.write(bytes.fromhex(e.options))
        fh.flush()
        return subprocess.run(argv + ["-@", fh.name], capture_output=True, text=True, check=False)


def cmd_restore(args: argparse.Namespace) -> int:
    bdir, why = _restore_source(args)
    if bdir is None:
        return _err(args, why)
    listing = backup.listing_in(bdir)
    backup_nv = model.parse_efibootmgr(listing.read_text())
    live = _read_live()
    if live is None:
        return _err(args, _SOURCE_PROBLEM or "could not read current NVRAM (need efibootmgr on an EFI system)")
    current = model.parse_efibootmgr(live)
    saved_options = bdir / backup.LOAD_OPTIONS
    if saved_options.is_file():
        _read_options(backup_nv, saved_options.read_text())
    _read_options(current, backup.load_options(live))
    plan = model.restore_plan(backup_nv, current)
    saved_order = [plan.moved.get(n.upper(), n.upper()) for n in backup_nv.boot_order]
    new_order = model.order_after_restore(saved_order, current.boot_order,
                                          [e.num for e in plan.entries])

    findings = [
        env_mod.Finding(id="nvram.restore", category="nvram", severity=env_mod.SEV_INFO,
                        status="warn", title=f"Re-create Boot{e.num} {e.label}".strip(),
                        message=f"{e.loader_path} on partition {e.part_guid}",
                        context={"num": e.num})
        for e in plan.entries
    ] + [
        env_mod.Finding(id="nvram.restore_skipped", category="nvram", severity=env_mod.SEV_WARNING,
                        status="skip", title=f"Can't re-create Boot{e.num} {e.label}".strip(),
                        message=reason, context={"num": e.num, "loader_state": e.loader_state})
        for e, reason in plan.skipped
    ]
    cant = [(e, r) for e, r in plan.skipped if e.loader_state != model.LOADER_NONE]
    if not plan.entries:
        code = EXIT_NOOP if not cant else EXIT_PARTIAL
        if args.json:
            return _emit(args, code, findings, {"restored": [], "backup_dir": str(bdir),
                                                "skipped": [e.num for e, _ in plan.skipped]})
        for e, reason in plan.skipped:
            print(f"lamboot-nvram: Boot{e.num} {e.label}: {reason}", file=sys.stderr)
        print(f"lamboot-nvram: nothing to restore (all backed-up entries still present) from {bdir}"
              if not plan.skipped else
              f"lamboot-nvram: nothing could be restored from {bdir}")
        return code

    if _is_preview(args):
        if args.json:
            return _emit(args, EXIT_OK, findings, {"would_restore": [e.num for e in plan.entries],
                                                   "boot_order_after": new_order, "backup_dir": str(bdir)})
        print(f"DRY-RUN: would re-create {len(plan.entries)} boot entr(y/ies) from {bdir} (pass --apply):")
        for e in plan.entries:
            print(f"  Boot{e.num} {e.label} -> {e.loader_path}")
        for e, reason in plan.skipped:
            print(f"  can't re-create Boot{e.num} {e.label}: {reason}")
        print(f"  BootOrder: {','.join(current.boot_order) or '-'} -> {','.join(new_order) or '-'}")
        return EXIT_OK

    refusal = _guard_changer(args, "restore --apply")
    if refusal is not None:
        return refusal
    listing_text = "\n".join(f"  Boot{e.num} {e.label} -> {e.loader_path}" for e in plan.entries)
    if _confirm_named_operation(f"About to re-create {len(plan.entries)} boot entr(y/ies) and change BootOrder to "
                            f"{','.join(new_order)}:\n{listing_text}", "restore", args) != 0:
        return _err(args, "declined; nothing was changed", EXIT_ABORT, "nvram.declined", "Declined")
    saved, refusal = _save_backup(args if not args.backup_dir else _NoExplicitDir(args), live)
    if refusal is not None:
        return refusal

    restored, failed, failures, incomplete = [], [], [], []

    def _fail(e, why: str) -> None:
        failed.append(e.num); _log(f"restore Boot{e.num} FAILED: {why}", bdir)
        failures.append(env_mod.Finding(
            id="nvram.restore_failed", category="nvram", severity=env_mod.SEV_ERROR, status="fail",
            title=_failure_title(e.num, e.label, "re-created"), message=why, context={"num": e.num},
            remediation=env_mod.remediation("Read the reason, fix it, and run the command again; the backup taken first is untouched",
                                         "", env_mod.finding_doc_url("nvram.restore_failed"))))

    for e in plan.entries:
        disk, partnum = _disk_for_partuuid(e.part_guid)
        if not disk or not partnum:
            _fail(e, f"the partition {e.part_guid} isn't present on this system, so there is no disk to create it on")
            continue
        r = _create_entry(e, disk, partnum)
        if r.returncode != 0:
            _fail(e, r.stderr.strip() or f"efibootmgr exited with status {r.returncode}")
            continue
        restored.append(e.num)
        if not e.active:
            subprocess.run(["efibootmgr", "-b", e.num, "-A"], capture_output=True, text=True, check=False)
        _log(f"restored Boot{e.num} ({e.loader_path} on {disk} partition {partnum})", bdir)
        if e.options is None and not _starts_by_itself(e.loader_path):
            incomplete.append(e)

    order_failed = False
    if restored:
        after = model.parse_efibootmgr(_read_live() or "")
        final = model.order_after_restore(saved_order, after.boot_order, restored)
        if final != [n.upper() for n in after.boot_order]:
            r = subprocess.run(["efibootmgr", "-o", ",".join(final)],
                               capture_output=True, text=True, check=False)
            if r.returncode != 0:
                order_failed = True
                why = r.stderr.strip() or f"efibootmgr exited with status {r.returncode}"
                _log(f"setting BootOrder {','.join(final)} FAILED: {why}", bdir)
                failures.append(_order_failure("nvram.restore_failed", why))
            else:
                _log(f"BootOrder set to {','.join(final)}", bdir)

    for e in incomplete:
        failures.append(env_mod.Finding(
            id="nvram.restore_failed", category="nvram", severity=env_mod.SEV_WARNING, status="warn",
            title=f"Boot{e.num} {e.label} was created without options",
            message=f"{e.loader_path} isn't a known boot loader, and a kernel can't boot without its command line, "
                    "which this backup doesn't record exactly. Add it with efibootmgr before you boot this entry.",
            context={"num": e.num},
            remediation=env_mod.remediation("Add the entry's command line with efibootmgr", "",
                                            env_mod.finding_doc_url("nvram.restore_failed"))))
    bad = bool(failed or cant or order_failed or incomplete)
    code = EXIT_PARTIAL if bad else EXIT_OK
    if args.json:
        return _emit(args, code, findings + failures,
                     {"restored": restored, "failed": failed, "backup_dir": str(bdir),
                      "pre_restore_backup": str(saved)},
                     backup_dir=str(saved),
                     actions=[{"action": "create", "target": f"Boot{n}", "backup_ref": str(saved)} for n in restored])
    for f in failures:
        print(f"lamboot-nvram: {f.title}: {f.message}", file=sys.stderr)
    print(f"restored {len(restored)} entr(y/ies)" + (f", {len(failed)} failed" if failed else ""))
    for e, reason in cant:
        print(f"lamboot-nvram: Boot{e.num} {e.label}: {reason}", file=sys.stderr)
    if order_failed:
        print("lamboot-nvram: BootOrder could not be set; run 'efibootmgr -o' by hand", file=sys.stderr)
    return code


class _NoExplicitDir:
    """``restore --backup-dir`` names the backup to read; the safety copy of the
    current state goes to a fresh directory beside the others."""

    def __init__(self, args) -> None:
        self._args = args

    def __getattr__(self, name):
        if name == "backup_dir":
            return None
        return getattr(self._args, name)


# ── registry + parser ────────────────────────────────────────────────────────

_CONFIRMATION_NOTE = (
    "At a terminal the tool asks for the word clean or restore, and --yes (or -y) answers "
    "without reading anything. With no terminal on standard input --apply is the confirmation, as it was "
    "in 0.9.2, so a script runs it bare or with --yes. --force doesn't answer the prompt. The backup comes "
    "first either way, and --dry-run writes nothing."
)
_EXIT_NOTE = (
    "Exit codes: 0 done, 2 partly done (--json lists each failed entry with its reason), 3 nothing to do, "
    "4 no backup could be made so nothing changed, 5 not confirmed (a terminal, no --yes, and the word "
    "wasn't typed), 6 not applicable, 7 not root or a program is missing, 8 another run holds the lock."
)
_BACKUP_DIR_NOTE = (
    "--backup-dir names one exact backup directory here, the one clean writes and the one restore reads."
)


GLOBAL_FLAGS = (
    ("--help, -h", "Show this help"),
    ("--version", "Print the tool and toolkit version"),
    ("--json", "Emit the toolkit JSON envelope"),
    ("--json-schema", "Print the JSON schema this tool emits"),
    ("--dump-registry", "Print the help registry as JSON (--dump-registry records for the man page)"),
    ("--verbose, -v", "Accepted, for the toolkit's common flags"),
    ("--quiet, -q", "Accepted, for the toolkit's common flags"),
    ("--no-color", "Accepted, for the toolkit's common flags"),
    ("--dry-run", "Print planned actions without executing (the default; --apply performs them)"),
    ("--yes, -y", "Answer the confirmation of the clean --apply or restore --apply you named"),
    ("--force", "Accepted, and doesn't answer the prompt; use --yes"),
)

OFFLINE_TEXT = {
    "inventory": "Yes, with --efidisk FILE (an OVMF vars image read through virt-fw-vars); --offline isn't used",
    "clean": "Preview only, with --efidisk FILE; --apply works on the live system (--offline isn't used)",
    "restore": "No, requires the live system",
}

SUBCOMMANDS = [
    reg_mod.Subcommand(
        name="inventory", category="Diagnostics",
        summary="List UEFI boot entries and classify each (live, dangling, duplicate, dead-OS)",
        syntax="lamboot-nvram inventory [--efidisk FILE] [--json]",
        args=("--efidisk FILE:Inspect an offline efidisk or OVMF_VARS image instead of the live variables",),
        examples=("lamboot-nvram inventory", "lamboot-nvram inventory --efidisk /var/lib/vz/images/129/vm-129-disk-1.fd --json"),
        notes=("Read-only. Resolves each Boot#### entry against the present partitions and the ESPs. Reads the live "
               "variables through efibootmgr (no root needed) or, with --efidisk, an offline vars image through "
               "virt-fw-vars. An entry whose loader path can't be read is listed as unknown and isn't called a "
               "duplicate or dead. A check whose helper program is missing is reported as not evaluated, with the "
               "package to install. The sbin directories are searched, so a normal user finds efibootmgr in /usr/sbin. "
               "Exit codes: 0 listed, 6 not applicable, 7 a program is missing or the system isn't EFI-booted."),
        offline_capable=True, requires_root=False, see_also=("clean", "restore"),
        maturity="beta",
    ),
    reg_mod.Subcommand(
        name="clean", category="Maintenance",
        summary="Remove stale UEFI boot entries (dry-run by default)",
        syntax="lamboot-nvram clean [--apply] [--category CAT ...] [--exclude CAT ...] [--efidisk FILE] [--backup-dir DIR] [--json]",
        args=(
            "--apply:Actually delete entries (preview only without it); at a terminal it asks for the word clean unless --yes answers it",
            "--category CAT:dangling | duplicate | dead-os | orphan-bootorder (repeatable, all of them when you leave it out)",
            "--exclude CAT:Skip a category (repeatable)",
            "--efidisk FILE:Operate on an offline efidisk image (inventory and preview; apply is live-only)",
            "--backup-dir DIR:One exact backup directory to write (absolute, mode 0700, not overwritten)",
        ),
        examples=("lamboot-nvram clean", "sudo lamboot-nvram clean --category duplicate --apply --yes", "sudo lamboot-nvram clean --category duplicate --apply"),
        notes=("Doesn't remove BootCurrent or the default entry (the head of BootOrder). A stale or dead entry needs "
               "positive evidence, so without lsblk the dangling and dead-os checks are skipped with the reason, and "
               "naming one with --category then exits 7. Backs up the NVRAM listing before --apply (a failed backup "
               "exits 4 and changes nothing); reverse with lamboot-nvram restore. Takes the run lock (exit 8 when "
               "busy). Logs every action to /var/log/lamboot/. " + _CONFIRMATION_NOTE + " " + _BACKUP_DIR_NOTE + " "
               + _EXIT_NOTE),
        offline_capable=True, requires_root=True, see_also=("inventory", "restore"),
        maturity="beta",
    ),
    reg_mod.Subcommand(
        name="restore", category="Maintenance",
        summary="Re-create boot entries removed by a previous clean (from its backup)",
        syntax="lamboot-nvram restore [--apply] [--backup-dir DIR] [--json]",
        args=(
            "--apply:Actually re-create entries (preview only without it); at a terminal it asks for the word restore unless --yes answers it",
            "--backup-dir DIR:The backup to restore from (the newest /var/backups/lamboot-*-<time> that holds an NVRAM listing when you leave it out)",
        ),
        examples=("lamboot-nvram restore", "sudo lamboot-nvram restore --apply --yes", "sudo lamboot-nvram restore --apply"),
        notes=("Reads the backup's NVRAM listing in any form efibootmgr prints, re-creates each missing entry with its "
               "original number (efibootmgr -C, resolving the disk from the partition UUID) and puts it back where it "
               "was in BootOrder. An entry whose loader path or partition can't be determined is named and left "
               "alone. Saves the current state first, and running it again changes nothing more. "
               + _CONFIRMATION_NOTE + " " + _BACKUP_DIR_NOTE + " " + _EXIT_NOTE),
        offline_capable=False, requires_root=True, see_also=("inventory", "clean"),
        maturity="beta",
    ),
]
SUBCOMMANDS = [reg_mod.documented(TOOL_NAME, s) for s in SUBCOMMANDS]


def version_line() -> str:
    return f"{TOOL_NAME} {__version__} (lamboot-tools {env_mod._toolkit_version()})"


def cmd_help(args: argparse.Namespace) -> int:
    topic = getattr(args, "topic", None)
    if not topic:
        sys.stdout.write(reg_mod.render_listing(TOOL_NAME, SUBCOMMANDS, GLOBAL_FLAGS))
        return EXIT_OK
    found = reg_mod.find(SUBCOMMANDS, topic)
    if found is None:
        print(f"error: unknown subcommand: {topic}", file=sys.stderr)
        print(f"try: {TOOL_NAME} help", file=sys.stderr)
        return EXIT_ERROR
    sys.stdout.write(reg_mod.render_detail(TOOL_NAME, found, OFFLINE_TEXT.get(found.name)))
    return EXIT_OK


def _common(p: argparse.ArgumentParser, top: bool) -> None:
    """The toolkit's global flags, accepted before and after the subcommand.
    On a subparser the default is SUPPRESS so a flag given before the
    subcommand isn't reset by the subparser."""
    d = (lambda v: v) if top else (lambda v: argparse.SUPPRESS)
    p.add_argument("-h", "--help", action="store_true", default=d(False), help="Show the subcommand listing")
    p.add_argument("--json", action="store_true", default=d(False), help="Emit the shared toolkit JSON envelope")
    p.add_argument("--no-color", action="store_true", default=d(False))
    p.add_argument("-q", "--quiet", action="store_true", default=d(False))
    p.add_argument("-v", "--verbose", action="store_true", default=d(False))
    p.add_argument("--dry-run", action="store_true", default=d(False), help="Preview only (the default)")
    p.add_argument("-y", "--yes", action="store_true", default=d(False),
                   help="Answer the confirmation of the clean --apply or restore --apply you named")
    p.add_argument("--force", action="store_true", default=d(False),
                   help="Accepted, and doesn't answer the prompt at a terminal; use --yes")
    p.add_argument("--offline", metavar="DISK", default=d(None), help=argparse.SUPPRESS)


def build_parser() -> argparse.ArgumentParser:
    parser = ToolkitArgumentParser(prog=TOOL_NAME, description="UEFI NVRAM boot-entry hygiene.", add_help=False)
    parser.add_argument("--version", action="store_true")
    parser.add_argument("--json-schema", action="store_true")
    parser.add_argument("--dump-registry", nargs="?", const="json", choices=("json", "records"),
                        help=argparse.SUPPRESS)
    _common(parser, True)
    sub = parser.add_subparsers(dest="command", required=False, metavar="<subcommand>",
                                parser_class=ToolkitArgumentParser)

    p_help = sub.add_parser("help", help="Show the subcommand listing, or one subcommand's page", add_help=False)
    _common(p_help, False)
    p_help.add_argument("topic", nargs="?")
    p_help.set_defaults(func=cmd_help)

    p_inv = sub.add_parser("inventory", help=SUBCOMMANDS[0].summary, add_help=False)
    _common(p_inv, False)
    p_inv.add_argument("--efidisk")
    p_inv.set_defaults(func=cmd_inventory)

    p_cl = sub.add_parser("clean", help=SUBCOMMANDS[1].summary, add_help=False)
    _common(p_cl, False)
    p_cl.add_argument("--apply", action="store_true")
    p_cl.add_argument("--category", action="append", choices=model.ALL_CATEGORIES)
    p_cl.add_argument("--exclude", action="append", choices=model.ALL_CATEGORIES)
    p_cl.add_argument("--efidisk")
    p_cl.add_argument("--backup-dir")
    p_cl.set_defaults(func=cmd_clean)

    p_rs = sub.add_parser("restore", help=SUBCOMMANDS[2].summary, add_help=False)
    _common(p_rs, False)
    p_rs.add_argument("--apply", action="store_true")
    p_rs.add_argument("--backup-dir")
    p_rs.set_defaults(func=cmd_restore)
    return parser


def main(argv: "Optional[list]" = None) -> int:
    parser = build_parser()
    argv = list(sys.argv[1:] if argv is None else argv)
    programs.ensure_admin_path()
    if "--" in argv:
        # No subcommand takes a positional word, so a bare -- ends the options
        # and anything after it is a usage error rather than an unknown flag.
        cut = argv.index("--")
        if argv[cut + 1:]:
            parser.error(f"unexpected argument after --: {argv[cut + 1]}")
        argv = argv[:cut]
    args = parser.parse_args(argv)
    if getattr(args, "json_schema", False):
        env_mod.emit(env_mod.schema(TOOL_NAME), sys.stdout)
        return EXIT_OK
    if getattr(args, "dump_registry", None):
        if args.dump_registry == "records":
            sys.stdout.write(reg_mod.dump(TOOL_NAME, __version__, env_mod._toolkit_version(), SUBCOMMANDS))
        else:
            sys.stdout.write(reg_mod.dump_json(TOOL_NAME, __version__, env_mod._toolkit_version(), SUBCOMMANDS))
        return EXIT_OK
    if getattr(args, "version", False):
        print(version_line())
        return EXIT_OK
    if getattr(args, "help", False):
        return cmd_help(argparse.Namespace(topic=getattr(args, "command", None)))
    if getattr(args, "offline", None):
        print(f"lamboot-nvram: --offline isn't supported; use --efidisk FILE with inventory or clean "
              f"(the offline form of this tool reads a vars image, not a disk)", file=sys.stderr)
        return EXIT_NOT_APPLICABLE
    if not getattr(args, "command", None):
        parser.print_help(sys.stderr)
        return EXIT_ERROR
    return args.func(args)


if __name__ == "__main__":
    sys.exit(main())
