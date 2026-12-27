"""confirm_explicit in Python: the same rules as the shell function. Only --yes
answers it (the caller passes yes=True for --yes and never for --auto or
--force); --dry-run asks nothing; otherwise the typed word is needed."""
from __future__ import annotations

import io
import os
import pathlib
import subprocess
import sys

import pytest

HERE = pathlib.Path(__file__).resolve()
sys.path.insert(0, str(HERE.parent.parent))
LIB = HERE.parent.parent.parent / "lib" / "lamboot-toolkit-lib.sh"

from lamboot_toolkit import confirm  # noqa: E402


def py(reply: str, **kw) -> "tuple[int, str]":
    err = io.StringIO()
    rc = confirm.confirm_explicit("Convert /dev/sda", "to-uefi", stdin=io.StringIO(reply), stderr=err, **kw)
    return rc, err.getvalue()


def sh(flags: "list[str]", reply: str) -> int:
    script = 'source "$1"; shift; for f in "$@"; do parse_common_flag "$f" || true; done; confirm_explicit "Convert /dev/sda" to-uefi'
    return subprocess.run(["bash", "-c", script, "bash", str(LIB), *flags], input=reply,
                          capture_output=True, text=True, timeout=30).returncode


def test_yes_answers_it_and_logs_that_yes_did():
    rc, err = py("", yes=True)
    assert rc == confirm.TYPED
    assert "confirmation given by --yes" in err and "Convert /dev/sda" in err


def test_without_yes_the_word_is_needed():
    assert py("")[0] == confirm.DECLINED
    assert py("to-uefi\n")[0] == confirm.TYPED
    assert py("yes\n")[0] == confirm.DECLINED


def test_yes_false_is_not_an_answer_whatever_else_is_set():
    # --auto and --force have no parameter here: they never reach the function.
    assert py("", yes=False)[0] == confirm.DECLINED


def test_dry_run_asks_nothing_and_reads_nothing_even_with_yes():
    stdin = io.StringIO("to-uefi\n")
    err = io.StringIO()
    rc = confirm.confirm_explicit("q", "to-uefi", yes=True, dry_run=True, stdin=stdin, stderr=err)
    assert rc == confirm.DRY_RUN and stdin.tell() == 0
    assert "DRY-RUN: would ask: q" in err.getvalue()


def test_an_empty_token_declines_without_yes():
    assert confirm.confirm_explicit("q", "", stdin=io.StringIO("\n"), stderr=io.StringIO()) == confirm.DECLINED


def test_hostile_question_text_is_safe_in_every_message():
    for kw in ({"yes": True}, {}, {"dry_run": True}):
        err = io.StringIO()
        confirm.confirm_explicit("a\x1b[31mred\x07\r", "w", stdin=io.StringIO("w\n"), stderr=err, **kw)
        assert not any(c in err.getvalue() for c in ("\x1b", "\x07", "\r"))


@pytest.mark.skipif(os.geteuid() == 0, reason="shell seams are for a non-root run")
@pytest.mark.parametrize("flags,yes,reply", [
    (["--yes"], True, ""),
    (["-y"], True, ""),
    (["--auto"], False, ""),
    (["--force"], False, ""),
    (["--auto", "--yes"], True, ""),
    (["--yes", "--auto"], True, ""),
    (["--force", "--yes"], True, ""),
    ([], False, "to-uefi\n"),
    ([], False, "to-uefi"),
    (["--auto"], False, "to-uefi\n"),
    (["--dry-run"], False, "to-uefi\n"),
])
def test_python_and_shell_agree(flags, yes, reply):
    dry = "--dry-run" in flags
    assert py(reply, yes=yes, dry_run=dry)[0] == sh(flags, reply)
