"""The remediation object with an argv and a risk: the Python twin must give
what ``remediation_json`` gives in the shell for the same arguments."""
from __future__ import annotations

import json
import os
import pathlib
import subprocess
import sys

import pytest

HERE = pathlib.Path(__file__).resolve()
sys.path.insert(0, str(HERE.parent.parent))
LIB = HERE.parent.parent.parent / "lib" / "lamboot-toolkit-lib.sh"

from lamboot_toolkit import envelope as env  # noqa: E402

CASES = [
    ("esp.fix", "Fix it", "sudo lamboot-esp clean", None, None),
    ("esp.fix", "Fix it", "", "safe", ["lamboot-repair", "--auto"]),
    ("esp.fix", "Fix it", "", None, ["lamboot-repair"]),
    ("esp.fix", "Fix it", "", "", ["sudo", "lamboot-repair", "--yes"]),
    ("esp.fix", "Fix it", "", "destructive", ["tool", "--name", "a b", "it's", "x;y", ""][:5]),
    ("esp.fix", "Fix it", "text fallback", "extreme", ["lamboot-repair"]),
    ("esp.fix", "Fix it", "text fallback", "safe", []),
    ("kernel.vmlinuz+1", "Fix it", "", "moderate", ["a$b", "c\\d"]),
]


def shell_json(case) -> dict:
    fid, summary, command, risk, argv = case
    args = [fid, summary, command]
    if argv is not None or risk is not None:
        args.append(risk or "")
        args.extend(argv or [])
    r = subprocess.run(
        ["bash", "-c", f'source "{LIB}"; remediation_json "$@"', "bash", *args],
        capture_output=True, text=True, timeout=30,
    )
    assert r.returncode == 0, r.stderr
    return json.loads(r.stdout)


@pytest.mark.parametrize("case", CASES)
def test_python_remediation_matches_the_shell(case):
    fid, summary, command, risk, argv = case
    assert env.remediation_for(fid, summary, command, risk or None, argv) == shell_json(case)


def test_key_order_is_the_shells():
    obj = env.remediation_for("esp.fix", "s", "", "safe", ["x"])
    assert list(obj) == ["summary", "command", "doc_url", "action", "risk"]
