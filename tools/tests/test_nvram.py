"""Tests for lamboot-nvram — NVRAM boot-entry parsing, classification, and CLI.

The classifier is pure and unit-tested against real captured output (the VM-129
duplicate Boot0005/0006 case); the CLI is exercised with its NVRAM source
monkeypatched so the tests need no live efivarfs.
"""
from __future__ import annotations

import io
import json
import os
import pathlib
import sys

HERE = pathlib.Path(__file__).resolve()
sys.path.insert(0, str(HERE.parent.parent))  # tools/

from lamboot_nvram import backup, cli, esp_scan, model  # noqa: E402

LIVE = (
    "BootCurrent: 0006\n"
    "BootOrder: 0006,0005,0004,0003,0000\n"
    "Boot0000* BootManagerMenuApp\tFvVol(7cb8bdc9)/FvFile(eec25bdc)\n"
    "Boot0003* UEFI QEMU QEMU HARDDISK \tPciRoot(0x0)/Pci(0x1e,0x0)/SCSI(0,0)\n"
    "Boot0004* Ubuntu\tHD(3,GPT,4912964d-2e2d-41fc-8fbc-0cce292dc5dd,0x9,0x1)/File(\\EFI\\ubuntu\\shimx64.efi)\n"
    "Boot0005* LamBoot\tHD(3,GPT,4912964d-2e2d-41fc-8fbc-0cce292dc5dd,0x9,0x1)/File(\\EFI\\LamBoot\\lambootx64.efi)\n"
    "Boot0006* LamBoot-migrated\tHD(3,GPT,4912964d-2e2d-41fc-8fbc-0cce292dc5dd,0x9,0x1)/File(\\EFI\\LamBoot\\lambootx64.efi)\n"
)

OFFLINE = (
    'Boot0005            : boot entry: title="LamBoot" devpath=Partition(nr=3)/FilePath(\\EFI\\LamBoot\\lambootx64.efi)\n'
    'Boot0006            : boot entry: title="LamBoot-migrated" devpath=Partition(nr=3)/FilePath(\\EFI\\LamBoot\\lambootx64.efi)\n'
    "BootOrder           : boot order: 0006, 0005, 0004\n"
)


def test_parse_efibootmgr_basics():
    nv = model.parse_efibootmgr(LIVE)
    assert nv.boot_current == "0006"
    assert nv.boot_order[0] == "0006"
    assert len(nv.entries) == 5
    fw = [e for e in nv.entries if e.is_firmware]
    assert {e.num for e in fw} == {"0000"}


def test_duplicate_keeps_the_default_flags_the_rest():
    nv = model.parse_efibootmgr(LIVE)
    cands = model.classify(nv, (model.CAT_DUPLICATE,))
    dups = [c for c in cands if c.category == model.CAT_DUPLICATE]
    assert len(dups) == 1
    assert dups[0].num == "0005" and dups[0].keep_num == "0006"


def test_protected_entries_never_flagged():
    nv = model.parse_efibootmgr(LIVE)
    cands = model.classify(nv)
    flagged = {c.num for c in cands if c.category != model.CAT_ORPHAN_BOOTORDER}
    assert "0006" not in flagged  # BootCurrent + BootOrder head
    assert "0004" not in flagged  # distinct loader


def test_orphan_bootorder_detected():
    nv = model.parse_efibootmgr(LIVE + "")  # BootOrder lists 0000 which has an entry
    nv.boot_order.append("00AB")  # a ref with no entry
    cands = model.classify(nv, (model.CAT_ORPHAN_BOOTORDER,))
    assert any(c.num == "00AB" for c in cands)


def test_dangling_requires_present_partuuids():
    nv = model.parse_efibootmgr(LIVE)
    # Partition not in the present set -> dangling (excluding the protected 0006).
    cands = model.classify(nv, (model.CAT_DANGLING,), present_partuuids=set())
    nums = {c.num for c in cands}
    assert "0005" in nums and "0004" in nums
    assert "0006" not in nums  # protected


def test_parse_virtfw_offline():
    nv = model.parse_virtfw(OFFLINE)
    assert nv.boot_order[0] == "0006"
    cands = model.classify(nv, (model.CAT_DUPLICATE,), present_partuuids=None)
    assert any(c.num == "0005" and c.category == model.CAT_DUPLICATE for c in cands)


# ── CLI (source monkeypatched) ────────────────────────────────────────────────

def test_cli_inventory_json(monkeypatch, capsys):
    monkeypatch.setattr(cli, "_read_live", lambda: LIVE)
    monkeypatch.setattr(cli, "_present_partuuids", lambda: {"4912964d-2e2d-41fc-8fbc-0cce292dc5dd"})
    rc = cli.main(["inventory", "--json"])
    out = json.loads(capsys.readouterr().out)
    assert rc == 0
    assert out["tool"] == "lamboot-nvram"
    assert out["schema_version"] == "v1"
    assert any(f["id"] == "nvram.duplicate" for f in out["findings"])


def test_cli_clean_dry_run_previews(monkeypatch, capsys):
    monkeypatch.setattr(cli, "_read_live", lambda: LIVE)
    monkeypatch.setattr(cli, "_present_partuuids", lambda: {"4912964d-2e2d-41fc-8fbc-0cce292dc5dd"})
    rc = cli.main(["clean", "--category", "duplicate", "--json"])
    out = json.loads(capsys.readouterr().out)
    assert rc == 0  # dry-run is non-destructive
    assert "0005" in out["data"]["would_remove"]
    assert "0006" not in out["data"]["would_remove"]


def test_cli_clean_nothing_to_do_is_noop(monkeypatch, capsys):
    clean = "BootCurrent: 0001\nBootOrder: 0001\nBoot0001* Only\tHD(1,GPT,aa,0x1,0x1)/File(\\EFI\\x\\x.efi)\n"
    monkeypatch.setattr(cli, "_read_live", lambda: clean)
    monkeypatch.setattr(cli, "_present_partuuids", lambda: {"aa"})
    rc = cli.main(["clean", "--json"])
    out = json.loads(capsys.readouterr().out)
    assert rc == 3  # EXIT_NOOP
    assert out["summary"]["status"] == "noop"


def test_cli_json_schema_and_dump_registry(capsys):
    assert cli.main(["--json-schema"]) == 0
    schema = json.loads(capsys.readouterr().out)
    assert schema["title"] == "lamboot-nvram JSON envelope"
    assert cli.main(["--dump-registry"]) == 0
    doc = json.loads(capsys.readouterr().out)
    assert doc["tool"] == "lamboot-nvram"
    assert [c["name"] for c in doc["subcommands"]] == ["inventory", "clean", "restore"]
    assert cli.main(["--dump-registry=records"]) == 0
    assert "TOOL_NAME=lamboot-nvram" in capsys.readouterr().out


