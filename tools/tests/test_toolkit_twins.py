"""The Python twins of the shell library's run lock, backup and typed-word
confirmation: the same lock file, the same store layout and the same rule, so a
Python tool and a shell tool exclude each other and share backups. Each check
runs the shell function and the Python one against the same input, in both
directions. No test waits on a clock: a holder runs the other side as a
foreground child.
"""
from __future__ import annotations

import json
import os
import pathlib
import subprocess
import sys

import pytest

HERE = pathlib.Path(__file__).resolve()
TOOLS = HERE.parent.parent
LIB = TOOLS.parent / "lib" / "lamboot-toolkit-lib.sh"
sys.path.insert(0, str(TOOLS))

from lamboot_toolkit import backup, confirm, runlock  # noqa: E402

pytestmark = pytest.mark.skipif(os.geteuid() == 0, reason="the twins' test seams apply to a non-root run")


@pytest.fixture()
def sandbox(tmp_path, monkeypatch):
    run = tmp_path / "run"
    run.mkdir(mode=0o700)
    store = tmp_path / "backups"
    store.mkdir(mode=0o700)
    monkeypatch.setenv("LAMBOOT_LOCK_FILE", str(tmp_path / "lock"))
    monkeypatch.setenv("LAMBOOT_BACKUP_ROOT", str(store))
    monkeypatch.setenv("XDG_RUNTIME_DIR", str(run))
    monkeypatch.setenv("TMPDIR", str(run))
    monkeypatch.setattr(runlock, "_held", None)
    yield tmp_path
    runlock.release()


def sh(script: str, *, stdin: str = "", extra_env: "dict | None" = None, args: "list[str] | None" = None):
    env = dict(os.environ)
    env.update(extra_env or {})
    return subprocess.run(
        ["bash", "-c", f'source "{LIB}"; LAMBOOT_TOOL_NAME=bashtool; LAMBOOT_TOOL_VERSION=1.2.3\n{script}', "bash", *(args or [])],
        input=stdin, capture_output=True, text=True, env=env, timeout=60,
    )


# ── run lock ────────────────────────────────────────────────────────────────

def test_python_holds_the_lock_and_a_shell_run_is_busy(sandbox):
    runlock.acquire("pyholder")
    r = sh("acquire_run_lock shellrun")
    assert r.returncode == 8
    assert "pid " in r.stderr and "pyholder" in r.stderr


def test_shell_holds_the_lock_and_a_python_run_is_busy(sandbox):
    probe = (
        "import sys; sys.path.insert(0, sys.argv[1])\n"
        "from lamboot_toolkit import runlock\n"
        "try:\n    runlock.acquire('pychild')\nexcept runlock.LockBusy as e:\n    print('BUSY:' + e.holder)\n    sys.exit(8)\n"
    )
    r = sh(f'acquire_run_lock bashholder\npython3 -c "$1" "{TOOLS}"\nexit $?', args=[probe])
    assert r.returncode == 8, r.stderr
    assert "BUSY:pid " in r.stdout and "bashholder" in r.stdout


def test_a_released_lock_can_be_taken_by_the_shell(sandbox):
    runlock.acquire("pyholder")
    runlock.release()
    assert sh("acquire_run_lock shellrun").returncode == 0


def test_a_dry_run_takes_no_lock_and_a_second_call_is_a_no_op(sandbox):
    runlock.acquire("pydry", dry_run=True)
    assert runlock._held is None
    runlock.acquire("first")
    held = runlock._held
    runlock.acquire("second")
    assert runlock._held == held


def test_an_unopenable_lock_file_is_unavailable_not_free(sandbox, monkeypatch):
    monkeypatch.setenv("LAMBOOT_LOCK_FILE", str(sandbox / "no-such-dir" / "lock"))
    with pytest.raises(runlock.LockUnavailable):
        runlock.acquire("x")


def test_the_lock_path_follows_the_shell_rule_for_a_user(sandbox, monkeypatch):
    assert runlock.lock_path() == str(sandbox / "lock")
    monkeypatch.delenv("LAMBOOT_LOCK_FILE")
    assert runlock.lock_path() == str(sandbox / "run" / "lamboot-tools.lock")
    monkeypatch.setenv("LAMBOOT_LOCK_FILE", "")
    assert runlock.lock_path() == str(sandbox / "run" / "lamboot-tools.lock")


# ── typed word ──────────────────────────────────────────────────────────────

REPLIES = ["clean\n", "clean", "Clean\n", " clean\n", "clean \n", "\n", "", "clean\r\n", "clean\nmore\n", "yes\n"]


@pytest.mark.parametrize("reply", REPLIES)
def test_typed_word_rule_is_the_shell_rule(reply):
    import io
    py = confirm.confirm_destructive("Delete 3 entries", "clean", stdin=io.StringIO(reply), stderr=io.StringIO())
    sh_rc = sh('confirm_destructive "Delete 3 entries" clean', stdin=reply).returncode
    assert py == sh_rc, f"reply {reply!r}: python {py}, shell {sh_rc}"


