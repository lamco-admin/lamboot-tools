"""Subcommand help registry — the Python side of the suite help contract.

The bash tools declare subcommands via ``register_subcommand`` (13 fields,
0x1F-separated, in ``lib/lamboot-toolkit-help.sh``); ``scripts/registry-to-man``
renders man/website from that registry. Python tools can't be sourced, so they
declare the *same* 13 fields with :class:`Subcommand` and emit them in the
identical dump format via :func:`dump` (exposed by each tool as
``--dump-registry``), which ``registry-to-man`` consumes for Python tools.

Field order matches the bash record: name, aliases, category, summary, syntax,
args (|-joined ``flag:desc``), examples (||-joined), notes, offline_capable,
requires_root, see_also (comma-joined), doc_url, maturity.
"""
from __future__ import annotations

import dataclasses
import json
import textwrap

FS = "\x1f"  # LAMBOOT_HELP_FS — the bash registry field separator.


@dataclasses.dataclass(frozen=True)
class Subcommand:
    name: str
    category: str
    summary: str
    syntax: str
    args: "tuple[str, ...]" = ()
    examples: "tuple[str, ...]" = ()
    notes: str = ""
    offline_capable: bool = True
    requires_root: bool = False
    see_also: "tuple[str, ...]" = ()
    doc_url: str = ""
    maturity: str = "stable"
    aliases: "tuple[str, ...]" = ()
    requires_root_when: str = ""

    def record(self) -> str:
        """Serialize to the 13-field 0x1F record the bash registry produces."""
        return FS.join(
            (
                self.name,
                ",".join(self.aliases),
                self.category,
                self.summary,
                self.syntax,
                "|".join(a.replace("|", "/") for a in self.args),
                "||".join(self.examples),
                self.notes,
                "true" if self.offline_capable else "false",
                f"when:{self.requires_root_when}" if self.requires_root_when
                else ("true" if self.requires_root else "false"),
                ",".join(self.see_also),
                self.doc_url,
                self.maturity,
            )
        )


MATURITY = ("stable", "beta", "experimental")  # SPEC-LAMBOOT-TOOLKIT-V1 section 10


def validate(subcommands: "list[Subcommand]") -> "list[str]":
    """The problems in a registry: a maturity outside the spec's vocabulary.
    Empty when it is fine."""
    return [
        f"{s.name}: maturity '{s.maturity}' is not one of {', '.join(MATURITY)}"
        for s in subcommands
        if s.maturity not in MATURITY
    ]


def find(subcommands: "list[Subcommand]", name: str) -> "Subcommand | None":
    for s in subcommands:
        if s.name == name or name in s.aliases:
            return s
    return None


def offline_form_exists(subcommands: "list[Subcommand]", name: str) -> "bool | None":
    """Does the subcommand have an offline form? None when it isn't registered
    (the bash ``offline_form_exists`` returns 2 there)."""
    s = find(subcommands, name)
    return None if s is None else s.offline_capable


# Mirrors LAMBOOT_TOOL_DOC_BASE in lib/lamboot-toolkit-help.sh.
TOOL_DOC_BASE = "https://lamco.ai/products/lamboot-tools/tools"


def documented(tool_name: str, s: Subcommand) -> Subcommand:
    """``s`` with the tool's reference page as doc_url, when it names none."""
    return s if s.doc_url else dataclasses.replace(s, doc_url=f"{TOOL_DOC_BASE}/{tool_name}/")


def dump(
    tool_name: str,
    tool_version: str,
    toolkit_version: str,
    subcommands: "list[Subcommand]",
) -> str:
    """Emit the bash-compatible registry dump consumed by registry-to-man."""
    lines = [
        f"TOOL_NAME={tool_name}",
        f"TOOL_VERSION={tool_version}",
        f"TOOLKIT_VERSION={toolkit_version}",
        "---REGISTRY-BEGIN---",
        "\n".join(documented(tool_name, s).record() for s in subcommands),
        "---REGISTRY-END---",
    ]
    return "\n".join(lines) + "\n"


def _split_args(args: "tuple[str, ...]") -> "list[dict]":
    out = []
    for a in args:
        name, sep, desc = a.partition(":")
        out.append({"name": name, "description": desc if sep else ""})
    return out


