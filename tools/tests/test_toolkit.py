"""Tests for the toolkit's shared Python infra (lamboot_toolkit).

The toolkit owns the JSON-envelope and help-registry contracts (CROSS-REPO-STATUS
§3); these assert the canonical implementation stays byte-compatible with the
bash suite (`lib/lamboot-toolkit-lib.sh`).
"""
from __future__ import annotations

import os
import pathlib
import sys

HERE = pathlib.Path(__file__).resolve()
sys.path.insert(0, str(HERE.parent.parent))  # tools/

from lamboot_toolkit import envelope as env  # noqa: E402
from lamboot_toolkit import registry as reg  # noqa: E402
from lamboot_toolkit import exitcodes as ec  # noqa: E402


def test_exit_table_matches_spec():
    assert (ec.EXIT_OK, ec.EXIT_ERROR, ec.EXIT_PARTIAL, ec.EXIT_NOOP) == (0, 1, 2, 3)
    assert (ec.EXIT_UNSAFE, ec.EXIT_ABORT, ec.EXIT_NOT_APPLICABLE, ec.EXIT_PREREQUISITE) == (4, 5, 6, 7)


def test_status_for_exit_matches_bash_mapping():
    assert env.status_for_exit(0, 0) == "pass"
    assert env.status_for_exit(0, 2) == "warn"
    assert env.status_for_exit(2, 0) == "fail"
    assert env.status_for_exit(4, 0) == "unsafe"
    assert env.status_for_exit(1, 0) == "error"


def test_envelope_key_order():
    e = env.build(tool="t", version="0", command="t", exit_code=0, findings=[],
                  toolkit_version="0.8.2", host="h", run_id="r")
    assert list(e.keys()) == [
        "schema_version", "tool", "version", "toolkit_version", "timestamp",
        "host", "run_id", "command", "dry_run", "exit_code", "summary",
        "findings", "actions_taken", "backup_dir",
    ]


def test_generic_registry_dump():
    subs = [
        reg.Subcommand(name="inventory", category="Diagnostics", summary="s",
                       syntax="tool inventory"),
        reg.Subcommand(name="clean", category="Maintenance", summary="s2",
                       syntax="tool clean", maturity="draft"),
    ]
    dump = reg.dump("lamboot-nvram", "0.1.0", "0.8.2", subs)
    assert "TOOL_NAME=lamboot-nvram" in dump
    assert "---REGISTRY-BEGIN---" in dump and "---REGISTRY-END---" in dump
    body = dump.split("---REGISTRY-BEGIN---", 1)[1].split("---REGISTRY-END---", 1)[0]
    record = next(line for line in body.splitlines() if line.strip())
    assert record.count("\x1f") == 12  # 13 fields


def test_registry_find():
    subs = [reg.Subcommand(name="clean", category="c", summary="s", syntax="x",
                           aliases=("gc",))]
    assert reg.find(subs, "clean").name == "clean"
    assert reg.find(subs, "gc").name == "clean"
    assert reg.find(subs, "nope") is None


# ── shared safety API (exit codes, usage errors, doc URLs, schema, efivars) ──

import json  # noqa: E402
import pytest  # noqa: E402

from lamboot_toolkit import boot_state  # noqa: E402


def test_busy_and_missing_lib_codes():
    assert ec.EXIT_BUSY == 8
    assert ec.EXIT_MISSING_LIB == 127


def test_usage_error_exits_1_not_argparse_default_2(capsys):
    parser = ec.ToolkitArgumentParser(prog="t")
    parser.add_argument("--esp")
    with pytest.raises(SystemExit) as raised:
        parser.parse_args(["--bogus"])
    assert raised.value.code == 1
    assert "unrecognized arguments" in capsys.readouterr().err


def test_help_still_exits_0():
    parser = ec.ToolkitArgumentParser(prog="t")
    with pytest.raises(SystemExit) as raised:
        parser.parse_args(["--help"])
    assert raised.value.code == 0


def test_finding_doc_url_keeps_dots_and_encodes_the_rest():
    base = env.DOC_BASE
    assert base == "https://lamco.ai/products/lamboot-tools/findings"
    assert env.finding_doc_url("esp.free_space") == f"{base}/esp.free_space/"
    assert env.finding_doc_url("kernel.6.12.117+deb13-amd64.initrd") == (
        f"{base}/kernel.6.12.117+deb13-amd64.initrd/")
    assert env.finding_doc_url("a/../b c") == f"{base}/a%2F..%2Fb%20c/"


def test_finding_doc_url_sends_an_instance_to_its_family_page(monkeypatch):
    monkeypatch.setenv("LAMBOOT_LIB_DIR", os.path.join(os.path.dirname(__file__), "..", "..", "lib"))
    base = env.DOC_BASE
    assert env.finding_doc_url("fleet.vm.101.integration") == f"{base}/fleet.vm.VMID.integration/"
    assert env.finding_doc_url("bls.6.12.0-1.fc45.x86_64.valid") == f"{base}/bls.ENTRY.valid/"
    assert env.finding_doc_url("nvram.orphan-bootorder") == f"{base}/nvram.orphan-bootorder/"
    assert env.finding_doc_url("nvram.a-new-category") == f"{base}/nvram.CATEGORY/"
    assert env.finding_doc_url("nvram.busy") == f"{base}/nvram.busy/"
    assert env.finding_doc_url("no.such.id") == f"{base}/no.such.id/"


def test_finding_doc_url_without_the_table_is_the_id_itself(monkeypatch, tmp_path):
    monkeypatch.setenv("LAMBOOT_LIB_DIR", str(tmp_path))
    assert env.finding_doc_url("fleet.vm.101.integration") == f"{env.DOC_BASE}/fleet.vm.101.integration/"


def test_finding_doc_url_rejects_empty_id():
    with pytest.raises(ValueError):
        env.finding_doc_url("")


def test_schema_is_the_real_draft_2020_12_document():
    schema = env.schema()
    assert schema["$schema"] == "https://json-schema.org/draft/2020-12/schema"
    assert schema["title"] == "lamboot-tools JSON envelope"
    assert "actions_taken" in schema["required"] and "backup_dir" in schema["required"]


def test_embedded_schema_equals_the_file():
    path = HERE.parent.parent.parent / "lib" / "lamboot-envelope.schema.json"
    assert json.loads(path.read_text()) == env.schema()


def test_boot_state_reads_the_byte_after_the_attribute_word():
    assert boot_state.state_code(b"\x07\x00\x00\x00\x02") == 2
    assert boot_state.state_name(3) == "CrashLoop"
    assert boot_state.state_name(9) == "Unknown"


def test_boot_state_refuses_a_truncated_variable():
    with pytest.raises(ValueError):
        boot_state.state_code(b"\x07\x00\x00")


def _redaction_cases():
    path = HERE.parent.parent.parent / "tests" / "fixtures" / "small" / "argv-redaction.json"
    return json.loads(path.read_text())


def test_redact_argv_line_matches_the_shared_case_table():
    for case in _redaction_cases():
        assert env.redact_argv_line(case["argv"]) == case["expect"], case["name"]


def test_command_line_is_the_tool_name_and_the_redacted_arguments():
    line = env.command_line(["--json", "--passphrase", "CANARY"], tool="lamboot-nvram")
    assert line == "lamboot-nvram --json --passphrase ***"
    assert "CANARY" not in line