PRE_WITH_0005 = (
    "BootCurrent: 0006\nBootOrder: 0006,0005\n"
    "Boot0005* LamBoot\tHD(3,GPT,4912964d-2e2d-41fc-8fbc-0cce292dc5dd,0x9,0x1)/File(\\EFI\\LamBoot\\lambootx64.efi)\n"
    "Boot0006* LamBoot-migrated\tHD(3,GPT,4912964d-2e2d-41fc-8fbc-0cce292dc5dd,0x9,0x1)/File(\\EFI\\LamBoot\\lambootx64.efi)\n"
)
CUR_NO_0005 = (
    "BootCurrent: 0006\nBootOrder: 0006\n"
    "Boot0006* LamBoot-migrated\tHD(3,GPT,4912964d-2e2d-41fc-8fbc-0cce292dc5dd,0x9,0x1)/File(\\EFI\\LamBoot\\lambootx64.efi)\n"
)


def test_cli_restore_dry_run_plans_recreation(monkeypatch, capsys, tmp_path):
    (tmp_path / "efibootmgr.pre.txt").write_text(PRE_WITH_0005)
    monkeypatch.setattr(cli, "_read_live", lambda: CUR_NO_0005)
    rc = cli.main(["restore", "--backup-dir", str(tmp_path), "--json"])
    out = json.loads(capsys.readouterr().out)
    assert rc == 0  # dry-run, non-destructive
    assert "0005" in out["data"]["would_restore"]


def test_cli_restore_nothing_when_all_present(monkeypatch, capsys, tmp_path):
    (tmp_path / "efibootmgr.pre.txt").write_text(PRE_WITH_0005)
    monkeypatch.setattr(cli, "_read_live", lambda: PRE_WITH_0005)  # current == backup
    rc = cli.main(["restore", "--backup-dir", str(tmp_path), "--json"])
    out = json.loads(capsys.readouterr().out)
    assert rc == 3  # EXIT_NOOP
    assert out["summary"]["status"] == "noop"


def test_clean_apply_logs_and_backs_up(monkeypatch, tmp_path):
    # --apply with a mocked efibootmgr and the typed word on stdin: backs up the
    # pre-state, writes a log. (Before the confirmation existed this ran with
    # no prompt; the test now supplies the word.)
    monkeypatch.setattr(cli, "_read_live", lambda: PRE_WITH_0005)
    monkeypatch.setattr(cli, "_present_partuuids", lambda: {"4912964d-2e2d-41fc-8fbc-0cce292dc5dd"})
    monkeypatch.setattr(cli, "_is_root", lambda: True)
    monkeypatch.setattr(cli.subprocess, "run",
                        lambda *a, **k: type("R", (), {"returncode": 0, "stderr": ""})())
    monkeypatch.setattr(cli, "_LOG", tmp_path / "nvram.log")
    monkeypatch.setattr(cli.runlock, "lock_path", lambda: str(tmp_path / "lock"))
    cli.runlock.release()
    monkeypatch.setattr(cli.sys, "stdin", io.StringIO("clean\n"))
    rc = cli.main(["clean", "--category", "duplicate", "--apply",
                   "--backup-dir", str(tmp_path / "bk")])
    assert rc == 0
    assert (tmp_path / "bk" / "efibootmgr.pre.txt").exists()
    assert (tmp_path / "bk" / "actions.log").exists()
    assert (tmp_path / "nvram.log").exists()


# ── Every device-path form efibootmgr printed on real machines ────────────────

FIX = HERE.parent.parent.parent / "tests" / "fixtures" / "small" / "nvram-clone384"


def _fx(name: str) -> str:
    return (FIX / f"efibootmgr-v-{name}.txt").read_text()


def _loaders(nv):
    return {e.num: (e.loader_state, e.loader_path, e.part_guid) for e in nv.entries}


def test_real_clone_output_gives_loader_paths():
    # clone 384 printed HD(...)/\EFI\debian\shimx64.efi plus dp: lines, no File(...)
    nv = model.parse_efibootmgr(_fx("clone384"))
    got = _loaders(nv)
    assert got["0003"] == ("known", "\\EFI\\debian\\shimx64.efi", "d6c9cd10-8cc7-4904-a071-ad94798cb9ad")
    assert got["0004"][1] == "\\EFI\\LamBoot\\shimx64.efi"
    assert got["0006"][1] == "\\EFI\\ghost\\ghostx64.efi"
    assert got["0000"][0] == "none" and got["0002"][0] == "none"


def test_real_clone_duplicate_is_found():
    nv = model.parse_efibootmgr(_fx("clone384"))
    cands = model.classify(nv, (model.CAT_DUPLICATE,))
    assert [(c.num, c.keep_num) for c in cands] == [("0005", "0003")]


def test_every_printed_form_reads_the_same_loaders():
    base = _loaders(model.parse_efibootmgr(_fx("clone384")))
    for form in ("file-form", "text-only"):
        assert _loaders(model.parse_efibootmgr(_fx(form))) == base, form


def test_hex_lines_win_over_a_misleading_text_path():
    text = ("BootCurrent: 0001\nBootOrder: 0001\n"
            "Boot0001* x\tHD(1,GPT,d6c9cd10-8cc7-4904-a071-ad94798cb9ad,0x800,0x1e8000)/\\EFI\\wrong\\y.efi\n"
            "      dp: 04 01 2a 00 01 00 00 00 00 08 00 00 00 00 00 00 00 80 1e 00 00 00 00 00 10 cd c9 d6 c7 8c 04 49 a0 71 ad 94 79 8c b9 ad 02 02 / "
            "04 04 34 00 5c 00 45 00 46 00 49 00 5c 00 64 00 65 00 62 00 69 00 61 00 6e 00 5c 00 73 00 68 00 69 00 6d 00 78 00 36 00 34 00 2e 00 65 00 66 00 69 00 00 00 / 7f ff 04 00\n")
    e = model.parse_efibootmgr(text).entries[0]
    assert e.loader_path == "\\EFI\\debian\\shimx64.efi"


def test_bare_path_and_pci_prefixed_forms():
    arch = model.parse_efibootmgr(_fx("bare-path")).by_num("0000")
    assert (arch.loader_state, arch.loader_path, arch.part_guid) == ("known", "\\EFI\\arch\\grubx64.efi", "")
    lam = model.parse_efibootmgr(_fx("bare-path")).by_num("0004")
    assert lam.part_nr == "3" and lam.part_guid == "8ba5b119-fbdc-45f8-9c3f-9a0f999ff49e"
    pci = model.parse_efibootmgr(_fx("pci-prefixed"))
    assert pci.by_num("0007").loader_path == "\\EFI\\debian\\shimx64.efi"
    assert pci.by_num("0007").part_guid == "d6c9cd10-8cc7-4904-a071-ad94798cb9ad"
    # network and auto-created disk entries name no file at all
    assert pci.by_num("0005").loader_state == "none"
    assert pci.by_num("0002").loader_state == "none"