def dump_json(
    tool_name: str,
    tool_version: str,
    toolkit_version: str,
    subcommands: "list[Subcommand]",
) -> str:
    """The registry as the JSON document the bash tools print for
    ``--dump-registry`` (shape: tests/support/registry.schema.json)."""
    doc = {
        "schema_version": "v1",
        "tool": tool_name,
        "version": tool_version,
        "toolkit_version": toolkit_version,
        "subcommands": [
            {
                "name": s.name,
                "aliases": list(s.aliases),
                "category": s.category,
                "summary": s.summary,
                "syntax": s.syntax,
                "args": _split_args(s.args),
                "examples": list(s.examples),
                "notes": s.notes,
                "offline_capable": s.offline_capable,
                "requires_root": s.requires_root and not s.requires_root_when,
                **({"requires_root_when": s.requires_root_when} if s.requires_root_when else {}),
                "see_also": list(s.see_also),
                "doc_url": s.doc_url,
                "maturity": s.maturity,
            }
            for s in (documented(tool_name, s) for s in subcommands)
        ],
    }
    return json.dumps(doc, separators=(",", ":"), ensure_ascii=False) + "\n"


# ── Help rendering ───────────────────────────────────────────────────────────
#
# The bash tools print these pages from lib/lamboot-toolkit-help.sh
# (print_full_listing and print_subcommand_detail). A Python tool renders the
# same pages from the same records, so `<tool> --help`, `<tool> help` and
# `<tool> help <subcommand>` read alike in every tool and the man pages and the
# website, which read the dump, can't disagree with them.


EXIT_CODES_LINES = (
    "  0 ok   1 error   2 partial   3 noop   4 unsafe",
    "  5 abort   6 not_applicable   7 prerequisite_missing   8 busy",
)


def _tags(s: Subcommand) -> str:
    tags = ""
    if s.offline_capable:
        tags += " [offline]"
    if s.requires_root_when:
        tags += " [root: part]"
    elif s.requires_root:
        tags += " [root]"
    if s.maturity in ("beta", "experimental"):
        tags += f" [{s.maturity}]"
    return tags


def render_listing(
    tool_name: str,
    subcommands: "list[Subcommand]",
    global_flags: "tuple[tuple[str, str], ...]",
) -> str:
    """The listing `--help` and `help` print: subcommands by category (first
    appearance order), then the global flags and the exit codes."""
    out = [f"Subcommand reference for {tool_name}", ""]
    categories: "list[str]" = []
    for s in subcommands:
        if s.category not in categories:
            categories.append(s.category)
    for cat in categories:
        out.append(f"{cat}:")
        for s in subcommands:
            if s.category != cat:
                continue
            display = f"{s.name} ({','.join(s.aliases)})" if s.aliases else s.name
            out.append(f"  {display:<28} {s.summary}{_tags(s)}")
        out.append("")
    out.append("Global flags (every subcommand):")
    for flag, description in global_flags:
        out.append(f"  {flag:<22} {description}")
    out += ["", "Exit codes:", *EXIT_CODES_LINES]
    return "\n".join(out) + "\n"


def render_detail(tool_name: str, s: Subcommand, offline_text: "str | None" = None) -> str:
    """The deep page of one subcommand, in the bash tools' layout. A tool whose
    offline form isn't ``--offline DISK`` passes the sentence for its own."""
    s = documented(tool_name, s)
    out = [f"{tool_name} {s.name}"]
    if s.aliases:
        out.append(f"Aliases: {','.join(s.aliases)}")
    out += [f"Category: {s.category}", f"Maturity: {s.maturity}", "", f"  {s.summary}", "",
            "SYNTAX:", f"  {s.syntax}", ""]
    if s.args:
        out.append("ARGUMENTS:")
        parts = [_split_args((a,))[0] for a in s.args]
        width = max(len(p["name"]) for p in parts)
        out += [f"  {p['name']:<{width}}  {p['description']}" for p in parts]
        out.append("")
    if s.examples:
        out.append("EXAMPLES:")
        out += [f"  {e}" for e in s.examples]
        out.append("")
    if s.notes:
        out.append("NOTES:")
        out += [f"  {line}" for line in textwrap.wrap(s.notes, 76)]
        out.append("")
    if offline_text is None:
        offline_text = "Yes, supports --offline DISK" if s.offline_capable else "No, requires an online system"
    out += ["OFFLINE:", f"  {offline_text}", ""]
    if s.requires_root_when:
        out += ["PRIVILEGE:", f"  Requires root only when {s.requires_root_when}", ""]
    elif s.requires_root:
        out += ["PRIVILEGE:", "  Requires root (sudo)", ""]
    else:
        out += ["PRIVILEGE:", "  Runs unprivileged", ""]
    if s.see_also:
        out += ["SEE ALSO:", f"  {', '.join(s.see_also)}", ""]
    if s.doc_url:
        out += ["DOCUMENTATION:", f"  {s.doc_url}"]
    return "\n".join(out).rstrip("\n") + "\n"
