"""The help architecture of lamboot-nvram: one registry, every surface from it.

`--help` (terse), `help` and `help <subcommand>` (deep), `--dump-registry` (the
JSON and the records the man page generator reads), `--version`, and the suite
dispatcher `lamboot-toolkit help nvram <subcommand>` all read the same
SUBCOMMANDS list. These tests hold every entry to the registry contract
(the help architecture): the same
fields and output shape the shell tools have.
"""
from __future__ import annotations

import json
import os
import pathlib
import re
import shlex
import subprocess
import sys

HERE = pathlib.Path(__file__).resolve()
REPO = HERE.parent.parent.parent
sys.path.insert(0, str(HERE.parent.parent))  # tools/

import pytest  # noqa: E402

from lamboot_nvram import __version__, cli  # noqa: E402
from lamboot_toolkit import envelope as env_mod  # noqa: E402
from lamboot_toolkit import registry as reg_mod  # noqa: E402

TOOLS = REPO / "tools"
NAMES = [s.name for s in cli.SUBCOMMANDS]
SUITE_TOOLS = {"lamboot-" + n for n in ("backup", "diagnose", "doctor", "esp", "migrate", "nvram", "repair",
                                        "signing-keys", "uki-build", "inspect", "toolkit", "capcheck", "reader")}


def run(*argv, env=None):
    full = {**os.environ, "LAMBOOT_LIB_DIR": str(REPO / "lib"), "LAMBOOT_TOOLKIT_TOOL_PATH": str(TOOLS), **(env or {})}
    return subprocess.run([sys.executable, str(TOOLS / "lamboot-nvram"), *argv], capture_output=True, text=True,
                          env=full, stdin=subprocess.DEVNULL, timeout=60)


def registry_json():
    r = run("--dump-registry")
    assert r.returncode == 0, r.stderr
    return json.loads(r.stdout)


def test_help_flag_dash_h_and_help_print_the_same_listing_and_exit_0():
    a, b, c = run("--help"), run("-h"), run("help")
    assert a.returncode == b.returncode == c.returncode == 0
    assert a.stdout == b.stdout == c.stdout
    out = a.stdout
    for name in NAMES:
        assert re.search(rf"^  {name}\s+\S", out, re.M), name
    assert "Global flags (every subcommand):" in out and "Exit codes:" in out
    assert "8 busy" in out


def test_a_subcommands_own_help_flag_shows_its_page_as_the_shell_tools_do():
    for name in NAMES:
        r = run(name, "--help")
        assert r.returncode == 0 and r.stdout == run("help", name).stdout, name


@pytest.mark.parametrize("name", NAMES)
def test_help_subcommand_has_every_section(name):
    s = reg_mod.find(cli.SUBCOMMANDS, name)
    r = run("help", name)
    assert r.returncode == 0, r.stderr
    out = r.stdout
    assert out.startswith(f"lamboot-nvram {name}\n")
    for section in ("SYNTAX:", "ARGUMENTS:", "EXAMPLES:", "NOTES:", "OFFLINE:", "PRIVILEGE:", "SEE ALSO:", "DOCUMENTATION:"):
        assert section in out, (name, section)
    assert s.summary in out and s.syntax in out
    for a in s.args:
        assert a.split(":", 1)[0] in out, a
    for e in s.examples:
        assert e in out, e
    assert f"Maturity: {s.maturity}" in out


def test_help_of_an_unknown_subcommand_exits_1_and_says_where_to_look():
    r = run("help", "frobnicate")
    assert r.returncode == 1
    assert "unknown subcommand: frobnicate" in r.stderr and "lamboot-nvram help" in r.stderr


def test_dump_registry_json_agrees_with_both_help_depths():
    reg = registry_json()
    listing = run("help").stdout
    assert reg["tool"] == "lamboot-nvram" and reg["version"] == __version__
    assert reg["toolkit_version"] == env_mod._toolkit_version()
    assert [s["name"] for s in reg["subcommands"]] == NAMES
    for s in reg["subcommands"]:
        detail = run("help", s["name"]).stdout
        assert s["summary"] in listing and s["summary"] in detail
        assert s["syntax"] in detail
        assert all(e in detail for e in s["examples"])
        assert all(a["name"] in detail for a in s["args"])
        assert f"Maturity: {s['maturity']}" in detail


def test_the_records_dump_carries_the_same_entries():
    r = run("--dump-registry", "records")
    assert r.returncode == 0
    head, _, rest = r.stdout.partition("---REGISTRY-BEGIN---\n")
    body = rest.partition("---REGISTRY-END---")[0]
    assert "TOOL_NAME=lamboot-nvram" in head and f"TOOL_VERSION={__version__}" in head
    rows = [row.split("\x1f") for row in body.splitlines() if row]
    assert [row[0] for row in rows] == NAMES
    assert all(len(row) == 13 for row in rows)
    assert [row[12] for row in rows] == [s["maturity"] for s in registry_json()["subcommands"]]