def test_a_path_that_cant_be_read_is_unknown_and_never_a_duplicate_or_dead():
    nv = model.parse_efibootmgr(_fx("unknown-form"))
    e = nv.by_num("0005")
    assert e.loader_state == "unknown" and e.loader_path == ""
    esps = model.EspSet({"d6c9cd10-8cc7-4904-a071-ad94798cb9ad": {"efi"}})
    cands, notes = model.classify_with_notes(nv, model.ALL_CATEGORIES, {"d6c9cd10-8cc7-4904-a071-ad94798cb9ad",
                                                                       "c506e6ed-944d-45b5-a56e-ecf04af7658a"}, esps)
    assert "0005" not in {c.num for c in cands}
    assert any("Boot0005" in n and "can't be determined" in n for n in notes)


def test_damaged_hex_falls_back_to_the_text():
    assert model.decode_device_path("04 04 30 00 5c") is None
    assert model.decode_device_path("zz") is None
    text = "BootOrder: 0001\nBoot0001* x\tHD(1,GPT,aa,0x1,0x1)/\\EFI\\q\\q.efi\n      dp: 04 04 30\n"
    assert model.parse_efibootmgr(text).entries[0].loader_path == "\\EFI\\q\\q.efi"


def test_mbr_partition_identity_matches_lsblk_partuuid():
    text = ("BootOrder: 0001\nBoot0001* old\tHD(2,MBR,0x1234abcd,0x800,0x1000)/File(\\EFI\\x\\x.efi)\n")
    e = model.parse_efibootmgr(text).entries[0]
    assert e.part_guid == "1234abcd-02" and e.part_nr == "2"


# ── dead-os (08 item 7) ───────────────────────────────────────────────────────

ESP1 = "d6c9cd10-8cc7-4904-a071-ad94798cb9ad"
ESP2 = "11111111-2222-3333-4444-555555555555"
DEAD = (
    "BootCurrent: 0004\nBootOrder: 0004,0003\n"
    f"Boot0003* fedora\tHD(1,GPT,{ESP1},0x800,0x1000)/File(\\EFI\\fedora\\shimx64.efi)\n"
    f"Boot0004* LamBoot\tHD(1,GPT,{ESP1},0x800,0x1000)/File(\\EFI\\LamBoot\\lambootx64.efi)\n"
    f"Boot0005* ubuntu\tHD(1,GPT,{ESP1},0x800,0x1000)/File(\\EFI\\ubuntu\\shimx64.efi)\n"
    f"Boot0006* arch\tHD(1,GPT,{ESP2},0x800,0x1000)/File(\\EFI\\arch\\grubx64.efi)\n"
)


def _esps(**trees):
    return model.EspSet({k.lower(): v for k, v in trees.items()})


def test_dead_os_vendor_directory_gone_from_every_esp():
    nv = model.parse_efibootmgr(DEAD)
    esps = model.EspSet({ESP1: {"efi", "efi/lamboot", "efi/lamboot/lambootx64.efi", "efi/ubuntu",
                                "efi/ubuntu/shimx64.efi"},
                         ESP2: {"efi", "efi/arch", "efi/arch/grubx64.efi"}})
    cands = model.classify(nv, (model.CAT_DEAD_OS,), {ESP1, ESP2}, esps)
    assert [(c.num, c.removable) for c in cands] == [("0003", True)]
    assert "\\EFI\\fedora\\" in cands[0].reason and "absent from every ESP" in cands[0].reason


def test_dead_os_moved_directory_is_info_only():
    nv = model.parse_efibootmgr(DEAD)
    esps = model.EspSet({ESP1: {"efi", "efi/lamboot", "efi/lamboot/lambootx64.efi"},
                         ESP2: {"efi", "efi/fedora", "efi/fedora/shimx64.efi"}})
    cands = model.classify(nv, (model.CAT_DEAD_OS,), {ESP1, ESP2}, esps)
    moved = [c for c in cands if c.num == "0003"]
    assert len(moved) == 1 and moved[0].removable is False and "another ESP" in moved[0].reason


def test_dead_os_leaves_an_entry_whose_vendor_dir_is_still_on_its_esp():
    nv = model.parse_efibootmgr(DEAD)
    esps = model.EspSet({ESP1: {"efi", "efi/fedora", "efi/ubuntu", "efi/ubuntu/shimx64.efi",
                                "efi/lamboot", "efi/lamboot/lambootx64.efi"},
                         ESP2: {"efi", "efi/arch", "efi/arch/grubx64.efi"}})
    assert model.classify(nv, (model.CAT_DEAD_OS,), {ESP1, ESP2}, esps) == []


def test_dead_os_never_proposes_a_protected_entry_and_skips_without_esps():
    nv = model.parse_efibootmgr(DEAD.replace("BootOrder: 0004,0003", "BootOrder: 0003,0004"))
    esps = model.EspSet({ESP1: {"efi"}, ESP2: {"efi"}})
    cands = model.classify(nv, (model.CAT_DEAD_OS,), {ESP1, ESP2}, esps)
    assert "0003" not in {c.num for c in cands} and "0004" not in {c.num for c in cands}
    assert model.classify(nv, (model.CAT_DEAD_OS,), {ESP1, ESP2}, None) == []


def test_dead_os_needs_the_entrys_partition_to_be_a_read_esp():
    nv = model.parse_efibootmgr(DEAD)
    esps = model.EspSet({ESP2: {"efi"}})  # ESP1 couldn't be read at all
    cands, notes = model.classify_with_notes(nv, (model.CAT_DEAD_OS,), {ESP1, ESP2}, esps)
    assert not any(c.num in ("0003", "0005") for c in cands)
    assert any("dead-os not evaluated" in n for n in notes)


# ── Without lsblk the partitions are "not known", never "stale" ───────────────

def test_dangling_is_skipped_when_partitions_are_unknown(monkeypatch, capsys):
    monkeypatch.setattr(cli, "_read_live", lambda: _fx("clone384"))
    monkeypatch.setattr(cli, "_present_partuuids", lambda: None)
    rc = cli.main(["inventory", "--json"])
    out = json.loads(capsys.readouterr().out)
    assert rc == 0
    assert not any(f["id"] in ("nvram.dangling", "nvram.dead-os") for f in out["findings"])
    skipped = [f for f in out["findings"] if f["id"] == "nvram.category_skipped"]
    assert {f["context"]["category"] for f in skipped} == {"dangling", "dead-os"}
    assert out["data"]["skipped"][0]["reason"]


def test_present_partuuids_is_none_without_lsblk_or_with_an_empty_answer(monkeypatch):
    def missing(*a, **k):
        raise FileNotFoundError("lsblk")
    monkeypatch.setattr(cli.subprocess, "run", missing)
    assert cli._present_partuuids() is None and "isn't installed" in cli._PARTITION_PROBLEM
    empty = lambda *a, **k: type("R", (), {"returncode": 0, "stdout": "\n\n", "stderr": ""})()
    monkeypatch.setattr(cli.subprocess, "run", empty)
    assert cli._present_partuuids() is None and "no partition" in cli._PARTITION_PROBLEM
    failed = lambda *a, **k: type("R", (), {"returncode": 32, "stdout": "", "stderr": ""})()
    monkeypatch.setattr(cli.subprocess, "run", failed)
    assert cli._present_partuuids() is None


