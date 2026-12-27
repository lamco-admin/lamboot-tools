"""Finding the programs lamboot-nvram runs.

A normal user's PATH has no sbin directory on Debian and openSUSE, and
efibootmgr lives in /usr/sbin. The tool must look where the shell tools look,
and when a program really is missing say which package provides it.
"""
from __future__ import annotations

import os
import pathlib
import subprocess
import sys

HERE = pathlib.Path(__file__).resolve()
sys.path.insert(0, str(HERE.parent.parent))  # tools/

import pytest  # noqa: E402

from lamboot_nvram import cli, programs  # noqa: E402

FIX = HERE.parent.parent.parent / "tests" / "fixtures" / "small" / "nvram-clone384"
LISTING = (FIX / "efibootmgr-v-clone384.txt").read_text()


def _stub(directory: pathlib.Path, name: str, body: str) -> None:
    directory.mkdir(parents=True, exist_ok=True)
    path = directory / name
    path.write_text(f"#!/bin/sh\n{body}\n")
    path.chmod(0o755)


def _plain_path(monkeypatch, tmp_path, *names: str) -> pathlib.Path:
    """A PATH holding only symlinks to the named programs, so the test never
    reaches the host's own efibootmgr or lsblk."""
    only = tmp_path / "plain"
    only.mkdir(exist_ok=True)
    for name in names:
        found = programs.find(name)
        assert found, name
        link = only / name
        if not link.exists():
            link.symlink_to(found)
    monkeypatch.setenv("PATH", str(only))
    return only


def test_the_admin_directories_are_the_shell_librarys_and_in_its_order():
    lib = (HERE.parent.parent.parent / "lib" / "lamboot-toolkit-lib.sh").read_text()
    assert "for d in /usr/local/sbin /usr/sbin /sbin; do" in lib
    assert programs.ADMIN_DIRS == ("/usr/local/sbin", "/usr/sbin", "/sbin")


def test_ensure_admin_path_appends_existing_directories_in_order(monkeypatch, tmp_path):
    a, b = tmp_path / "a", tmp_path / "b"
    a.mkdir()
    b.mkdir()
    monkeypatch.setenv("PATH", "/first:/usr/bin")
    programs.ensure_admin_path((str(a), str(tmp_path / "absent"), str(b)))
    assert os.environ["PATH"] == f"/first:/usr/bin:{a}:{b}"


def test_ensure_admin_path_doesnt_duplicate_and_keeps_the_callers_directory_first(monkeypatch, tmp_path):
    a = tmp_path / "a"
    a.mkdir()
    monkeypatch.setenv("PATH", f"{a}:/usr/bin")
    programs.ensure_admin_path((str(a),))
    assert os.environ["PATH"] == f"{a}:/usr/bin"


def test_find_sees_a_program_that_only_an_admin_directory_holds(monkeypatch, tmp_path):
    sbin = tmp_path / "sbin"
    _stub(sbin, "efibootmgr", "exit 0")
    _stub(sbin, "lbt-only-in-sbin", "exit 0")
    _plain_path(monkeypatch, tmp_path)
    assert programs.find("lbt-only-in-sbin") is None
    programs.ensure_admin_path((str(sbin),))
    assert programs.find("lbt-only-in-sbin") == str(sbin / "lbt-only-in-sbin")


def test_main_extends_path_before_it_runs_anything(monkeypatch, tmp_path, capsys):
    sbin = tmp_path / "sbin"
    _stub(sbin, "efibootmgr", f"/usr/bin/cat {FIX / 'efibootmgr-v-clone384.txt'}")
    _stub(sbin, "lsblk", "echo")
    _plain_path(monkeypatch, tmp_path)
    monkeypatch.setattr(programs, "ADMIN_DIRS", (str(sbin),))
    assert cli.main(["inventory"]) == 0
    assert "Boot0003" in capsys.readouterr().out


@pytest.mark.parametrize("text,fam", [
    ('ID=debian\n', "apt"),
    ('ID=ubuntu\nID_LIKE=debian\n', "apt"),
    ('ID=fedora\n', "dnf"),
    ('ID="rocky"\nID_LIKE="rhel centos fedora"\n', "dnf"),
    ('ID="opensuse-tumbleweed"\nID_LIKE="opensuse suse"\n', "zypper"),
    ('ID=sles\n', "zypper"),
    ('ID=arch\n', "pacman"),
    ('ID=manjaro\nID_LIKE=arch\n', "pacman"),
    ('ID=alpine\n', None),
    ('', None),
])
def test_family_from_os_release(text, fam):
    assert programs.family(text) == fam


def test_the_hint_names_the_hosts_package_when_the_family_is_known():
    assert programs.install_hint("efibootmgr", "ID=debian\n") == "install it with: sudo apt install efibootmgr"
    assert programs.install_hint("virt-fw-vars", "ID=arch\n") == "install it with: sudo pacman -S python-virt-firmware"
    assert programs.install_hint("sgdisk", "ID=opensuse-leap\nID_LIKE=suse\n") == "install it with: sudo zypper install gptfdisk"
    assert programs.install_hint("lsblk", "ID=fedora\n") == "install it with: sudo dnf install util-linux"


def test_the_hint_lists_every_family_when_the_host_isnt_one_of_them():
    hint = programs.install_hint("blkid", "ID=alpine\n")
    for command in ("sudo apt install util-linux", "sudo dnf install util-linux",
                    "sudo zypper install util-linux", "sudo pacman -S util-linux"):
        assert command in hint