def test_flags_never_answer_it_and_an_empty_token_declines():
    import io
    assert sh('LAMBOOT_YES=1 LAMBOOT_FORCE=1 LAMBOOT_AUTO=1; confirm_destructive "q" clean', stdin="").returncode == 1
    assert confirm.confirm_destructive("q", "clean", stdin=io.StringIO(""), stderr=io.StringIO()) == confirm.DECLINED
    assert confirm.confirm_destructive("q", "", stdin=io.StringIO("\n"), stderr=io.StringIO()) == confirm.DECLINED
    assert sh('confirm_destructive "q" ""', stdin="\n").returncode == 1


def test_dry_run_asks_nothing_in_both():
    import io
    stdin = io.StringIO("clean\n")
    assert confirm.confirm_destructive("q", "clean", dry_run=True, stdin=stdin, stderr=io.StringIO()) == confirm.DRY_RUN
    assert stdin.tell() == 0
    assert sh('LAMBOOT_DRY_RUN=1; confirm_destructive "q" clean', stdin="clean\n").returncode == 2


def test_the_question_cannot_drive_the_terminal():
    import io
    err = io.StringIO()
    confirm.confirm_destructive("a\x1b[31mred\x07", "w", stdin=io.StringIO("w\n"), stderr=err)
    assert "\x1b" not in err.getvalue() and "\x07" not in err.getvalue()


# ── backups ─────────────────────────────────────────────────────────────────

def make_tree(base: pathlib.Path) -> "dict[str, pathlib.Path]":
    d = base / "src"
    (d / "sub").mkdir(parents=True)
    (d / "a.conf").write_text("alpha\n")
    (d / "sub" / "b.conf").write_text("beta\n")
    (d / "link").symlink_to("a.conf")
    odd = d / "odd\\name.txt"
    odd.write_text("odd\n")
    ro = d / "ro"
    ro.mkdir()
    (ro / "inside").write_text("kept\n")
    os.chmod(ro, 0o555)
    return {"dir": d, "file": d / "a.conf", "ro": ro}


def cleanup_ro(base: pathlib.Path) -> None:
    for p in base.rglob("*"):
        if p.is_dir() and not p.is_symlink():
            os.chmod(p, 0o700)


def test_a_python_backup_verifies_in_the_shell(sandbox):
    t = make_tree(sandbox)
    try:
        d = backup.before_mutation("nvram", [str(t["dir"]), str(sandbox / "absent.conf")], command="lamboot-nvram clean --apply",
                                   tool_version="9.9", nvram_listing="BootCurrent: 0001\n")
        assert backup.verify(d)
        r = sh('backup_dir_verify "$1"', args=[str(d)])
        assert r.returncode == 0, r.stderr
        assert sh('backup_dir_validate "$1"', args=[str(d)]).returncode == 0
        m = json.loads((d / "MANIFEST.json").read_text())
        assert m["tool"] == "nvram" and m["command"] == "lamboot-nvram clean --apply"
        assert str(sandbox / "absent.conf") in m["absent"]
        stored = {f["path"] for f in m["files"]}
        assert str(t["dir"] / "a.conf") in stored and str(t["dir"] / "odd\\name.txt") in stored
        assert (d / "nvram-efibootmgr.txt").read_text() == "BootCurrent: 0001\n"
    finally:
        cleanup_ro(sandbox)


def test_a_read_only_directory_is_copied_and_keeps_its_mode(sandbox):
    t = make_tree(sandbox)
    try:
        d = backup.before_mutation("repair", [str(t["ro"])], command="c")
        copy = d / "files" / str(t["ro"]).lstrip("/")
        assert (copy / "inside").read_text() == "kept\n"
        assert (copy.stat().st_mode & 0o777) == 0o555
    finally:
        cleanup_ro(sandbox)


def test_a_shell_backup_verifies_in_python(sandbox):
    t = make_tree(sandbox)
    try:
        r = sh('backup_before_mutation repair --nvram "$1" "$2" 2>/dev/null; printf %s "$LAMBOOT_BACKUP_REF"',
               args=[str(t["dir"]), str(sandbox / "absent.conf")],
               extra_env={"PATH": f"{sandbox / 'stubs'}:{os.environ['PATH']}"} if write_efibootmgr_stub(sandbox) else None)
        assert r.returncode == 0, r.stderr
        d = pathlib.Path(r.stdout)
        assert backup.dir_validate(d) and backup.verify(d)
    finally:
        cleanup_ro(sandbox)


def write_efibootmgr_stub(base: pathlib.Path) -> bool:
    stubs = base / "stubs"
    stubs.mkdir(exist_ok=True)
    exe = stubs / "efibootmgr"
    exe.write_text("#!/bin/sh\necho 'BootCurrent: 0001'\n")
    exe.chmod(0o755)
    return True