def test_clean_naming_a_category_it_cant_evaluate_exits_7(monkeypatch, capsys):
    monkeypatch.setattr(cli, "_read_live", lambda: _fx("clone384"))
    monkeypatch.setattr(cli, "_present_partuuids", lambda: None)
    rc = cli.main(["clean", "--category", "dangling"])
    assert rc == 7
    assert "can't evaluate dangling" in capsys.readouterr().err


def test_clean_without_a_category_skips_what_it_cant_check_and_says_so(monkeypatch, capsys):
    monkeypatch.setattr(cli, "_read_live", lambda: _fx("clone384"))
    monkeypatch.setattr(cli, "_present_partuuids", lambda: None)
    rc = cli.main(["clean"])
    out = capsys.readouterr().out
    assert rc == 0
    assert "not evaluated: dangling" in out and "would delete Boot0005 [duplicate]" in out
    assert "Boot0003 [dangling]" not in out and "Boot0006" not in out


# ── clean --apply: asks, backs up first, then changes ────────────────────────

class _Efibootmgr:
    """Records every efibootmgr call; `live` is what efibootmgr -v prints next."""

    def __init__(self, tmp_path, live):
        self.calls = []
        self.live = list(live)
        self.tmp = tmp_path
        self.fail = {}      # an efibootmgr option -> the error text that call returns with status 1

    def read_live(self):
        return self.live.pop(0) if len(self.live) > 1 else self.live[0]

    def run(self, argv, **kw):
        self.calls.append(list(argv))
        # the backup must exist before the first change
        if "-B" in argv or "-C" in argv or "-o" in argv:
            self.at_change = sorted(p.name for p in (self.tmp / "bk").glob("*")) if (self.tmp / "bk").exists() else []
        for opt, text in self.fail.items():
            if opt in argv:
                return type("R", (), {"returncode": 1, "stdout": "", "stderr": text})()
        return type("R", (), {"returncode": 0, "stdout": "", "stderr": ""})()


def _as_root(monkeypatch, tmp_path, live, stdin):
    fake = _Efibootmgr(tmp_path, live)
    monkeypatch.setattr(cli, "_read_live", fake.read_live)
    monkeypatch.setattr(cli, "_present_partuuids", lambda: None)
    monkeypatch.setattr(cli, "_is_root", lambda: True)
    monkeypatch.setattr(cli.subprocess, "run", fake.run)
    monkeypatch.setattr(cli, "_LOG", tmp_path / "nvram.log")
    monkeypatch.setattr(cli.runlock, "lock_path", lambda: str(tmp_path / "lock"))
    cli.runlock.release()
    monkeypatch.setattr(cli.sys, "stdin", io.StringIO(stdin))
    # These tests are about the prompt a person at a terminal sees; the run with
    # no terminal is in test_nvram_noterminal.py.
    monkeypatch.setattr(cli, "_stdin_is_terminal", lambda: True)
    return fake


class _NoStdin:
    """Standard input that fails the test if anything reads it."""
    def readline(self, *a):
        raise AssertionError("the tool read standard input although --yes answered")
    read = readline


def test_clean_apply_without_the_typed_word_changes_nothing(monkeypatch, tmp_path, capsys):
    fake = _as_root(monkeypatch, tmp_path, [_fx("clone384")], "")
    rc = cli.main(["clean", "--category", "duplicate", "--apply", "--backup-dir", str(tmp_path / "bk")])
    assert rc == 5
    assert fake.calls == []
    assert not (tmp_path / "bk").exists()
    assert "Boot0005" in capsys.readouterr().err


def test_clean_apply_yes_runs_without_reading_stdin(monkeypatch, tmp_path, capsys):
    fake = _as_root(monkeypatch, tmp_path, [_fx("clone384")], "")
    monkeypatch.setattr(cli.sys, "stdin", _NoStdin())
    rc = cli.main(["clean", "--category", "duplicate", "--apply", "--yes", "--backup-dir", str(tmp_path / "bk")])
    assert rc == 0
    assert fake.calls == [["efibootmgr", "-b", "0005", "-B"]]
    assert (tmp_path / "bk" / "efibootmgr.pre.txt").read_text() == _fx("clone384")
    assert "confirmation given by --yes" in capsys.readouterr().err


def test_clean_apply_short_y_is_the_same_as_yes(monkeypatch, tmp_path):
    fake = _as_root(monkeypatch, tmp_path, [_fx("clone384")], "")
    monkeypatch.setattr(cli.sys, "stdin", _NoStdin())
    assert cli.main(["-y", "clean", "--category", "duplicate", "--apply", "--backup-dir", str(tmp_path / "bk")]) == 0
    assert fake.calls == [["efibootmgr", "-b", "0005", "-B"]]


def test_clean_apply_force_alone_doesnt_answer(monkeypatch, tmp_path):
    fake = _as_root(monkeypatch, tmp_path, [_fx("clone384")], "")
    rc = cli.main(["clean", "--category", "duplicate", "--apply", "--force", "--backup-dir", str(tmp_path / "bk")])
    assert rc == 5
    assert fake.calls == []


def test_clean_apply_yes_still_refuses_without_root_and_under_the_lock(monkeypatch, tmp_path):
    fake = _as_root(monkeypatch, tmp_path, [_fx("clone384")], "")
    monkeypatch.setattr(cli, "_is_root", lambda: False)
    assert cli.main(["clean", "--category", "duplicate", "--apply", "--yes"]) == 7
    assert fake.calls == []


def test_clean_yes_under_dry_run_changes_nothing_and_reads_nothing(monkeypatch, tmp_path):
    fake = _as_root(monkeypatch, tmp_path, [_fx("clone384")], "")
    monkeypatch.setattr(cli.sys, "stdin", _NoStdin())
    assert cli.main(["clean", "--category", "duplicate", "--apply", "--yes", "--dry-run"]) == 0
    assert fake.calls == []
    assert not (tmp_path / "bk").exists()


def test_clean_apply_with_the_word_backs_up_before_the_first_change(monkeypatch, tmp_path):
    fake = _as_root(monkeypatch, tmp_path, [_fx("clone384")], "clean\n")
    rc = cli.main(["clean", "--category", "duplicate", "--apply", "--backup-dir", str(tmp_path / "bk")])
    assert rc == 0
    assert fake.calls == [["efibootmgr", "-b", "0005", "-B"]]
    assert {"SUCCESS.flag", "MANIFEST.json", "SHA256SUMS", "nvram-efibootmgr.txt"} <= set(fake.at_change)
    assert (tmp_path / "bk" / "efibootmgr.pre.txt").read_text() == _fx("clone384")
    assert oct((tmp_path / "bk").stat().st_mode & 0o777) == "0o700"


