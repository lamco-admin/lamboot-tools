"""Tests for the host-side BLS writer (lamboot_toolkit.bls_writer).

Every test works on a copy of a fixture tree under tmp_path; nothing runs
guest code and nothing is written outside the temporary directory.
"""
from __future__ import annotations

import os
import pathlib
import shutil
import struct
import sys

import pytest

HERE = pathlib.Path(__file__).resolve()
sys.path.insert(0, str(HERE.parent.parent))  # tools/

from lamboot_toolkit import bls_writer as bw  # noqa: E402

FIX = HERE.parent.parent.parent / "tests" / "fixtures" / "small"
FIELDS = ("title", "version", "machine-id", "sort-key", "linux", "initrd", "options")


def stage_fixture(tmp_path, name):
    dest = tmp_path / name
    shutil.copytree(FIX / f"offline-root-{name}", dest, symlinks=True)
    return dest / "root", dest / "esp", dest / "expected"


def run(argv, capsys):
    rc = bw.main([str(a) for a in argv])
    return rc, capsys.readouterr().out


def parsed(path):
    fields, problems = bw.parse_entry_text(pathlib.Path(path).read_text())
    assert not [p for p in problems if "unknown key" not in p], problems
    return fields


def comparable(fields):
    out = {}
    for k, v in fields:
        if k in FIELDS:
            out.setdefault(k, []).append(v.strip())
    return out


def write_entries(tmp_path, capsys, root, esp, *extra):
    out = tmp_path / "stage"
    out.mkdir(exist_ok=True)
    rc, text = run(["write", "--root", root, "--esp", esp, "--out", out, *extra], capsys)
    return rc, text, out


EQUAL_CASES = [
    ("debian", "esp", "esp-boot-paths"),
    ("ubuntu", "esp", "esp-boot-paths"),
    ("opensuse", "esp", "esp-boot-paths"),
    ("arch", "esp", "esp-is-boot"),
    ("fedora-sdboot", "esp", "esp-token"),
    ("fedora-grub", "boot", "boot-bls"),
]


@pytest.mark.parametrize("name,home,layout", EQUAL_CASES)
def test_entries_equal_the_real_ones_field_by_field(tmp_path, capsys, name, home, layout):
    root, esp, expected = stage_fixture(tmp_path, name)
    rc, text, out = write_entries(tmp_path, capsys, root, esp)
    assert rc == 0, text
    assert f"LAYOUT\t{layout}" in text
    made = {}
    base = out / ("esp/loader/entries" if home == "esp" else "boot-loader/entries")
    for p in base.iterdir():
        made[p.name] = comparable(parsed(p))
    want = {p.name: comparable(parsed(p)) for p in expected.iterdir()}
    assert made.keys() == want.keys()
    for fname, fields in want.items():
        assert made[fname] == fields, fname


def test_the_generated_files_validate_and_install_clean(tmp_path, capsys):
    root, esp, _ = stage_fixture(tmp_path, "debian")
    rc, _, out = write_entries(tmp_path, capsys, root, esp)
    assert rc == 0
    rc, text = run(["validate", "--out", out, "--root", root, "--esp", esp], capsys)
    assert rc == 0, text
    rc, text = run(["install", "--out", out, "--esp", esp, "--root", root], capsys)
    assert rc == 0, text
    assert text.count("WROTE") == 2
    assert sorted(p.name for p in (esp / "loader/entries").iterdir()) == [
        "debian-6.19.10+deb14-amd64.conf", "debian-7.3.5+deb14-amd64.conf"]
    assert not [p for p in (esp / "loader/entries").iterdir() if p.name.startswith(".")]


def test_a_second_run_makes_no_duplicates(tmp_path, capsys):
    root, esp, _ = stage_fixture(tmp_path, "debian")
    _, _, out = write_entries(tmp_path, capsys, root, esp)
    run(["install", "--out", out, "--esp", esp, "--root", root], capsys)
    before = sorted((esp / "loader/entries").iterdir())
    contents = [p.read_bytes() for p in before]
    rc, text = run(["install", "--out", out, "--esp", esp, "--root", root], capsys)
    assert rc == 0 and text.count("UNCHANGED") == 2 and "WROTE" not in text
    out2 = tmp_path / "stage2"
    out2.mkdir()
    rc, text = run(["write", "--root", root, "--esp", esp, "--out", out2], capsys)
    assert rc == 3 and text.count("already covered") == 2
    assert not (out2 / "esp").exists()
    assert sorted((esp / "loader/entries").iterdir()) == before
    assert [p.read_bytes() for p in before] == contents


