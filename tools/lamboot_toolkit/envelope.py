"""Toolkit JSON envelope — byte-compatible with the bash suite's `emit_json`.

`lamboot-inspect` is the suite's one Python tool. To keep it indistinguishable
from its bash siblings on the outside, every `--json` output uses the *same*
envelope the shared library emits (`lib/lamboot-toolkit-lib.sh` :: `emit_json`,
per `SPEC-LAMBOOT-TOOLKIT-V1` §5): the same top-level keys in the same order,
the same `findings[]` shape, the same `summary.status` vocabulary, and the same
`run_id`/`timestamp` formats. A fleet aggregator consuming both bash and Python
tool output sees one schema.

This module owns the envelope; it has no I/O policy of its own beyond a final
`emit()` that writes compact JSON to a stream.
"""
from __future__ import annotations

import dataclasses
import datetime as _dt
import json
import os
import pathlib
import re
import socket
import sys
from typing import Optional, TextIO

# Mirrors LAMBOOT_TOOLKIT_SCHEMA_VERSION in lib/lamboot-toolkit-lib.sh.
SCHEMA_VERSION = "v1"

# Severity vocabulary (matches the bash lib's add_finding severities).
SEV_CRITICAL = "critical"
SEV_ERROR = "error"
SEV_WARNING = "warning"
SEV_INFO = "info"
_SEVERITY_ORDER = (SEV_CRITICAL, SEV_ERROR, SEV_WARNING, SEV_INFO)

# Aggregate status vocabulary (summary.status), per §5.2.
STATUS_PASS = "pass"
STATUS_WARN = "warn"
STATUS_FAIL = "fail"
STATUS_NOOP = "noop"
STATUS_ERROR = "error"
STATUS_UNSAFE = "unsafe"
STATUS_ABORT = "abort"


@dataclasses.dataclass
class Finding:
    """One finding — the same shape the bash lib's `add_finding` records.

    `severity` is one of the SEV_* constants; `status` is the per-finding
    outcome (`pass`/`warn`/`fail`/`info`/`skip`). `remediation` carries the
    optional `{summary, command, doc_url}` an operator can act on.
    """

    id: str
    category: str
    severity: str
    status: str
    title: str
    message: str = ""
    context: dict = dataclasses.field(default_factory=dict)
    remediation: Optional[dict] = None

    def to_dict(self) -> dict:
        return {
            "id": self.id,
            "category": self.category,
            "severity": self.severity,
            "status": self.status,
            "title": self.title,
            "message": self.message,
            "context": self.context,
            "remediation": self.remediation,
        }


def remediation(summary: str, command: str = "", doc_url: str = "") -> dict:
    return {"summary": summary, "command": command, "doc_url": doc_url}


RISKS = ("safe", "moderate", "destructive")


def _quote_word(word: str) -> str:
    if word and re.fullmatch(r"[A-Za-z0-9_@%+=:,./-]+", word):
        return word
    return "'" + word.replace("'", "'\\''") + "'"


def remediation_for(
    finding_id: str,
    summary: str,
    command: str = "",
    risk: "Optional[str]" = None,
    argv: "Optional[list[str]]" = None,
) -> dict:
    """The twin of ``remediation_json ID SUMMARY [COMMAND [RISK [ARGV...]]]``:
    the text form {summary, command, doc_url}, or with an ``argv`` the argv
    form that adds ``action`` (the argv as a list of strings) and ``risk``
    (safe, moderate or destructive; empty means moderate). A bad risk or an
    empty argv gives the text form, so an action nobody can run isn't published.
    """
    url = finding_doc_url(finding_id)
    if argv:
        risk = risk or "moderate"
        if risk in RISKS and argv[0]:
            words = list(argv)
            shown = " ".join(_quote_word(w) for w in words)
            if words[0] != "sudo":
                shown = "sudo " + shown
            return {"summary": summary, "command": shown, "doc_url": url, "action": words, "risk": risk}
    return {"summary": summary, "command": command, "doc_url": url}


def status_for_exit(exit_code: int, warning_count: int) -> str:
    """Map an exit code to `summary.status`, byte-identical to the bash lib's
    `emit_json` (`lib/lamboot-toolkit-lib.sh`): the status is a function of the
    exit code (plus the warning count for the success case), NOT of finding
    severity. Keeping this identical means a fleet aggregator reads one rule for
    bash and Python tools alike.
    """
    if exit_code == 0:
        return STATUS_WARN if warning_count > 0 else STATUS_PASS
    if exit_code == 2:
        return STATUS_FAIL
    if exit_code == 3:
        return STATUS_NOOP
    if exit_code == 4:
        return STATUS_UNSAFE
    if exit_code == 5:
        return STATUS_ABORT
    return STATUS_ERROR