def test_every_program_either_tool_runs_has_a_package_row():
    for name in ("efibootmgr", "lsblk", "findmnt", "blkid", "mokutil", "sgdisk", "virt-fw-vars",
                 "unshare", "mount", "find", "age", "gpg"):
        row = programs._PACKAGES[name]
        assert set(row) == set(programs.FAMILIES), name


def _no_efibootmgr(monkeypatch, tmp_path):
    _plain_path(monkeypatch, tmp_path)
    monkeypatch.setattr(programs, "ADMIN_DIRS", ())
    monkeypatch.setattr(programs, "family", lambda text=None: "apt")


def test_a_missing_efibootmgr_exits_7_and_names_the_package(monkeypatch, tmp_path, capsys):
    _no_efibootmgr(monkeypatch, tmp_path)
    assert cli.main(["inventory"]) == 7
    err = capsys.readouterr().err
    assert "efibootmgr isn't installed" in err
    assert "sudo apt install efibootmgr" in err


def test_a_missing_efibootmgr_says_so_in_the_json_finding_too(monkeypatch, tmp_path, capsys):
    _no_efibootmgr(monkeypatch, tmp_path)
    assert cli.main(["inventory", "--json"]) == 7
    out = capsys.readouterr().out
    assert "efibootmgr isn't installed" in out and "sudo apt install efibootmgr" in out


def test_an_efibootmgr_that_fails_is_not_called_missing(monkeypatch, tmp_path, capsys):
    sbin = tmp_path / "sbin"
    _stub(sbin, "efibootmgr", "echo 'EFI variables are not supported on this system.' >&2; exit 2")
    _plain_path(monkeypatch, tmp_path)
    monkeypatch.setattr(programs, "ADMIN_DIRS", (str(sbin),))
    assert cli.main(["inventory"]) == 7
    err = capsys.readouterr().err
    assert "isn't installed" not in err
    assert "EFI variables are not supported on this system" in err
    assert "EFI-booted" in err


def test_a_missing_lsblk_names_util_linux(monkeypatch, tmp_path, capsys):
    sbin = tmp_path / "sbin"
    _stub(sbin, "efibootmgr", f"/usr/bin/cat {FIX / 'efibootmgr-v-clone384.txt'}")
    _plain_path(monkeypatch, tmp_path, "cat", "sh")
    monkeypatch.setattr(programs, "ADMIN_DIRS", (str(sbin),))
    monkeypatch.setattr(programs, "family", lambda text=None: "dnf")
    assert cli.main(["inventory"]) == 0
    out = capsys.readouterr().out
    assert "lsblk isn't installed" in out and "sudo dnf install util-linux" in out


def test_a_missing_virt_fw_vars_names_its_package_for_an_offline_image(monkeypatch, tmp_path, capsys):
    _plain_path(monkeypatch, tmp_path)
    monkeypatch.setattr(programs, "ADMIN_DIRS", ())
    monkeypatch.setattr(programs, "family", lambda text=None: "zypper")
    image = tmp_path / "vars.fd"
    image.write_bytes(b"x")
    assert cli.main(["inventory", "--efidisk", str(image)]) == 7
    err = capsys.readouterr().err
    assert "virt-fw-vars isn't installed" in err and "sudo zypper install python3-virt-firmware" in err


def test_a_missing_unshare_names_util_linux(monkeypatch, tmp_path):
    from lamboot_nvram import esp_scan
    sbin = tmp_path / "sbin"
    _stub(sbin, "lsblk",
          'echo \'NAME="sda1" PARTUUID="aaaaaaaa-0000-0000-0000-000000000001" '
          'PARTTYPE="c12a7328-f81f-11d2-ba4b-00a0c93ec93b" MOUNTPOINT=""\'')
    monkeypatch.setenv("PATH", str(sbin))
    monkeypatch.setattr(esp_scan.os, "geteuid", lambda: 0)
    monkeypatch.setattr(programs, "family", lambda text=None: "apt")
    esps, why = esp_scan.read_esps()
    assert esps is None
    assert "unshare isn't installed" in why and "sudo apt install util-linux" in why


@pytest.mark.parametrize("osrel", ["ID=debian\n", "ID=fedora\n", "ID=opensuse-leap\nID_LIKE=suse\n",
                                   "ID=arch\n", "ID=alpine\n"])
def test_the_shell_and_python_package_tables_agree(tmp_path, osrel):
    """lib/lamboot-esp-snapshot.sh (lamboot-backup) and programs.py (lamboot-nvram)
    each carry the table; they must name the same package for every program
    the Python tool runs and every family."""
    lib = HERE.parent.parent.parent / "lib"
    release = tmp_path / "os-release"
    release.write_text(osrel)
    for name in programs._PACKAGES:
        shell = subprocess.run(
            ["bash", "-c", 'source "$1"; source "$2"; esp_snapshot_install_hint "$3"', "bash",
             str(lib / "lamboot-toolkit-lib.sh"), str(lib / "lamboot-esp-snapshot.sh"), name],
            env={**os.environ, "ESP_SNAPSHOT_OS_RELEASE": str(release)},
            capture_output=True, text=True, check=True).stdout
        if name in ("virt-fw-vars", "mokutil", "sgdisk", "age", "gpg", "efibootmgr", "lsblk", "findmnt",
                    "blkid", "unshare", "mount", "find"):
            assert shell == programs.install_hint(name, osrel), (name, osrel)