def test_an_entry_with_another_name_but_the_same_kernel_is_a_duplicate(tmp_path, capsys):
    root, esp, _ = stage_fixture(tmp_path, "debian")
    _, _, out = write_entries(tmp_path, capsys, root, esp)
    entries = esp / "loader/entries"
    entries.mkdir(parents=True)
    src = (out / "esp/loader/entries/debian-7.3.5+deb14-amd64.conf").read_text()
    (entries / "old-name.conf").write_text(src)
    rc, text = run(["install", "--out", out, "--esp", esp, "--root", root], capsys)
    assert rc == 0
    assert "DUPLICATE\tesp\told-name.conf" in text
    assert not (entries / "debian-7.3.5+deb14-amd64.conf").exists()


def test_a_uki_only_root_gets_no_type_1_entry(tmp_path, capsys):
    root, esp, _ = stage_fixture(tmp_path, "arch-uki")
    rc, text, out = write_entries(tmp_path, capsys, root, esp)
    assert rc == 3, text
    assert "boots through the UKI EFI/Linux/arch-linux.efi" in text
    assert not list(out.rglob("*.conf"))


def pe_with_uname(uname: bytes) -> bytes:
    pe = 0x80
    head = bytearray(pe + 24 + 0xE0 + 40)
    head[0:2] = b"MZ"
    struct.pack_into("<I", head, 0x3C, pe)
    head[pe:pe + 4] = b"PE\0\0"
    struct.pack_into("<H", head, pe + 6, 1)
    struct.pack_into("<H", head, pe + 20, 0xE0)
    sec = pe + 24 + 0xE0
    head[sec:sec + 8] = b".uname\0\0"
    struct.pack_into("<I", head, sec + 8, len(uname))
    struct.pack_into("<I", head, sec + 16, len(uname))
    struct.pack_into("<I", head, sec + 20, len(head))
    return bytes(head) + uname


def test_a_uki_is_matched_by_its_uname_section_not_its_name(tmp_path, capsys):
    root, esp, _ = stage_fixture(tmp_path, "arch-uki")
    (esp / "EFI/Linux/arch-linux.efi").unlink()
    (esp / "EFI/Linux/whatever.efi").write_bytes(pe_with_uname(b"7.3.10-arch1-1\0"))
    rc, text, out = write_entries(tmp_path, capsys, root, esp)
    assert rc == 3 and "whatever.efi" in text and not list(out.rglob("*.conf"))
    # A UKI for another kernel does not cover this one, and the missing initramfs stops the entry.
    (esp / "EFI/Linux/whatever.efi").write_bytes(pe_with_uname(b"1.2.3\0"))
    rc, text, out = write_entries(tmp_path, capsys, root, esp)
    assert rc == 3 and "no initramfs" in text and not list(out.rglob("*.conf"))


def test_a_kernel_with_no_initramfs_and_no_uki_gets_no_entry(tmp_path, capsys):
    root, esp, _ = stage_fixture(tmp_path, "debian")
    (root / "boot/initrd.img-7.3.5+deb14-amd64").unlink()
    rc, text, out = write_entries(tmp_path, capsys, root, esp)
    assert rc == 0
    names = [p.name for p in (out / "esp/loader/entries").iterdir()]
    assert names == ["debian-6.19.10+deb14-amd64.conf"]
    assert "7.3.5+deb14-amd64\tno initramfs" in text