def _toolkit_version() -> str:
    """Resolve the unified toolkit version.

    Prefer the env var the suite's tools share; fall back to reading the
    sibling lib in a source checkout; finally a bundled constant kept in sync
    at release time. The per-tool version is the package `__version__`.
    """
    env = os.environ.get("LAMBOOT_TOOLKIT_VERSION")
    if env:
        return env
    here = pathlib.Path(__file__).resolve()
    for parent in here.parents:
        # A source checkout keeps the library in lib/; an installed tree
        # (LIBDIR) holds it beside the Python packages.
        for lib in (parent / "lib" / "lamboot-toolkit-lib.sh", parent / "lamboot-toolkit-lib.sh"):
            if not lib.is_file():
                continue
            try:
                for line in lib.read_text().splitlines():
                    if "LAMBOOT_TOOLKIT_VERSION=" in line:
                        return line.split("=", 1)[1].strip().strip('"')
            except OSError:
                pass
    return "0.8.2"


def make_run_id(now: _dt.datetime, rand_hex: str) -> str:
    """`<ISO-with-dashes>-<6hex>` — matches the bash `LAMBOOT_RUN_ID` format.

    Time + randomness are injected so callers stay testable/deterministic.
    """
    stamp = now.strftime("%Y-%m-%dT%H-%M-%S")
    return f"{stamp}-{rand_hex[:6]}"


def build(
    *,
    tool: str,
    version: str,
    command: str,
    exit_code: int,
    findings: "list[Finding]",
    data: Optional[dict] = None,
    dry_run: bool = False,
    actions_taken: Optional[list] = None,
    backup_dir: Optional[str] = None,
    toolkit_version: Optional[str] = None,
    now: Optional[_dt.datetime] = None,
    run_id: Optional[str] = None,
    host: Optional[str] = None,
) -> dict:
    """Assemble the envelope dict with the suite's key order.

    `data` is an inspect-specific extension block (the parsed trust-log,
    boot-log, etc.). It is additive: bash tools omit it, so a consumer keys off
    `findings` for the common contract and `data` when it wants the detail.
    """
    now = now or _dt.datetime.now(_dt.timezone.utc)
    if run_id is None:
        run_id = make_run_id(now, os.urandom(3).hex())
    counts = {s: 0 for s in _SEVERITY_ORDER}
    for f in findings:
        if f.severity in counts:
            counts[f.severity] += 1
    env = {
        "schema_version": SCHEMA_VERSION,
        "tool": tool,
        "version": version,
        "toolkit_version": toolkit_version or _toolkit_version(),
        "timestamp": now.strftime("%Y-%m-%dT%H:%M:%SZ"),
        "host": host if host is not None else socket.gethostname(),
        "run_id": run_id,
        "command": command,
        "dry_run": dry_run,
        "exit_code": exit_code,
        "summary": {
            "status": status_for_exit(exit_code, counts[SEV_WARNING]),
            "findings_total": len(findings),
            "findings_by_severity": counts,
        },
        "findings": [f.to_dict() for f in findings],
        "actions_taken": actions_taken or [],
        "backup_dir": backup_dir,
    }
    if data is not None:
        env["data"] = data
    return env


def emit(envelope: dict, stream: TextIO) -> None:
    json.dump(envelope, stream, separators=(",", ":"))
    stream.write("\n")


_SECRET_OPTION = re.compile(r"^--([a-z0-9-]+-)?(passphrase|password|token|secret)$")
_SECRET_SOURCES = ("env:", "file:", "fd:")
_WEBHOOK_HOSTS = ("hooks.slack.com/services/", "discord.com/api/webhooks/",
                  "discordapp.com/api/webhooks/")
_NEEDS_QUOTES = re.compile(r"""[\s'"\\$`;&|<>(){}\x00-\x1f\x7f]""")


def _redact_url(text: str) -> str:
    """Mirror of ``_redact_url_into`` in the bash library: a whole Slack or
    Discord webhook becomes ***, else the userinfo and every query value."""
    if any(h in text for h in _WEBHOOK_HOSTS):
        return "***"
    if "://" not in text:
        return text
    scheme, rest = text.split("://", 1)
    cut = len(rest)
    for ch in "/?#":
        i = rest.find(ch)
        if i != -1:
            cut = min(cut, i)
    auth, tail = rest[:cut], rest[cut:]
    if "@" in auth:
        auth = "***@" + auth.rsplit("@", 1)[1]
    frag = ""
    if "#" in tail:
        tail, frag = tail.split("#", 1)
        frag = "#" + frag
    if "?" in tail:
        path, query = tail.split("?", 1)
        parts = [p.split("=", 1)[0] + "=***" if "=" in p else p for p in query.split("&")]
        if query == "":
            parts = []
        tail = path + "?" + "&".join(parts)
    return f"{scheme}://{auth}{tail}{frag}"