def test_a_backup_that_cant_be_written_ends_the_run_with_4_and_changes_nothing(monkeypatch, tmp_path):
    fake = _as_root(monkeypatch, tmp_path, [_fx("clone384")], "clean\n")
    (tmp_path / "bk").mkdir(mode=0o700)
    (tmp_path / "bk" / "efibootmgr.pre.txt").write_text("an earlier backup")
    rc = cli.main(["clean", "--category", "duplicate", "--apply", "--backup-dir", str(tmp_path / "bk")])
    assert rc == 4
    assert fake.calls == []
    assert (tmp_path / "bk" / "efibootmgr.pre.txt").read_text() == "an earlier backup"


def test_clean_apply_refuses_while_another_run_holds_the_lock(monkeypatch, tmp_path, capsys):
    import fcntl
    fake = _as_root(monkeypatch, tmp_path, [_fx("clone384")], "clean\n")
    holder = open(tmp_path / "lock", "w")
    fcntl.flock(holder, fcntl.LOCK_EX)
    holder.write("pid 99, lamboot-repair\n"); holder.flush()
    try:
        rc = cli.main(["clean", "--category", "duplicate", "--apply", "--backup-dir", str(tmp_path / "bk")])
    finally:
        holder.close()
    assert rc == 8
    assert fake.calls == []
    assert "lamboot-repair" in capsys.readouterr().err


def test_clean_apply_dry_run_asks_nothing_and_changes_nothing(monkeypatch, tmp_path):
    fake = _as_root(monkeypatch, tmp_path, [_fx("clone384")], "")
    rc = cli.main(["clean", "--category", "duplicate", "--apply", "--dry-run"])
    assert rc == 0 and fake.calls == []


# ── restore: right backup, original place in BootOrder ───────────────────────

def test_order_after_restore_puts_each_entry_back_where_it_was():
    f = model.order_after_restore
    assert f(["0004", "0003", "0002", "0000"], ["0004", "0002", "0000"], ["0003"]) == ["0004", "0003", "0002", "0000"]
    assert f(["0003", "0004"], ["0004"], ["0003"]) == ["0003", "0004"]          # it was first: first again
    assert f(["0004", "0003", "0005"], ["0004"], ["0003", "0005"]) == ["0004", "0003", "0005"]
    assert f(["0004"], ["0004", "0009"], ["0003"]) == ["0004", "0009"]          # it wasn't in the order: not added
    assert f(["0004", "0003"], ["0004", "0003"], ["0003"]) == ["0004", "0003"]  # already there


def test_restore_plan_names_what_it_cant_recreate():
    unknown = model.parse_efibootmgr(_fx("unknown-form"))
    current = model.parse_efibootmgr("BootOrder: 0004\n")
    plan = model.restore_plan(unknown, current)
    assert "0005" not in {e.num for e in plan.entries}
    assert [e.num for e, why in plan.skipped if "can't be determined" in why] == ["0005"]
    # firmware entries never come back through efibootmgr -C
    assert not any(e.is_firmware for e, _ in plan.skipped)


def test_latest_backup_is_the_newest_by_timestamp_across_tools(tmp_path):
    def mk(name, listing=None):
        d = tmp_path / name
        d.mkdir(mode=0o700)
        if listing:
            (d / listing).write_text("BootOrder: 0001\n")
        return d
    mk("lamboot-nvram-2026-12-24T10-00-00-aaaaaa", "nvram-efibootmgr.txt")
    newer_doctor = mk("lamboot-doctor-2026-12-25T10-00-00-bbbbbb", "nvram-efibootmgr.txt")
    mk("lamboot-doctor-2026-12-26T10-00-00-cccccc")                       # no listing: skipped
    assert backup.latest(tmp_path) == newer_doctor
    older_doctor = tmp_path / "lamboot-doctor-2026-12-25T10-00-00-bbbbbb"
    import shutil
    shutil.rmtree(older_doctor)
    mk("lamboot-doctor-2026-01-01T00-00-00-dddddd", "nvram-efibootmgr.txt")
    assert backup.latest(tmp_path).name.startswith("lamboot-nvram-2026-12-24")


def test_latest_backup_skips_an_unfinished_one_and_one_others_can_write(tmp_path):
    bad = tmp_path / "lamboot-nvram-2026-12-30T10-00-00-aaaaaa"
    bad.mkdir(mode=0o700)
    (bad / "nvram-efibootmgr.txt").write_text("x")
    (bad / "MANIFEST.json").write_text("{}")           # a manifest without SUCCESS.flag: unfinished
    open_dir = tmp_path / "lamboot-nvram-2026-12-31T10-00-00-aaaaaa"
    open_dir.mkdir()
    open_dir.chmod(0o777)
    (open_dir / "nvram-efibootmgr.txt").write_text("x")
    assert backup.latest(tmp_path) is None


def _restore_setup(monkeypatch, tmp_path, stdin):
    """A backup holding the clone 384 listing, a live state that lost Boot0003,
    a fake efibootmgr, and a root session. Returns (fake, backup dir)."""
    bk = tmp_path / "old"
    bk.mkdir(mode=0o700)
    (bk / "efibootmgr.pre.txt").write_text(_fx("clone384"))
    out, skip = [], False
    for l in _fx("clone384").replace("BootOrder: 0004,0003,0002,0000,0001,0006,0005",
                                    "BootOrder: 0004,0002,0000,0001,0006,0005").splitlines():
        if l.startswith("Boot0003"):
            skip = True
            continue
        if skip and l.startswith("      "):
            continue
        skip = False
        out.append(l)
    current_missing_0003 = "\n".join(out) + "\n"
    created = current_missing_0003  # -C leaves BootOrder alone
    fake = _as_root(monkeypatch, tmp_path, [current_missing_0003, current_missing_0003, created], stdin)
    monkeypatch.setattr(cli, "_disk_for_partuuid", lambda u: ("/dev/sda", "1"))
    monkeypatch.setenv("LAMBOOT_BACKUP_ROOT", str(tmp_path / "root"))
    (tmp_path / "root").mkdir(mode=0o700)
    return fake, bk


def test_restore_recreates_with_C_and_sets_the_order_once(monkeypatch, tmp_path, capsys):
    fake, bk = _restore_setup(monkeypatch, tmp_path, "restore\n")
    rc = cli.main(["restore", "--apply", "--backup-dir", str(bk)])
    assert rc == 0
    creates = [c for c in fake.calls if "-C" in c or "-c" in c]
    assert creates == [["efibootmgr", "-C", "-b", "0003", "-d", "/dev/sda", "-p", "1",
                        "-l", "\\EFI\\debian\\shimx64.efi", "-L", "debian"]]
    orders = [c for c in fake.calls if "-o" in c]
    assert orders == [["efibootmgr", "-o", "0004,0003,0002,0000,0001,0006,0005"]]