def test_a_hostile_kernel_directory_name_runs_nothing_and_is_refused(tmp_path, capsys):
    root, esp, _ = stage_fixture(tmp_path, "debian")
    canary = tmp_path / "P"
    for hostile in ("x';touch P;'", "a\nb", "x y", "$(touch P)", "a" * 240):
        d = root / "usr/lib/modules" / hostile
        d.mkdir()
        (root / "boot" / f"vmlinuz-{hostile}").write_text("")
        (root / "boot" / f"initrd.img-{hostile}").write_text("")
    cwd = os.getcwd()
    os.chdir(tmp_path)
    try:
        rc, text, out = write_entries(tmp_path, capsys, root, esp)
    finally:
        os.chdir(cwd)
    assert rc == 0
    assert not canary.exists()
    made = sorted(p.name for p in (out / "esp/loader/entries").iterdir())
    assert made == ["debian-6.19.10+deb14-amd64.conf", "debian-7.3.5+deb14-amd64.conf"]
    assert text.count("a kernel version never has") == 5
    assert "\n" not in text.split("SKIP\t")[1].split("\t")[0]


def test_a_missing_root_argument_writes_nothing_and_names_what_is_missing(tmp_path, capsys):
    root, esp, _ = stage_fixture(tmp_path, "debian")
    (root / "etc/kernel/cmdline").unlink()
    (root / "etc/fstab").write_text("UUID=4A9F-0001 /boot/efi vfat umask=0077 0 1\n/dev/sda2 / ext4 defaults 0 1\n")
    rc, text, out = write_entries(tmp_path, capsys, root, esp)
    assert rc == 6
    assert "NEED\tcan't determine root=" in text
    assert not list(out.rglob("*.conf"))
    rc, text, out = write_entries(tmp_path, capsys, root, esp, "--root-uuid", "4a9f6c93-f81e-4736-982a-bea00129918b")
    assert rc == 0
    entry = (out / "esp/loader/entries/debian-7.3.5+deb14-amd64.conf").read_text()
    assert "options    root=UUID=4a9f6c93-f81e-4736-982a-bea00129918b ro" in entry


def test_an_uninitialized_machine_id_blocks_the_layouts_that_need_it(tmp_path, capsys):
    root, esp, _ = stage_fixture(tmp_path, "fedora-sdboot")
    (root / "etc/machine-id").write_text("uninitialized\n")
    rc, text, out = write_entries(tmp_path, capsys, root, esp)
    assert rc == 6 and "machine-id" in text and not list(out.rglob("*.conf"))


def test_options_come_from_fstab_and_grub_when_nothing_better_exists(tmp_path, capsys):
    root, esp, _ = stage_fixture(tmp_path, "opensuse")
    (root / "etc/kernel/cmdline").unlink()
    (root / "etc/default").mkdir()
    (root / "etc/default/grub").write_text(
        'GRUB_CMDLINE_LINUX="resume=/dev/sda3"\nGRUB_CMDLINE_LINUX_DEFAULT="quiet $(touch X)"\n'
        'GRUB_X=`touch Y`\n')
    (root / "etc/fstab").write_text(
        "UUID=3333-4444 /boot/efi vfat defaults 0 2\n"
        "UUID=a3db4e2c-e3cc-4961-b0f5-240f153e6722 / btrfs subvol=/@/root,compress=zstd 0 0\n")
    rc, text, out = write_entries(tmp_path, capsys, root, esp)
    assert rc == 0
    entry = (out / "esp/loader/entries/opensuse-leap-6.12.0-160000.26-default.conf").read_text()
    # The GRUB variable needing a shell is dropped, never evaluated.
    assert "options    root=UUID=a3db4e2c-e3cc-4961-b0f5-240f153e6722 rootflags=subvol=@/root ro resume=/dev/sda3\n" in entry


# ── paths and links ─────────────────────────────────────────────────────

def test_a_link_out_of_the_tree_is_refused_and_an_absolute_link_stays_inside(tmp_path):
    host = tmp_path / "host"
    host.mkdir()
    (host / "secret").write_text("host data")
    root = tmp_path / "root"
    (root / "etc").mkdir(parents=True)
    (root / "etc/real").write_text("guest data")
    os.symlink(f"{host}/secret", root / "etc/abs-host")
    os.symlink("/etc/real", root / "etc/abs-guest")
    os.symlink("../../../host/secret", root / "etc/climb")
    os.symlink("loop", root / "etc/loop")
    t = bw.GuestTree(str(root))
    assert t.read("etc/abs-guest") == b"guest data"
    assert t.kind("etc/abs-host") is None  # resolved inside the root: no such file
    with pytest.raises(bw.Refused):
        t.read("etc/climb")
    with pytest.raises(bw.Refused):
        t.read("etc/loop")
    t.close()


