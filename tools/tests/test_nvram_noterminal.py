"""lamboot-nvram with no terminal on standard input.

Released 0.9.2 had no prompt on `clean --apply` and `restore --apply`: --apply
was the consent, and scripts ran it bare. That form keeps working. With a
terminal the tool asks, and --yes answers either way. The helpers are the ones
test_nvram.py builds its fake efibootmgr and root session from.
"""
from __future__ import annotations

import io

from test_nvram import _NoStdin, _as_root, _fx, _restore_setup, cli  # noqa: F401


def _no_terminal(monkeypatch, text=""):
    monkeypatch.setattr(cli, "_stdin_is_terminal", lambda: False)
    monkeypatch.setattr(cli.sys, "stdin", io.StringIO(text))


def test_a_bare_clean_apply_without_a_terminal_proceeds_after_the_backup(monkeypatch, tmp_path, capsys):
    fake = _as_root(monkeypatch, tmp_path, [_fx("clone384")], "")
    _no_terminal(monkeypatch)
    rc = cli.main(["clean", "--category", "duplicate", "--apply", "--backup-dir", str(tmp_path / "bk")])
    assert rc == 0
    assert fake.calls == [["efibootmgr", "-b", "0005", "-B"]]
    assert {"SUCCESS.flag", "nvram-efibootmgr.txt"} <= set(fake.at_change)
    assert (tmp_path / "bk" / "efibootmgr.pre.txt").read_text() == _fx("clone384")
    assert "no terminal on standard input" in capsys.readouterr().err


def test_without_a_terminal_standard_input_is_never_read(monkeypatch, tmp_path):
    fake = _as_root(monkeypatch, tmp_path, [_fx("clone384")], "")
    _no_terminal(monkeypatch)
    monkeypatch.setattr(cli.sys, "stdin", _NoStdin())
    assert cli.main(["clean", "--category", "duplicate", "--apply", "--backup-dir", str(tmp_path / "bk")]) == 0
    assert fake.calls == [["efibootmgr", "-b", "0005", "-B"]]


def test_closed_or_missing_standard_input_counts_as_no_terminal(monkeypatch):
    class Closed:
        def isatty(self):
            raise ValueError("I/O operation on closed file")
    monkeypatch.setattr(cli.sys, "stdin", Closed())
    assert cli._stdin_is_terminal() is False
    monkeypatch.setattr(cli.sys, "stdin", None)
    assert cli._stdin_is_terminal() is False


def test_without_a_terminal_a_backup_that_cant_be_written_still_exits_4(monkeypatch, tmp_path):
    fake = _as_root(monkeypatch, tmp_path, [_fx("clone384")], "")
    _no_terminal(monkeypatch)
    bk = tmp_path / "bk"
    bk.mkdir(mode=0o700)
    (bk / "efibootmgr.pre.txt").write_text("already here")
    assert cli.main(["clean", "--category", "duplicate", "--apply", "--backup-dir", str(bk)]) == 4
    assert fake.calls == []


def test_without_a_terminal_dry_run_writes_nothing_even_with_apply(monkeypatch, tmp_path):
    fake = _as_root(monkeypatch, tmp_path, [_fx("clone384")], "")
    _no_terminal(monkeypatch)
    assert cli.main(["clean", "--category", "duplicate", "--apply", "--dry-run",
                     "--backup-dir", str(tmp_path / "bk")]) == 0
    assert fake.calls == []
    assert not (tmp_path / "bk").exists()


def test_without_a_terminal_not_root_is_still_7(monkeypatch, tmp_path):
    fake = _as_root(monkeypatch, tmp_path, [_fx("clone384")], "")
    _no_terminal(monkeypatch)
    monkeypatch.setattr(cli, "_is_root", lambda: False)
    assert cli.main(["clean", "--category", "duplicate", "--apply"]) == 7
    assert fake.calls == []


def test_a_bare_restore_apply_without_a_terminal_proceeds(monkeypatch, tmp_path):
    fake, bk = _restore_setup(monkeypatch, tmp_path, "")
    _no_terminal(monkeypatch)
    assert cli.main(["restore", "--apply", "--backup-dir", str(bk)]) == 0
    assert [c for c in fake.calls if "-C" in c]


def test_restore_force_alone_without_a_terminal_proceeds_too(monkeypatch, tmp_path):
    fake, bk = _restore_setup(monkeypatch, tmp_path, "")
    _no_terminal(monkeypatch)
    assert cli.main(["restore", "--apply", "--force", "--backup-dir", str(bk)]) == 0
    assert [c for c in fake.calls if "-C" in c]


def test_a_person_at_a_terminal_who_types_nothing_is_asked_and_exits_5(monkeypatch, tmp_path, capsys):
    fake = _as_root(monkeypatch, tmp_path, [_fx("clone384")], "")
    assert cli._stdin_is_terminal() is True
    assert cli.main(["clean", "--category", "duplicate", "--apply", "--backup-dir", str(tmp_path / "bk")]) == 5
    assert fake.calls == []
    assert "type clean to proceed" in capsys.readouterr().err