def test_restore_apply_yes_runs_without_reading_stdin(monkeypatch, tmp_path, capsys):
    fake, bk = _restore_setup(monkeypatch, tmp_path, "")
    monkeypatch.setattr(cli.sys, "stdin", _NoStdin())
    rc = cli.main(["restore", "--apply", "--yes", "--backup-dir", str(bk)])
    assert rc == 0
    assert [c for c in fake.calls if "-C" in c]
    assert "confirmation given by --yes" in capsys.readouterr().err


def test_restore_apply_without_yes_or_the_word_changes_nothing(monkeypatch, tmp_path):
    fake, bk = _restore_setup(monkeypatch, tmp_path, "")
    assert cli.main(["restore", "--apply", "--backup-dir", str(bk)]) == 5
    assert cli.main(["restore", "--apply", "--force", "--backup-dir", str(bk)]) == 5
    assert fake.calls == []


def test_restore_yes_under_dry_run_changes_nothing(monkeypatch, tmp_path):
    fake, bk = _restore_setup(monkeypatch, tmp_path, "")
    monkeypatch.setattr(cli.sys, "stdin", _NoStdin())
    assert cli.main(["restore", "--apply", "--yes", "--dry-run", "--backup-dir", str(bk)]) == 0
    assert fake.calls == []


def test_restore_without_a_backup_dir_reads_the_newest_listing_not_a_doctor_dir_without_one(monkeypatch, tmp_path, capsys):
    root = tmp_path / "root"
    root.mkdir()
    good = root / "lamboot-nvram-2026-12-24T10-00-00-aaaaaa"
    good.mkdir(mode=0o700)
    (good / "efibootmgr.pre.txt").write_text(_fx("clone384"))
    empty_doctor = root / "lamboot-doctor-2026-12-25T10-00-00-bbbbbb"
    empty_doctor.mkdir(mode=0o700)
    monkeypatch.setenv("LAMBOOT_BACKUP_ROOT", str(root))
    monkeypatch.setattr(cli, "_read_live", lambda: _fx("clone384"))
    rc = cli.main(["restore"])
    assert rc == 3
    assert str(good) in capsys.readouterr().out


# ── flags and usage errors ───────────────────────────────────────────────────

def test_global_flags_work_before_and_after_the_subcommand(monkeypatch, capsys):
    monkeypatch.setattr(cli, "_read_live", lambda: _fx("clone384"))
    monkeypatch.setattr(cli, "_present_partuuids", lambda: None)
    for argv in (["--json", "inventory"], ["inventory", "--json"], ["-q", "--no-color", "inventory", "--json", "-v"]):
        assert cli.main(argv) == 0
        assert json.loads(capsys.readouterr().out)["tool"] == "lamboot-nvram"
    assert cli.main(["clean", "--dry-run", "--yes", "--force", "-q", "--category", "duplicate"]) == 0
    capsys.readouterr()


def test_usage_errors_exit_1_and_offline_is_refused_with_6(monkeypatch, capsys):
    import pytest
    with pytest.raises(SystemExit) as e:
        cli.main(["clean", "--bogus"])
    assert e.value.code == 1
    with pytest.raises(SystemExit) as e:
        cli.main(["clean", "--category", "bogus"])
    assert e.value.code == 1
    assert cli.main(["inventory", "--offline", "/dev/sdz"]) == 6
    assert cli.main([]) == 1


def test_dead_os_is_a_category_the_cli_runs(monkeypatch, tmp_path, capsys):
    monkeypatch.setattr(cli, "_read_live", lambda: DEAD)
    monkeypatch.setattr(cli, "_present_partuuids", lambda: {ESP1, ESP2})
    monkeypatch.setattr(cli, "_read_esps", lambda: (model.EspSet({ESP1: {"efi", "efi/lamboot"}, ESP2: {"efi", "efi/arch", "efi/arch/grubx64.efi"}}), ""))
    rc = cli.main(["clean", "--category", "dead-os", "--json"])
    out = json.loads(capsys.readouterr().out)
    assert rc == 0 and out["data"]["would_remove"] == ["0003", "0005"]
    f = [x for x in out["findings"] if x["id"] == "nvram.dead-os"][0]
    assert "absent from every ESP" in f["message"]
    assert f["remediation"]["doc_url"].endswith("/nvram.dead-os/")


# ── reading the ESPs (dead-os) ───────────────────────────────────────────────

def _lsblk(monkeypatch, text, rc=0):
    monkeypatch.setattr(esp_scan.subprocess, "run",
                        lambda *a, **k: type("R", (), {"returncode": rc, "stdout": text, "stderr": ""})())


def test_a_mounted_esp_is_walked_in_place_case_folded(monkeypatch, tmp_path):
    (tmp_path / "EFI" / "Fedora").mkdir(parents=True)
    (tmp_path / "EFI" / "Fedora" / "SHIMX64.EFI").write_text("x")
    _lsblk(monkeypatch, f'NAME="sda1" PARTUUID="AAAA-1" PARTTYPE="{esp_scan.ESP_PARTTYPE.upper()}" MOUNTPOINT="{tmp_path}"\n'
                        'NAME="sda2" PARTUUID="bbbb" PARTTYPE="0fc63daf" MOUNTPOINT="/"\n')
    esps, why = esp_scan.read_esps()
    assert why == ""
    assert esps.has_file("aaaa-1", "\\EFI\\fedora\\shimx64.efi")
    assert esps.vendor_dir_anywhere("FEDORA") and not esps.vendor_dir_anywhere("debian")
    assert not esps.reads_partition("bbbb")


def test_an_unreadable_esp_makes_the_whole_scan_not_evaluated(monkeypatch, tmp_path):
    locked = tmp_path / "locked"
    (locked / "EFI").mkdir(parents=True)
    (locked / "EFI").chmod(0)
    try:
        if os.access(locked / "EFI", os.R_OK):
            return  # running as root: a mode-0 directory is still readable
        _lsblk(monkeypatch, f'NAME="sda1" PARTUUID="a" PARTTYPE="{esp_scan.ESP_PARTTYPE}" MOUNTPOINT="{locked}"\n')
        esps, why = esp_scan.read_esps()
        assert esps is None and "can't be read" in why
    finally:
        (locked / "EFI").chmod(0o700)