def test_a_tampered_copy_fails_verification_on_both_sides(sandbox):
    f = sandbox / "f.conf"
    f.write_text("one\n")
    d = backup.before_mutation("repair", [str(f)], command="c")
    copy = d / "files" / str(f).lstrip("/")
    copy.write_text("two\n")
    assert not backup.verify(d)
    assert sh('backup_dir_verify "$1"', args=[str(d)]).returncode != 0


def test_manifest_keys_and_order_match_the_shell(sandbox):
    f = sandbox / "f.conf"
    f.write_text("one\n")
    py = json.loads((backup.before_mutation("repair", [str(f)], command="c", tool_version="1").joinpath("MANIFEST.json")).read_text())
    r = sh('backup_before_mutation repair "$1" 2>/dev/null; cat "$LAMBOOT_BACKUP_REF/MANIFEST.json"', args=[str(f)])
    assert r.returncode == 0, r.stderr
    assert list(py.keys()) == list(json.loads(r.stdout).keys())


def test_kind_and_disk_are_recorded_like_the_shell_records_them(sandbox):
    f = sandbox / "f.conf"
    f.write_text("one\n")
    disk = {"device": "/dev/sda", "size_bytes": 1000, "serial": "S1", "wwn": "", "signature": "78563412"}
    d = backup.before_mutation("migrate", [str(f)], command="c", kind="to-uefi", disk=disk)
    m = json.loads((d / "MANIFEST.json").read_text())
    assert m["kind"] == "to-uefi" and m["disk"] == disk
    assert list(m.keys()).index("kind") < list(m.keys()).index("disk") < list(m.keys()).index("files")


def test_bad_names_and_relative_paths_are_refused(sandbox):
    f = sandbox / "f.conf"
    f.write_text("x")
    for tool in ("lamboot-nvram", "Bad", "", "a/b"):
        with pytest.raises(backup.BackupFailed):
            backup.before_mutation(tool, [str(f)], command="c")
    with pytest.raises(backup.BackupFailed):
        backup.before_mutation("repair", ["relative.conf"], command="c")
    with pytest.raises(backup.BackupFailed):
        backup.before_mutation("repair", [str(f)], command="c", kind="Bad Kind")


def test_a_failed_backup_leaves_no_directory(sandbox):
    fifo = sandbox / "pipe"
    os.mkfifo(fifo)
    f = sandbox / "f.conf"
    f.write_text("x")
    with pytest.raises(backup.BackupFailed):
        backup.before_mutation("repair", [str(f), str(fifo)], command="c")
    assert list((sandbox / "backups").iterdir()) == []


def test_a_dry_run_creates_nothing(sandbox):
    d = backup.before_mutation("repair", [str(sandbox / "f")], command="c", dry_run=True)
    assert not d.exists() and list((sandbox / "backups").iterdir()) == []


def test_an_existing_run_directory_is_never_overwritten(sandbox):
    rid = backup.new_run_id()
    backup.before_mutation("repair", [], command="c", run_id=rid)
    with pytest.raises(backup.BackupFailed):
        backup.before_mutation("repair", [], command="c", run_id=rid)


def test_an_unusable_backup_dir_option_is_refused(sandbox):
    with pytest.raises(backup.BackupFailed):
        backup.backup_root("relative/dir")
    with pytest.raises(backup.BackupFailed):
        backup.backup_root(str(sandbox / "missing"))
    loose = sandbox / "loose"
    loose.mkdir()
    os.chmod(loose, 0o777)
    with pytest.raises(backup.BackupFailed):
        backup.backup_root(str(loose))
    good = sandbox / "good"
    good.mkdir(mode=0o700)
    assert backup.backup_root(str(good)) == good


def test_the_store_root_follows_the_shell_rule(sandbox):
    assert backup.backup_root() == sandbox / "backups"
    r = sh("backup_root_dir")
    assert r.returncode == 0 and r.stdout == str(sandbox / "backups")


def test_run_id_shape_is_the_shells(sandbox):
    rid = backup.new_run_id()
    assert backup.validate_run_id(rid)
    assert sh('validate_run_id "$1"', args=[rid]).returncode == 0
    assert not backup.validate_run_id("2026-12-24T01-02-03")


def test_a_newline_in_a_name_is_refused_on_both_sides_naming_the_file(sandbox):
    odd = sandbox / "x\ny.conf"
    odd.write_text("odd\n")
    with pytest.raises(backup.BackupFailed, match="newline"):
        backup.before_mutation("repair", [str(odd)], command="c")
    assert list((sandbox / "backups").iterdir()) == []
    r = sh('backup_before_mutation repair "$1"', args=[str(odd)])
    assert r.returncode == 4 and "newline" in r.stderr and "x?y.conf" in r.stderr
    assert list((sandbox / "backups").iterdir()) == []