def test_a_symlinked_loader_directory_is_never_written_through(tmp_path, capsys):
    root, esp, _ = stage_fixture(tmp_path, "debian")
    _, _, out = write_entries(tmp_path, capsys, root, esp)
    target = tmp_path / "etc"
    target.mkdir()
    os.symlink(target, esp / "loader")
    rc, text = run(["install", "--out", out, "--esp", esp, "--root", root], capsys)
    assert rc == 6 and "REFUSED" in text and "symbolic link" in text
    assert list(target.iterdir()) == []


def test_a_symlinked_entries_directory_inside_the_guest_root_is_refused(tmp_path, capsys):
    root, esp, _ = stage_fixture(tmp_path, "fedora-grub")
    shutil.rmtree(root / "boot/loader")
    (root / "etc/target").mkdir()
    os.symlink("/etc/target", root / "boot/loader")
    out = tmp_path / "stage"
    out.mkdir()
    rc, text = run(["write", "--root", root, "--esp", esp, "--out", out], capsys)
    assert "LAYOUT\tboot-bls" not in text
    assert list((root / "etc/target").iterdir()) == []
    _, _, o2 = write_entries(tmp_path, capsys, root, esp)
    assert list((root / "etc/target").iterdir()) == []


# ── the validator ───────────────────────────────────────────────────────

GOOD = ("title Debian\nversion 1.2.3\nmachine-id " + "a" * 32 + "\nsort-key debian\n"
        "linux /boot/vmlinuz-1.2.3\ninitrd /boot/initrd.img-1.2.3\noptions root=UUID=x rw\n")


def stage_with(tmp_path, name, content, mode="file"):
    out = tmp_path / "bad"
    d = out / "esp/loader/entries"
    d.mkdir(parents=True, exist_ok=True)
    p = d / name
    if mode == "file":
        p.write_bytes(content if isinstance(content, bytes) else content.encode())
    elif mode == "symlink":
        os.symlink(content, p)
    elif mode == "dir":
        p.mkdir()
    return out


BAD_CLASSES = [
    ("a bad name", "x y.conf", GOOD, "file", "file name is not an entry name"),
    ("a hidden name", ".hidden.conf", GOOD, "file", "file name is not an entry name"),
    ("a wrong suffix", "a.txt", GOOD, "file", "file name is not an entry name"),
    ("a control character", "a.conf", GOOD.replace("rw", "rw\x1b[31m"), "file", "control character"),
    ("a carriage return", "a.conf", GOOD.replace("\n", "\r\n"), "file", "control character"),
    ("an unknown key", "a.conf", GOOD + "exec /bin/sh\n", "file", "unknown key"),
    ("a dotdot path", "a.conf", GOOD.replace("/boot/vmlinuz-1.2.3", "/boot/../etc/x"), "file", "'.', '..'"),
    ("a relative path", "a.conf", GOOD.replace("/boot/vmlinuz", "boot/vmlinuz"), "file", "not absolute"),
    ("no initrd", "a.conf", GOOD.replace("initrd /boot/initrd.img-1.2.3\n", ""), "file", "no initrd"),
    ("no linux", "a.conf", "title x\n", "file", "no linux line"),
    ("a bad machine-id", "a.conf", GOOD.replace("a" * 32, "A" * 32), "file", "machine-id"),
    ("a duplicated title", "a.conf", GOOD + "title again\n", "file", "twice"),
    ("a NUL byte", "a.conf", GOOD.encode() + b"\0", "file", "NUL"),
    ("invalid UTF-8", "a.conf", b"title \xff\xfe\n" + GOOD.encode(), "file", "UTF-8"),
    ("a big file", "a.conf", GOOD + "# " + "x" * 9000 + "\n", "file", "larger than"),
    ("a symlink", "a.conf", "/etc/passwd", "symlink", "not a regular file"),
    ("a directory named like an entry", "a.conf", None, "dir", "not a regular file"),
]