def _redact_secret(text: str) -> str:
    if text == "prompt" or text.startswith(_SECRET_SOURCES):
        return text
    return "***"


def redact_argv_line(words: "list[str]") -> str:
    """The ``command`` field: words joined by single spaces, a word a shell
    would split quoted in single quotes, secrets replaced by ***. Same rules
    and the same test table (tests/fixtures/small/argv-redaction.json) as the
    bash ``redact_argv_line``. A record for reading, never for eval."""
    out = []
    want_secret = False
    after_dd = False
    for w in words:
        shown = w
        if want_secret:
            want_secret = False
            shown = _redact_secret(w)
        elif after_dd:
            shown = _redact_url(w)
        elif w == "--":
            after_dd = True
        elif w.startswith("--"):
            name = w.split("=", 1)[0]
            if _SECRET_OPTION.match(name.lower()):
                if "=" in w:
                    shown = name + "=" + _redact_secret(w.split("=", 1)[1])
                else:
                    want_secret = True
            elif "=" in w:
                shown = name + "=" + _redact_url(w.split("=", 1)[1])
        else:
            shown = _redact_url(w)
        if shown == "" or shown.startswith("#") or _NEEDS_QUOTES.search(shown):
            shown = "'" + shown.replace("'", "'\\''") + "'"
        out.append(shown)
    return " ".join(out)


def command_line(argv: "Optional[list[str]]" = None, tool: "Optional[str]" = None) -> str:
    """The running tool's own command line for the envelope: its name and the
    arguments it was started with, through :func:`redact_argv_line`. Defaults
    to ``sys.argv``; pass it as ``command=`` to :func:`build`."""
    if argv is None:
        argv = sys.argv[1:]
    name = tool if tool is not None else os.path.basename(sys.argv[0])
    return redact_argv_line([name, *argv])


# One base for every finding page; mirrors LAMBOOT_DOC_BASE in
# lib/lamboot-toolkit-lib.sh. tests/support/embed-schema.py copies it here, and
# tests/lib-docurl.bats compares the two functions.
DOC_BASE = "https://lamco.ai/products/lamboot-tools/findings"

_FAMILIES_FILE = "lamboot-finding-families.tsv"
_families_cache = {}


def _families_table():
    """(page ids, [(regex, family page)]) from lamboot-finding-families.tsv, read
    once per directory. The file is looked up like the library's other files:
    $LAMBOOT_LIB_DIR, the directory the package is installed in, a checkout's
    lib/, then /usr/lib/lamboot-tools. A missing file gives an empty table, so
    every id is its own page."""
    here = os.path.dirname(os.path.abspath(__file__))
    if os.environ.get("LAMBOOT_LIB_DIR"):
        dirs = [os.environ["LAMBOOT_LIB_DIR"]]
    else:
        dirs = [os.path.dirname(here), os.path.join(os.path.dirname(os.path.dirname(here)), "lib"),
                "/usr/lib/lamboot-tools"]
    for d in dirs:
        path = os.path.join(d, _FAMILIES_FILE)
        if path in _families_cache:
            return _families_cache[path]
        if not os.path.isfile(path):
            continue
        pages, families = set(), []
        try:
            with open(path, encoding="utf-8") as fh:
                for line in fh:
                    kind, _, rest = line.rstrip("\n").partition("\t")
                    if kind == "page":
                        pages.add(rest)
                    elif kind == "family":
                        regex, _, page = rest.partition("\t")
                        families.append((re.compile(regex), page))
        except (OSError, re.error):
            continue
        _families_cache[path] = (pages, families)
        return pages, families
    return set(), []


def finding_page_id(finding_id: str) -> str:
    """The page that documents a finding: the id itself when the table lists it,
    the family page when it matches a family pattern, else the id."""
    if "\t" in finding_id or "\n" in finding_id:
        return finding_id
    pages, families = _families_table()
    if finding_id in pages:
        return finding_id
    for regex, page in families:
        if regex.search(finding_id):
            return page
    return finding_id


def finding_doc_url(finding_id: str) -> str:
    """Documentation URL of a finding: base/<page id>/, byte-identical to the
    bash ``finding_doc_url``. ``A-Za-z0-9._+-`` stay, every other byte is
    percent-encoded. An empty id is an error (fail closed)."""
    if not finding_id:
        raise ValueError("finding id must not be empty")
    out = []
    for b in finding_page_id(finding_id).encode("utf-8"):
        c = chr(b)
        if c.isascii() and (c.isalnum() or c in "._+-"):
            out.append(c)
        else:
            out.append("%%%02X" % b)
    return f"{DOC_BASE}/{''.join(out)}/"