@pytest.mark.parametrize("s", cli.SUBCOMMANDS, ids=NAMES)
def test_every_entry_meets_the_contract(s):
    assert s.summary and s.syntax
    assert s.examples, "an entry needs an example"
    assert s.maturity in ("stable", "beta", "experimental")
    assert isinstance(s.offline_capable, bool) and isinstance(s.requires_root, bool)
    assert s.category and s.doc_url
    for ref in s.see_also:
        assert ref in NAMES or ref in SUITE_TOOLS, ref
    assert reg_mod.validate(cli.SUBCOMMANDS) == []


@pytest.mark.parametrize("s", cli.SUBCOMMANDS, ids=NAMES)
def test_every_example_parses(s):
    parser = cli.build_parser()
    for example in s.examples:
        words = shlex.split(example)
        if words[0] == "sudo":
            words = words[1:]
        assert words[0] == "lamboot-nvram", example
        ns = parser.parse_args(words[1:])
        assert ns.command == s.name, example


def _flags_of(parser):
    flags = set()
    for action in parser._actions:
        flags.update(o for o in action.option_strings)
    return flags


def test_every_flag_the_parser_accepts_is_in_the_registry_or_the_global_list():
    parser = cli.build_parser()
    sub = next(a for a in parser._actions if a.dest == "command")
    accepted = set()
    for name, p in sub.choices.items():
        if name in NAMES:
            accepted |= {(name, f) for f in _flags_of(p)}
    listed_globals = {f.strip() for flags, _ in cli.GLOBAL_FLAGS for f in flags.split(",")}
    hidden = {"--offline", "--version"}  # refused with exit 6 / the version flag
    for name, flag in accepted:
        s = reg_mod.find(cli.SUBCOMMANDS, name)
        text = " ".join([s.syntax, *(a.split(":", 1)[0] for a in s.args)])
        assert flag in text or flag in listed_globals or flag in hidden, (name, flag)


def test_every_flag_a_registry_entry_shows_is_accepted_by_the_parser():
    parser = cli.build_parser()
    sub = next(a for a in parser._actions if a.dest == "command")
    for s in cli.SUBCOMMANDS:
        accepted = _flags_of(sub.choices[s.name])
        for flag in re.findall(r"(?<![\w-])(--?[A-Za-z][A-Za-z0-9-]*)", " ".join([s.syntax, *(a.split(":", 1)[0] for a in s.args)])):
            assert flag in accepted, (s.name, flag)


def test_version_prints_the_tool_and_the_toolkit_version_like_the_shell_tools():
    r = run("--version")
    assert r.returncode == 0
    lib = (REPO / "lib" / "lamboot-toolkit-lib.sh").read_text()
    toolkit = re.search(r'LAMBOOT_TOOLKIT_VERSION="([^"]+)"', lib).group(1)
    assert r.stdout == f"lamboot-nvram {__version__} (lamboot-tools {toolkit})\n"
    shell = subprocess.run([str(TOOLS / "lamboot-backup"), "--version"], capture_output=True, text=True,
                           env={**os.environ, "LAMBOOT_LIB_DIR": str(REPO / "lib")}, stdin=subprocess.DEVNULL)
    assert re.fullmatch(r"lamboot-backup \S+ \(lamboot-tools " + re.escape(toolkit) + r"\)\n", shell.stdout)


def test_the_toolkit_version_follows_the_library_not_a_copy():
    r = run("--version", env={"LAMBOOT_TOOLKIT_VERSION": "9.8.7"})
    assert r.stdout.endswith("(lamboot-tools 9.8.7)\n")


def test_the_dispatcher_reaches_every_subcommand_page():
    for name in NAMES:
        r = subprocess.run([str(TOOLS / "lamboot-toolkit"), "help", "nvram", name], capture_output=True, text=True,
                           env={**os.environ, "LAMBOOT_LIB_DIR": str(REPO / "lib"), "LAMBOOT_TOOLKIT_TOOL_PATH": str(TOOLS)},
                           stdin=subprocess.DEVNULL, timeout=60)
        assert r.returncode == 0, (name, r.stderr)
        assert "SYNTAX:" in r.stdout and f"lamboot-nvram {name}" in r.stdout


def test_the_toolkit_inventory_reads_the_version_and_the_toolkit_version():
    r = subprocess.run([str(TOOLS / "lamboot-toolkit"), "status", "--json"], capture_output=True, text=True,
                       env={**os.environ, "LAMBOOT_LIB_DIR": str(REPO / "lib"), "LAMBOOT_TOOLKIT_TOOL_PATH": str(TOOLS)},
                       stdin=subprocess.DEVNULL, timeout=60)
    doc = json.loads(r.stdout)
    row = next(t for t in doc["data"]["tools"] if t["name"] == "lamboot-nvram")
    assert row["version"] == __version__ and row["toolkit_version"] == env_mod._toolkit_version()
    assert row["maturity"] == "beta"


def test_no_help_page_has_a_dash_in_its_prose():
    pages = [run("help").stdout] + [run("help", n).stdout for n in NAMES]
    for page in pages:
        assert "\u2014" not in page and "\u2013" not in page