@pytest.mark.parametrize("label,name,content,mode,expect", BAD_CLASSES, ids=[c[0] for c in BAD_CLASSES])
def test_validator_rejects(tmp_path, label, name, content, mode, expect):
    out = stage_with(tmp_path, name, content, mode)
    entries, problems = bw.validate_staging(str(out))
    assert entries == []
    assert any(expect in p for p in problems), problems


def test_validator_rejects_a_hard_linked_entry_and_too_many_entries(tmp_path):
    out = stage_with(tmp_path, "a.conf", GOOD)
    d = out / "esp/loader/entries"
    os.link(d / "a.conf", tmp_path / "other")
    _, problems = bw.validate_staging(str(out))
    assert any("hard link" in p for p in problems)
    out2 = tmp_path / "many"
    d2 = out2 / "esp/loader/entries"
    d2.mkdir(parents=True)
    for i in range(bw.MAX_ENTRIES + 1):
        (d2 / f"e{i}.conf").write_text(GOOD)
    _, problems = bw.validate_staging(str(out2))
    assert any("more than" in p for p in problems)


def test_validator_rejects_a_staging_directory_that_is_a_link(tmp_path):
    out = tmp_path / "bad"
    (tmp_path / "elsewhere/loader/entries").mkdir(parents=True)
    (tmp_path / "elsewhere/loader/entries/a.conf").write_text(GOOD)
    out.mkdir()
    os.symlink(tmp_path / "elsewhere", out / "esp")
    entries, problems = bw.validate_staging(str(out))
    assert entries == [] and any("symbolic link" in p for p in problems)


def test_install_discards_the_whole_run_when_one_entry_is_bad(tmp_path, capsys):
    root, esp, _ = stage_fixture(tmp_path, "debian")
    _, _, out = write_entries(tmp_path, capsys, root, esp)
    (out / "esp/loader/entries/zz.conf").write_text(GOOD + "exec x\n")
    rc, text = run(["install", "--out", out, "--esp", esp, "--root", root], capsys)
    assert rc == 4 and "BAD" in text
    assert not (esp / "loader").exists()


def test_install_refuses_an_entry_whose_kernel_is_not_on_the_target(tmp_path, capsys):
    root, esp, _ = stage_fixture(tmp_path, "debian")
    _, _, out = write_entries(tmp_path, capsys, root, esp)
    (root / "boot/vmlinuz-7.3.5+deb14-amd64").unlink()
    rc, text = run(["install", "--out", out, "--esp", esp, "--root", root], capsys)
    assert rc == 4 and "is not a file on the target" in text
    assert not (esp / "loader").exists()


def test_install_never_overwrites_an_entry_that_differs(tmp_path, capsys):
    root, esp, _ = stage_fixture(tmp_path, "debian")
    _, _, out = write_entries(tmp_path, capsys, root, esp)
    entries = esp / "loader/entries"
    entries.mkdir(parents=True)
    (entries / "debian-7.3.5+deb14-amd64.conf").write_text("title mine\nlinux /x\ninitrd /y\n")
    rc, text = run(["install", "--out", out, "--esp", esp, "--root", root], capsys)
    assert rc == 0 and "KEPT\tesp\tdebian-7.3.5+deb14-amd64.conf" in text
    assert (entries / "debian-7.3.5+deb14-amd64.conf").read_text().startswith("title mine")


def test_stage_copies_only_valid_existing_entries(tmp_path, capsys):
    root, esp, _ = stage_fixture(tmp_path, "debian")
    entries = esp / "loader/entries"
    entries.mkdir(parents=True)
    (entries / "good.conf").write_text(GOOD)
    (entries / "bad.conf").write_text(GOOD + "exec x\n")
    os.symlink("/etc/passwd", entries / "link.conf")
    out = tmp_path / "stage"
    out.mkdir()
    rc, text = run(["stage", "--root", root, "--esp", esp, "--out", out], capsys)
    assert rc == 0 and "STAGED\t1" in text
    assert [p.name for p in (out / "esp/loader/entries").iterdir()] == ["good.conf"]


def test_compare_reports_a_differing_field(tmp_path, capsys):
    a = stage_with(tmp_path, "a.conf", GOOD)
    b = tmp_path / "b"
    (b / "esp/loader/entries").mkdir(parents=True)
    (b / "esp/loader/entries/a.conf").write_text(GOOD.replace("root=UUID=x", "root=UUID=y"))
    rc, text = run(["compare", "--a", a, "--b", b], capsys)
    assert rc == 2 and "options differs" in text
    rc, text = run(["compare", "--a", a, "--b", a], capsys)
    assert rc == 0 and text == ""