def test_an_unmounted_esp_is_read_through_a_private_read_only_mount(monkeypatch):
    calls = []

    def run(argv, **k):
        calls.append(list(argv))
        if argv[0] == "lsblk":
            return type("R", (), {"returncode": 0, "stderr": "", "stdout":
                f'NAME="sdb1" PARTUUID="cc" PARTTYPE="{esp_scan.ESP_PARTTYPE}" MOUNTPOINT=""\n'})()
        return type("R", (), {"returncode": 0, "stderr": "", "stdout": "EFI\nEFI/Debian\nEFI/Debian/shimx64.efi\n"})()
    monkeypatch.setattr(esp_scan.subprocess, "run", run)
    monkeypatch.setattr(esp_scan.os, "geteuid", lambda: 0)
    monkeypatch.setattr(esp_scan.shutil, "which", lambda n: "/usr/bin/" + n)
    esps, why = esp_scan.read_esps()
    assert esps.has_file("cc", "EFI/debian/shimx64.efi")
    un = calls[1]
    assert un[:5] == ["unshare", "--mount", "--propagation", "private", "--"]
    assert "ro,nosuid,nodev,noexec" in un[7] and un[9] == "/dev/sdb1"


def test_an_unmounted_esp_needs_root_and_no_esp_is_not_evaluated(monkeypatch):
    _lsblk(monkeypatch, f'NAME="sdb1" PARTUUID="cc" PARTTYPE="{esp_scan.ESP_PARTTYPE}" MOUNTPOINT=""\n')
    monkeypatch.setattr(esp_scan.os, "geteuid", lambda: 1000)
    esps, why = esp_scan.read_esps()
    assert esps is None and "needs root" in why
    _lsblk(monkeypatch, 'NAME="sda2" PARTUUID="b" PARTTYPE="0fc63daf" MOUNTPOINT="/"\n')
    assert esp_scan.read_esps() == (None, "no ESP partition was found")


# ── the Python backup and lock twins ─────────────────────────────────────────

def test_save_listing_makes_a_verified_private_directory(tmp_path):
    d = backup.save_listing("BootOrder: 0001\n", explicit_dir=str(tmp_path / "b"), tool_version="9", command="lamboot-nvram clean")
    assert oct(d.stat().st_mode & 0o777) == "0o700" and backup.verify(d)
    manifest = json.loads((d / "MANIFEST.json").read_text())
    assert manifest["command"] == "lamboot-nvram clean" and manifest["tool"] == "nvram"
    (d / "nvram-efibootmgr.txt").write_text("tampered")
    assert not backup.verify(d)


def test_save_listing_never_overwrites_and_refuses_unsafe_directories(tmp_path):
    import pytest
    d = backup.save_listing("x", explicit_dir=str(tmp_path / "b"), tool_version="9", command="c")
    with pytest.raises(backup.BackupFailed, match="already holds a backup"):
        backup.save_listing("y", explicit_dir=str(d), tool_version="9", command="c")
    for bad, why in ((str(tmp_path / "rel" / ".." / "x"), None), ("relative", "not an absolute")):
        with pytest.raises(backup.BackupFailed):
            backup.save_listing("y", explicit_dir=bad, tool_version="9", command="c")
    link = tmp_path / "link"
    link.symlink_to(tmp_path)
    with pytest.raises(backup.BackupFailed, match="symlink"):
        backup.save_listing("y", explicit_dir=str(link), tool_version="9", command="c")
    shared = tmp_path / "shared"
    shared.mkdir()
    shared.chmod(0o755)
    with pytest.raises(backup.BackupFailed, match="0700"):
        backup.save_listing("y", explicit_dir=str(shared), tool_version="9", command="c")


def test_a_failed_backup_removes_what_it_made(monkeypatch, tmp_path):
    import pytest
    monkeypatch.setattr(backup, "verify", lambda d: False)
    with pytest.raises(backup.BackupFailed):
        backup.save_listing("x", explicit_dir=str(tmp_path / "b"), tool_version="9", command="c")
    assert not (tmp_path / "b").exists()


def test_a_bare_double_dash_ends_the_options(monkeypatch, capsys):
    import pytest
    monkeypatch.setattr(cli, "_read_live", lambda: _fx("clone384"))
    monkeypatch.setattr(cli, "_present_partuuids", lambda: None)
    assert cli.main(["inventory", "--"]) == 0
    capsys.readouterr()
    with pytest.raises(SystemExit) as e:
        cli.main(["inventory", "--", "--json"])
    assert e.value.code == 1


def test_default_backup_is_the_toolkits_own_in_the_shared_root(monkeypatch, tmp_path):
    from lamboot_toolkit import backup as toolkit_backup
    root = tmp_path / "root"
    root.mkdir(mode=0o700)
    monkeypatch.setenv("LAMBOOT_BACKUP_ROOT", str(root))
    d = backup.save_listing("BootOrder: 0001\n", explicit_dir=None, tool_version="9", command="lamboot-nvram clean")
    assert d.parent == root and d.name.startswith("lamboot-nvram-")
    assert toolkit_backup.dir_validate(d, root) and toolkit_backup.verify(d)
    assert (d / "nvram-efibootmgr.txt").read_text() == (d / "efibootmgr.pre.txt").read_text() == "BootOrder: 0001\n"
    assert json.loads((d / "MANIFEST.json").read_text())["tool"] == "nvram"
    assert backup.latest(root) == d


def test_an_exact_backup_dir_keeps_the_released_meaning(tmp_path):
    d = backup.save_listing("x", explicit_dir=str(tmp_path / "exact"), tool_version="9", command="c")
    assert d == tmp_path / "exact" and (d / "efibootmgr.pre.txt").read_text() == "x"


# ── a change that fails says which entry and why ─────────────────────────────

def test_restore_says_which_entry_failed_and_why_in_text(monkeypatch, tmp_path, capsys):
    fake, bk = _restore_setup(monkeypatch, tmp_path, "")
    monkeypatch.setattr(cli, "_disk_for_partuuid", lambda u: (None, None))
    rc = cli.main(["restore", "--apply", "--yes", "--backup-dir", str(bk)])
    err = capsys.readouterr().err
    assert rc == 2
    assert "Boot0003" in err and "partition" in err and "isn't present" in err


def test_restore_json_carries_one_failed_finding_per_entry_with_the_reason(monkeypatch, tmp_path, capsys):
    fake, bk = _restore_setup(monkeypatch, tmp_path, "")
    monkeypatch.setattr(cli, "_disk_for_partuuid", lambda u: (None, None))
    rc = cli.main(["restore", "--apply", "--yes", "--json", "--backup-dir", str(bk)])
    doc = json.loads(capsys.readouterr().out)
    assert rc == 2
    failed = [f for f in doc["findings"] if f["id"] == "nvram.restore_failed"]
    assert [f["context"]["num"] for f in failed] == ["0003"]
    assert "isn't present" in failed[0]["message"]
    assert doc["data"]["failed"] == ["0003"]


def test_restore_efibootmgr_error_text_reaches_the_user(monkeypatch, tmp_path, capsys):
    fake, bk = _restore_setup(monkeypatch, tmp_path, "")
    fake.fail["-C"] = "efibootmgr: could not create Boot0003: No space left on device"
    rc = cli.main(["restore", "--apply", "--yes", "--backup-dir", str(bk)])
    assert rc == 2
    assert "No space left on device" in capsys.readouterr().err