# The text between the markers is generated from lib/lamboot-envelope.schema.json
# by tests/support/embed-schema.py; edit the JSON file, then run the script.
# BEGIN EMBEDDED SCHEMA
_ENVELOPE_SCHEMA_JSON = r'''
{
  "$schema": "https://json-schema.org/draft/2020-12/schema",
  "$id": "urn:lamco:lamboot-tools:envelope:v1",
  "title": "lamboot-tools JSON envelope",
  "description": "The document every lamboot-tools tool prints with --json. Fields not listed here may appear (additive changes keep schema_version v1).",
  "type": "object",
  "required": [
    "schema_version", "tool", "version", "toolkit_version", "timestamp", "host",
    "run_id", "command", "dry_run", "exit_code", "summary", "findings",
    "actions_taken", "backup_dir"
  ],
  "properties": {
    "schema_version": {"const": "v1"},
    "tool": {"type": "string", "minLength": 1},
    "version": {"type": "string"},
    "toolkit_version": {"type": "string"},
    "timestamp": {"type": "string", "pattern": "^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$"},
    "host": {"type": "string"},
    "run_id": {"type": "string", "pattern": "^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}-[0-9]{2}-[0-9]{2}-[0-9a-f]{6}$"},
    "command": {"type": "string"},
    "dry_run": {"type": "boolean"},
    "exit_code": {"type": "integer", "minimum": 0, "maximum": 255},
    "summary": {
      "type": "object",
      "required": ["status", "findings_total", "findings_by_severity"],
      "properties": {
        "status": {"enum": ["pass", "warn", "fail", "noop", "error", "unsafe", "abort"]},
        "findings_total": {"type": "integer", "minimum": 0},
        "findings_by_severity": {
          "type": "object",
          "required": ["critical", "error", "warning", "info"],
          "properties": {
            "critical": {"type": "integer", "minimum": 0},
            "error": {"type": "integer", "minimum": 0},
            "warning": {"type": "integer", "minimum": 0},
            "info": {"type": "integer", "minimum": 0}
          }
        },
        "fail_on": {"enum": ["info", "warning", "error", "critical", "none"], "description": "Present when the tool filters: the lowest severity that makes the run fail."},
        "min_severity": {"enum": ["info", "warning", "error", "critical", "none"], "description": "Present when the tool filters: findings below it are counted but left out of findings[]."},
        "findings_hidden": {"type": "integer", "minimum": 0, "description": "Present when the tool filters: how many findings min_severity left out of findings[]."}
      }
    },
    "findings": {"type": "array", "items": {"$ref": "#/$defs/finding"}},
    "actions_taken": {"type": "array", "items": {"$ref": "#/$defs/action"}},
    "backup_dir": {"type": ["string", "null"]},
    "data": {"type": "object", "description": "Tool-specific detail block (lamboot-nvram, lamboot-inspect)."}
  },
  "$defs": {
    "finding": {
      "type": "object",
      "required": ["id", "category", "severity", "status", "title", "message", "context", "remediation"],
      "properties": {
        "id": {"type": "string", "minLength": 1},
        "category": {"type": "string"},
        "severity": {"enum": ["critical", "error", "warning", "info"]},
        "status": {"enum": ["pass", "warn", "fail", "skip"]},
        "title": {"type": "string"},
        "message": {"type": "string"},
        "context": {"type": "object"},
        "remediation": {"type": ["object", "null"], "properties": {
          "summary": {"type": "string"},
          "command": {"type": "string"},
          "doc_url": {"type": "string"},
          "action": {"type": "array", "items": {"type": "string"}, "minItems": 1, "description": "The fix as an argv a program can run without a shell; never sudo."},
          "risk": {"enum": ["safe", "moderate", "destructive"]}
        }}
      }
    },
    "action": {
      "type": "object",
      "required": ["action", "target", "result", "reversible", "backup_ref", "dry_run", "details"],
      "properties": {
        "action": {"type": "string"},
        "target": {"type": "string"},
        "result": {"enum": ["ok", "fail", "skipped", "abort"]},
        "reversible": {"type": "boolean"},
        "backup_ref": {"type": ["string", "null"]},
        "dry_run": {"type": "boolean"},
        "details": {"type": "object"}
      }
    }
  }
}
'''
# END EMBEDDED SCHEMA


def schema(tool: "Optional[str]" = None) -> dict:
    """The `--json-schema` payload: the same draft 2020-12 schema the bash
    tools print (``lib/lamboot-envelope.schema.json``). With ``tool`` the title,
    the ``$id`` and the ``tool`` property carry that tool's name, as the bash
    ``print_tool_schema`` does."""
    doc = json.loads(_ENVELOPE_SCHEMA_JSON)
    if tool is None:
        return doc
    if not re.fullmatch(r"[a-z0-9][a-z0-9-]*", tool):
        raise ValueError(f"not a tool name: {tool!r}")
    doc["title"] = f"{tool} JSON envelope"
    doc["$id"] = f"{doc['$id']}:{tool}"
    doc["properties"]["tool"] = {"const": tool}
    return doc