def test_printable_makes_hostile_names_safe():
    assert bw.printable("a\x1b[31mb\nc") == "a?[31mb?c"
    assert bw.printable("x" * 1000, 10) == "x" * 10


# ── probe ───────────────────────────────────────────────────────────────

def test_probe_reports_tool_mount_points_and_kernels(tmp_path, capsys):
    root, esp, _ = stage_fixture(tmp_path, "debian")
    for d in ("dev", "proc", "tmp", "run", "boot/efi", "usr/bin"):
        (root / d).mkdir(parents=True, exist_ok=True)
    (root / "usr/bin/kernel-install").write_text("#!/bin/sh\n")
    rc, text = run(["probe", "--root", root], capsys)
    rows = [line.split("\t") for line in text.splitlines()]
    assert rc == 0
    assert ["TOOL", "/usr/bin/kernel-install"] in rows
    assert ["ESPAT", "/boot/efi"] in rows
    assert ["MOUNTPOINT", "/boot/efi", "ok"] in rows
    assert ["MOUNTPOINT", "/run", "ok"] in rows
    assert ["KERNEL", "7.3.5+deb14-amd64", "/usr/lib/modules/7.3.5+deb14-amd64/vmlinuz",
            "/boot/initrd.img-7.3.5+deb14-amd64"] in rows


def test_probe_never_offers_a_symlinked_tool_or_mount_point_that_leaves_the_root(tmp_path, capsys):
    root, esp, _ = stage_fixture(tmp_path, "debian")
    (root / "usr/bin").mkdir(parents=True)
    os.symlink("/../../../usr/bin/env", root / "usr/bin/kernel-install")
    os.symlink("/etc", root / "run")
    rc, text = run(["probe", "--root", root], capsys)
    rows = [line.split("\t") for line in text.splitlines()]
    assert ["TOOL", "-"] in rows
    assert ["MOUNTPOINT", "/run", "missing"] in rows


def test_probe_with_the_esp_as_boot_ignores_the_root_boot_directory(tmp_path, capsys):
    root, esp, _ = stage_fixture(tmp_path, "arch")
    rc, text = run(["probe", "--root", root], capsys)
    rows = [line.split("\t") for line in text.splitlines()]
    assert ["ESPAT", "/boot"] in rows
    assert ["KERNEL", "6.19.8-arch1-1", "/usr/lib/modules/6.19.8-arch1-1/vmlinuz", "-"] in rows
    assert ["MOUNTPOINT", "/boot/loader", "missing"] in rows


def test_stage_skips_an_existing_entry_that_has_no_initrd(tmp_path, capsys):
    root, esp, _ = stage_fixture(tmp_path, "debian")
    entries = esp / "loader/entries"
    entries.mkdir(parents=True)
    (entries / "old.conf").write_text("title x\nlinux /boot/vmlinuz-x\n")
    out = tmp_path / "stage"
    out.mkdir()
    rc, text = run(["stage", "--root", root, "--esp", esp, "--out", out], capsys)
    assert rc == 0 and "STAGED\t0" in text
    assert list((out / "esp/loader/entries").iterdir()) == []


def test_an_entry_named_for_the_package_covers_the_same_kernel_file(tmp_path, capsys):
    root, esp, expected = stage_fixture(tmp_path, "arch")
    entries = esp / "loader/entries"
    entries.mkdir(parents=True)
    (entries / "arch-linux.conf").write_text(
        "title      Arch Linux (linux)\nversion    linux\nmachine-id d98c8260c7964bdb8c5e7931b981bb3c\n"
        "sort-key   arch\nlinux      /vmlinuz-linux\ninitrd     /initramfs-linux.img\n"
        "options    root=UUID=d38d0b5f-2d6a-4115-b997-9c3f0277d000 rw\n")
    rc, text, out = write_entries(tmp_path, capsys, root, esp)
    assert rc == 3 and "already covered by the existing entry arch-linux.conf" in text
    assert not list(out.rglob("*.conf"))