def test_clean_says_which_removal_failed_and_why(monkeypatch, tmp_path, capsys):
    fake = _as_root(monkeypatch, tmp_path, [_fx("clone384")], "")
    fake.fail["-B"] = "efibootmgr: Could not delete Boot0005: Read-only file system"
    rc = cli.main(["clean", "--category", "duplicate", "--apply", "--yes", "--backup-dir", str(tmp_path / "bk")])
    assert rc == 2
    err = capsys.readouterr().err
    assert "Boot0005" in err and "Read-only file system" in err


def test_clean_json_carries_a_failed_finding_with_the_reason(monkeypatch, tmp_path, capsys):
    fake = _as_root(monkeypatch, tmp_path, [_fx("clone384")], "")
    fake.fail["-B"] = "efibootmgr: Could not delete Boot0005: Read-only file system"
    rc = cli.main(["clean", "--category", "duplicate", "--apply", "--yes", "--json", "--backup-dir", str(tmp_path / "bk")])
    doc = json.loads(capsys.readouterr().out)
    assert rc == 2
    failed = [f for f in doc["findings"] if f["id"] == "nvram.clean_failed"]
    assert [f["context"]["num"] for f in failed] == ["0005"]
    assert "Read-only file system" in failed[0]["message"]


def _with_stale_order():
    """The clone 384 listing with a number in BootOrder that no entry has."""
    return _fx("clone384").replace("BootOrder: 0004,", "BootOrder: 0009,0004,")


def test_clean_says_when_bootorder_could_not_be_changed(monkeypatch, tmp_path, capsys):
    fake = _as_root(monkeypatch, tmp_path, [_with_stale_order()], "")
    fake.fail["-o"] = "efibootmgr: Could not set BootOrder: Read-only file system"
    rc = cli.main(["clean", "--category", "orphan-bootorder", "--apply", "--yes", "--backup-dir", str(tmp_path / "bk")])
    assert any("-o" in c for c in fake.calls)
    assert rc == 2
    err = capsys.readouterr().err
    assert "BootOrder" in err and "Read-only file system" in err


def test_clean_json_carries_a_finding_when_bootorder_could_not_be_changed(monkeypatch, tmp_path, capsys):
    fake = _as_root(monkeypatch, tmp_path, [_with_stale_order()], "")
    fake.fail["-o"] = "efibootmgr: Could not set BootOrder: Read-only file system"
    rc = cli.main(["clean", "--category", "orphan-bootorder", "--apply", "--yes", "--json", "--backup-dir", str(tmp_path / "bk")])
    doc = json.loads(capsys.readouterr().out)
    assert rc == 2
    failed = [f for f in doc["findings"] if f["id"] == "nvram.clean_failed"]
    assert [f["context"]["target"] for f in failed] == ["BootOrder"]
    assert "Read-only file system" in failed[0]["message"]


def test_restore_json_carries_a_finding_when_bootorder_could_not_be_set(monkeypatch, tmp_path, capsys):
    fake, bk = _restore_setup(monkeypatch, tmp_path, "")
    fake.fail["-o"] = "efibootmgr: Could not set BootOrder: Read-only file system"
    rc = cli.main(["restore", "--apply", "--yes", "--json", "--backup-dir", str(bk)])
    doc = json.loads(capsys.readouterr().out)
    assert rc == 2
    failed = [f for f in doc["findings"] if f["id"] == "nvram.restore_failed"]
    assert [f["context"].get("target") for f in failed] == ["BootOrder"]
    assert "Read-only file system" in failed[0]["message"]


def test_clean_says_when_every_number_in_bootorder_is_stale(monkeypatch, tmp_path, capsys):
    listing = _fx("clone384").replace("BootOrder: 0004,0003,0002,0000,0001,0006,0005", "BootOrder: 0009,000A")
    fake = _as_root(monkeypatch, tmp_path, [listing], "")
    rc = cli.main(["clean", "--category", "orphan-bootorder", "--apply", "--yes", "--backup-dir", str(tmp_path / "bk")])
    assert not any("-o" in c for c in fake.calls)
    assert rc == 2
    assert "BootOrder wasn't changed" in capsys.readouterr().err


def test_load_option_data_is_what_follows_the_device_path():
    raw = bytes.fromhex("010000000400") + "x".encode("utf-16-le") + b"\0\0" + bytes.fromhex("7fff0400" "00ff41")
    assert model.load_option_data(raw) == "00ff41"


def test_restore_plan_finds_an_entry_by_what_it_starts_not_its_number():
    part = "HD(1,GPT,4912964d-2e2d-41fc-8fbc-0cce292dc5dd,0x9,0x1)/File(\\EFI\\%s.efi)\n"
    saved = model.parse_efibootmgr("Boot0004* a\t" + part % "a" + "Boot0005* b\t" + part % "b")
    now = model.parse_efibootmgr("Boot0004* b\t" + part % "b")
    plan = model.restore_plan(saved, now)
    assert plan.moved == {"0005": "0004", "0004": "0000"}
    assert [(e.num, e.label) for e in plan.entries] == [("0000", "a")]


def test_two_command_lines_on_one_kernel_are_not_duplicates():
    line = "Boot000%s* %s\tHD(1,GPT,4912964d-2e2d-41fc-8fbc-0cce292dc5dd,0x9,0x1)/\\vmlinuz.efi\n      dp: 04 01 2a 00\n    data: %s\n"
    two = model.parse_efibootmgr(line % (4, "normal", "72 00 6f 00") + line % (5, "single", "31 00"))
    assert len({e.target_key() for e in two.entries}) == 2
    same = model.parse_efibootmgr(line % (4, "a", "31 00") + line % (5, "b", "31 00"))
    assert len({e.target_key() for e in same.entries}) == 1


def test_an_entry_whose_options_cannot_be_read_is_not_a_duplicate():
    line = "Boot000%s* %s\tHD(1,GPT,4912964d-2e2d-41fc-8fbc-0cce292dc5dd,0x9,0x1)/File(\\vmlinuz.efi)r.o.\n"
    nv = model.parse_efibootmgr(line % (4, "a") + line % (5, "b"))
    cands, notes = model.classify_with_notes(nv, (model.CAT_DUPLICATE,))
    assert cands == []
    assert sum("wasn't compared" in n for n in notes) == 2


def test_the_duplicate_kept_is_bootcurrents_and_bootnext_stays():
    line = "Boot000%s* %s\tHD(1,GPT,4912964d-2e2d-41fc-8fbc-0cce292dc5dd,0x9,0x1)/File(\\a.efi)\n"
    text = "BootNext: 0006\nBootCurrent: 0005\nBootOrder: 0004,0005,0006,0007\n" + "".join(line % (n, n) for n in (4, 5, 6, 7))
    cands = model.classify(model.parse_efibootmgr(text), (model.CAT_DUPLICATE,))
    assert [(c.num, c.keep_num) for c in cands] == [("0007", "0005")]
