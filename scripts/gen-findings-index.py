#!/usr/bin/env python3
"""Write the finding pages, their index and the website handoff files.

Usage: gen-findings-index.py [--root DIR] [--inspect-dir DIR] [--check] [ACTION...]

Actions (default: all):
  catalog    docs/findings/catalog.json, from scripts/gen-id-catalog.py
  pages      docs/findings/<id>.md for every id and family
  index      docs/findings/INDEX.md
  aliases    docs/findings/aliases.json and a page for each renamed or retired id
  families   lib/lamboot-finding-families.tsv, the table finding_doc_url reads
  handoff    docs/handoff/*.json, bundled-versions and the registries

With --check nothing is written; the exit status is 1 when any generated file
differs from a fresh run, and the differing paths are printed.

A page's prose comes from docs/findings/_source/*.json (one object per id with
meaning, decides, fix, related, wont, example and review). Everything else on a
page is read from the catalog, so a page can't disagree with the code.
"""
import argparse
import importlib.util
import json
import os
import re
import shlex
import subprocess
import sys

ROOT_DEFAULT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

TOOL_ORDER = [
    "lamboot-diagnose", "lamboot-doctor", "lamboot-migrate", "lamboot-repair", "lamboot-esp",
    "lamboot-backup", "lamboot-signing-keys", "lamboot-uki-build", "lamboot-nvram",
    "lamboot-toolkit", "lamboot-inspect", "lamboot-pve-setup", "lamboot-pve-fleet",
    "lamboot-pve-migrate", "lib",
]
TOOL_TITLES = {
    "lib": "Shared library (any tool)",
}
REGISTRY_TOOLS = {
    "lamboot-backup": "tools/lamboot-backup", "lamboot-diagnose": "tools/lamboot-diagnose",
    "lamboot-doctor": "tools/lamboot-doctor", "lamboot-esp": "tools/lamboot-esp",
    "lamboot-migrate": "tools/lamboot-migrate", "lamboot-nvram": "tools/lamboot-nvram",
    "lamboot-repair": "tools/lamboot-repair", "lamboot-signing-keys": "tools/lamboot-signing-keys",
    "lamboot-toolkit": "tools/lamboot-toolkit", "lamboot-uki-build": "tools/lamboot-uki-build",
    "lamboot-pve-fleet": "pve/tools/lamboot-pve-fleet", "lamboot-pve-migrate": "pve/tools/lamboot-pve-migrate",
    "lamboot-pve-setup": "pve/tools/lamboot-pve-setup",
    "lamboot-pve-monitor": "pve/tools/lamboot-pve-monitor", "lamboot-pve-ovmf-vars": "pve/tools/lamboot-pve-ovmf-vars",
    "lamboot-inspect": "tools/lamboot-inspect",
}
COMMON_FLAGS = {
    "--help", "-h", "--version", "--json", "--json-schema", "--verbose", "-v", "--quiet", "-q", "--no-color",
    "--dry-run", "--yes", "-y", "--force", "--auto", "--offline", "--suggest-next-command", "--backup-dir",
    "--with-remediation", "--dump-registry",
}
# Programs a finding may tell you to run that aren't part of this toolkit.
EXTERNAL_COMMANDS = {
    "apt", "apt-get", "blkid", "btrfs", "cat", "cp", "snapper", "dnf", "dracut", "efibootmgr", "fdisk", "findmnt", "fsck.fat", "grep", "grub-mkconfig", "grub2-mkconfig", "kdumpctl",
    "kernel-install", "lamboot-capcheck", "lamboot-install", "less", "lsblk", "mokutil", "mount", "pacman",
    "qm", "reboot", "sbctl", "sgdisk", "systemctl", "update-initramfs", "umount", "zypper", "mkinitcpio",
    "virt-fw-vars", "journalctl", "ls", "sudo", "chmod",
}

DEFAULT_WONT = {
    "lamboot-diagnose": "lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.",
    "lamboot-inspect": "lamboot-inspect only reads the boot artefacts. It never changes the system.",
    "lamboot-doctor": ("lamboot-doctor never applies a critical fix on its own. A critical step always needs a typed "
                       "confirmation, even with `--yes` or `--auto`, and a warning-level step is never applied "
                       "without you choosing it."),
    "lamboot-migrate": ("lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the "
                        "operation you named, and the words `restore-running-disk` and `remove-grub` need typing "
                        "whatever flags you give. `--dry-run` prints the plan and changes nothing."),
    "lamboot-repair": ("lamboot-repair runs only the steps within `--risk-limit` (moderate by default) and skips a "
                       "riskier one. A step that carries a confirmation word takes `--yes` or the word typed (`--auto` "
                       "too for the step that unmounts the ESP), and `--plan-only` changes nothing."),
    "lamboot-esp": ("`lamboot-esp clean` removes nothing without `--apply`; it then asks for a confirmation that `--yes` "
                    "answers, and it never removes a boot loader, UKI or BLS entry that something still uses."),
    "lamboot-backup": "lamboot-backup restore asks for confirmation before it writes, and `--dry-run` writes nothing.",
    "lamboot-signing-keys": "lamboot-signing-keys never enrolls a key into firmware by itself; enrollment is a step you confirm at the next boot.",
    "lamboot-uki-build": "lamboot-uki-build writes only the file you name and never changes the running system.",
    "lamboot-nvram": "lamboot-nvram clean removes nothing without `--apply`, and it takes a backup before it does.",
    "lamboot-toolkit": "lamboot-toolkit only inspects and dispatches; it changes nothing itself.",
    "lamboot-pve-setup": "lamboot-pve-setup changes a VM only when you run `setup` or `teardown` for that VM.",
    "lamboot-pve-fleet": "lamboot-pve-fleet changes a VM only when you run a subcommand that sets one up.",
    "lamboot-pve-migrate": "lamboot-pve-migrate acts only on the VM you name.",
    "lib": "This finding reports why a run stopped. The tool changed nothing after it.",
}


# Ids whose subcommand only reads: for these the "won't do" text says so, not the tool's general rule.
READ_ONLY_ID = re.compile(
    r"^(migrate\.(verify|status)\.|esp\.(filesystem|partition|fallback|fstab|inventory|stale|not_found)|"
    r"backup\.(list|show|verify)\.|keys\.(inspect|status|mok_list)\.|ukibuild\.(inspect|verify)\.|"
    r"pve\.(vm|integration|hookscript)\.|fleet\.(inventory|status|report|verify)|nvram\.(category_skipped|loader_unknown))")


def load_module(path, name):
    spec = importlib.util.spec_from_file_location(name, path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def read(path):
    with open(path, encoding="utf-8") as fh:
        return fh.read()


def js(obj):
    return json.dumps(obj, indent=1, ensure_ascii=False) + "\n"


# ── addresses, history, aliases ─────────────────────────────────────────────

PAGE_ID_CHARS = re.compile(r"^[A-Za-z0-9._-]+$")
FAMILIES_TSV = "lib/lamboot-finding-families.tsv"
ALIASES_SRC = "docs/findings/_source/data/aliases.json"
HISTORY_SRC = "docs/findings/_source/data/finding-history.json"
CURRENT_VERSION = "0.10.1"
# The ids were renamed once, in 0.10.0: aliases.json lists what 0.9.2 printed and
# 0.10.0 doesn't, and that doesn't move with a later release.
LAST_RELEASE = "0.9.2"
RENAMED_IN = "0.10.0"


def doc_base(root):
    m = re.search(r'^LAMBOOT_DOC_BASE="([^"]+)"$', read(os.path.join(root, "lib/lamboot-toolkit-lib.sh")), re.M)
    if not m:
        raise SystemExit("gen-findings-index: LAMBOOT_DOC_BASE not found in the library")
    return m.group(1)


def page_url(base, page_id):
    if not PAGE_ID_CHARS.match(page_id):
        raise SystemExit("gen-findings-index: page id %r has a character a URL would need to encode" % page_id)
    return "%s/%s/" % (base, page_id)


def load_history(root):
    path = os.path.join(root, HISTORY_SRC)
    return json.loads(read(path)) if os.path.exists(path) else dict(scanned=[], unscannable=[], ids={})


def load_aliases(root):
    path = os.path.join(root, ALIASES_SRC)
    return json.loads(read(path))["aliases"] if os.path.exists(path) else []


def since_of(history, key, tool):
    """(version, is_floor): the first release whose code the scan found the id in.
    is_floor is true for the oldest release scanned, which means "at or before"."""
    if tool == "lamboot-inspect":
        return None, False
    rng = history["ids"].get(key)
    if not rng:
        return CURRENT_VERSION, False
    return rng[0], bool(history["scanned"]) and rng[0] == history["scanned"][0]


def since_text(version, floor):
    return "%s or earlier" % version if floor else version


def check_aliases(cat, history, aliases):
    current = {e["id"] for e in cat["ids"] + cat["families"]}
    listed = {a["old"] for a in aliases}
    problems = []
    for a in aliases:
        if a["old"] in current:
            problems.append("%s is a current id and also listed as an alias" % a["old"])
        if a["new"] is not None and a["new"] not in current:
            problems.append("%s: its replacement %s isn't in the catalog" % (a["old"], a["new"]))
        if a["status"] not in ("renamed", "retired", "became_family"):
            problems.append("%s: unknown status %r" % (a["old"], a["status"]))
    for key, (first, last) in sorted(history["ids"].items()):
        if last in (LAST_RELEASE, history["scanned"][-1]) and key not in current and key not in listed:
            problems.append("%s was printed by %s, isn't a current id and has no alias" % (key, last))
    if problems:
        raise SystemExit("gen-findings-index: " + "; ".join(problems))


def aliases_json(aliases):
    return [dict(old=a["old"], new=a["new"], status=a["status"], since=RENAMED_IN)
            for a in sorted(aliases, key=lambda a: a["old"])]


def render_alias_page(a, base, by_id):
    word = {"renamed": "renamed", "retired": "retired", "became_family": "replaced by a family of ids"}[a["status"]]
    out = ["# %s" % a["old"], "", "<!-- finding-meta", "__META__", "-->", ""]
    out.append("This finding id is %s: lamboot-tools %s printed it, and %s doesn't." % (word, LAST_RELEASE, RENAMED_IN))
    if a["new"]:
        out.append("The finding to look for now is [`%s`](%s.md)." % (a["new"], a["new"]))
    out += ["", "## Facts", "",
            "- Status: %s" % a["status"].capitalize(),
            "- Tool: `%s`" % a["tool"],
            "- Last printed by: %s" % LAST_RELEASE,
            "- Not printed since: %s" % RENAMED_IN]
    if a["new"]:
        out.append("- Replaced by: [`%s`](%s.md)" % (a["new"], a["new"]))
    out += ["", "## What changed", "", "In %s: %s" % (LAST_RELEASE, a["was"]), "",
            "In %s: %s" % (RENAMED_IN, a["now"]), "", "## What to do", ""]
    if a["new"]:
        out.append("A script that matches on `%s` needs to match `%s` for %s and later. A script that has to read both "
                   "versions can match either id. The full list of renamed and retired ids is in "
                   "[aliases.json](aliases.json)." % (a["old"], a["new"], RENAMED_IN))
    else:
        out.append("Nothing replaces this id. The full list of renamed and retired ids is in [aliases.json](aliases.json).")
    out.append("")
    meta = dict(id=a["old"], kind=a["status"], title="Finding id %s" % word, tool=a["tool"], tools=[a["tool"]],
                replaced_by=a["new"], last_release=LAST_RELEASE, removed_in=RENAMED_IN,
                url=page_url(base, a["old"]), needs_review=False)
    text = "\n".join(out).rstrip("\n") + "\n"
    return text.replace("__META__", json.dumps(meta, ensure_ascii=False), 1)


def render_families_tsv(cat, aliases):
    lines = ["# Generated by scripts/gen-findings-index.py from docs/findings/catalog.json; don't edit by hand.",
             "# Read by finding_doc_url (lib/lamboot-toolkit-lib.sh) and lamboot_toolkit.envelope. Tab-separated.",
             "# family<TAB>ERE<TAB>page id: an id that has no page of its own and matches the ERE links to that page.",
             "# page<TAB>id: an id with a page of its own (a fixed id, a family, a listed instance, a retired id).",
             "# The family lines come first."]
    for f in cat["families"]:
        lines.append("family\t%s\t%s" % (f["match"], f["id"]))
    pages = {e["id"] for e in cat["ids"] + cat["families"]}
    for f in cat["families"]:
        pages.update(f.get("instances", []))
    pages.update(a["old"] for a in aliases)
    for pid in sorted(pages):
        if not PAGE_ID_CHARS.match(pid):
            raise SystemExit("gen-findings-index: page id %r has a character outside letters, digits, dot, underscore and hyphen" % pid)
        lines.append("page\t%s" % pid)
    return "\n".join(lines) + "\n"


# ── registries ──────────────────────────────────────────────────────────────

def dump_registries(root, inspect_dir, previous_dir):
    out = {}
    env = dict(os.environ, LAMBOOT_LIB_DIR=os.path.join(root, "lib"), LC_ALL="C.UTF-8")
    tmp = os.environ.get("TMPDIR", "/var/tmp")
    env["TMPDIR"] = tmp
    for tool, rel in sorted(REGISTRY_TOOLS.items()):
        path = os.path.join(root, rel)
        if not os.path.exists(path):
            continue
        res = subprocess.run([path, "--dump-registry"], env=env, capture_output=True, text=True, timeout=60,
                             stdin=subprocess.DEVNULL)
        try:
            out[tool] = json.loads(res.stdout)
        except ValueError:
            raise SystemExit("gen-findings-index: %s --dump-registry did not print JSON" % tool)
    return out


def flags_in(text):
    return set(re.findall(r"(?<![\w-])(--?[A-Za-z][\w-]*)", text or ""))


def registry_flags(reg, sub=None):
    flags = set()
    for s in reg["subcommands"]:
        if sub is not None and s is not sub:
            continue
        flags |= flags_in(s.get("syntax", ""))
        for a in s.get("args", []):
            flags |= flags_in(a["name"])
    return flags


def split_commands(cmd):
    """Parts of a command line joined with && or ||."""
    return [p.strip() for p in re.split(r"\s*(?:&&|\|\|)\s*", cmd) if p.strip()]


def validate_command(cmd, regs):
    """A list of problems with a command line; empty when it checks out."""
    problems = []
    for part in split_commands(cmd):
        try:
            words = shlex.split(part)
        except ValueError:
            return ["can't be parsed as a command line"]
        while words and words[0] == "sudo":
            words = words[1:]
        if not words:
            continue
        prog = words[0]
        if prog in regs:
            reg = regs[prog]
            rest = words[1:]
            sub = None
            if rest and not rest[0].startswith("-"):
                for s in reg["subcommands"]:
                    if rest[0] == s["name"] or rest[0] in s.get("aliases", []):
                        sub = s
                        break
                if sub is None:
                    positional = any(not a["name"].startswith("-") and a["name"].isupper()
                                     for s in reg["subcommands"] for a in s.get("args", []))
                    names = [s["name"] for s in reg["subcommands"]]
                    if not positional and not rest[0].startswith("<"):
                        problems.append("%s has no subcommand '%s' (it has: %s)" % (prog, rest[0], ", ".join(names)))
                        continue
            allowed = COMMON_FLAGS | registry_flags(reg, sub)
            for w in rest:
                if w.startswith("-") and not w.startswith("<"):
                    flag = w.split("=", 1)[0]
                    if flag not in allowed:
                        problems.append("%s%s has no option %s" % (prog, " " + sub["name"] if sub else "", flag))
        elif prog.startswith("lamboot-") and prog not in EXTERNAL_COMMANDS:
            problems.append("%s isn't a tool in this toolkit" % prog)
        elif prog not in EXTERNAL_COMMANDS and not prog.startswith("<"):
            problems.append("%s isn't a program the pages know" % prog)
    return problems


def runnable(cmd):
    return bool(cmd) and not re.search(r"\s{2,}\(|^See |^<|^\(|\(run |^Install ", cmd) and "<hint>" not in cmd


# ── pages ───────────────────────────────────────────────────────────────────

def esc_cell(text):
    return text.replace("|", "\\|").replace("\n", " ")


def cap(text, n=260):
    text = " ".join(text.split())
    if len(text) <= n:
        return text
    cut = text[:n].rsplit(" ", 1)[0]
    return cut + "..."


def code_span(text):
    text = text.replace("`", "'")
    return "`%s`" % text if text else ""


def sev_sort(s):
    order = ["critical", "error", "warning", "info"]
    return order.index(s) if s in order else 9


def render_page(entry, prose, regs, catalog_by_id, family=False, instance_of=None, site=None):
    p = dict(prose.get(instance_of["id"], {})) if instance_of else {}
    if instance_of:
        p.pop("review", None)
    p.update(prose.get(entry["id"], {}))
    if instance_of:
        p["related"] = [instance_of["id"]] + [r for r in p.get("related", []) if r != instance_of["id"]]
    review = []
    if not p.get("meaning"):
        review.append("No explanation has been written for this id yet. What follows is read from the code.")
    if p.get("review"):
        review.append(p["review"])
    out = ["# %s" % entry["id"], "", "<!-- finding-meta", "__META__", "-->", ""]
    if instance_of:
        value = [v for v in instance_of["values"] if re.sub(r"[A-Z]+(?:\.[A-Z]+)*", v, instance_of["id"], count=1) == entry["id"]][0]
        out.append("`%s` is one id of the family `%s`, where `%s` is %s. Here it's `%s`." % (
            entry["id"], instance_of["id"], instance_of["placeholder"], instance_of["placeholder_means"], value))
        out.append("")
    elif family:
        out.append("This page covers a family of ids. In `%s`, `%s` is %s." % (
            entry["id"], entry["placeholder"], entry["placeholder_means"]))
        if entry.get("values"):
            out.append("")
            out.append("Values the code knows today: %s." % ", ".join("`%s`" % v for v in entry["values"]))
        out.append("")
    if p.get("meaning"):
        out += [p["meaning"], ""]
    out += ["## Facts", ""]
    out.append("- Tool: %s" % ", ".join("`%s`" % t if t != "lib" else "the shared library" for t in entry["tools"]))
    out.append("- Category: %s" % ", ".join("`%s`" % c for c in entry["categories"]))
    out.append("- Severities it can have: %s" % ", ".join(entry["severities"]))
    out.append("- Statuses it can have: %s" % ", ".join(entry["statuses"]))
    files = sorted({s["file"] for s in entry["sites"]})
    out.append("- Emitted from: %s" % ", ".join("`%s`" % f for f in files))
    if site and site["since"]:
        out.append("- Since: %s" % since_text(site["since"], site["since_floor"]))
    out.append("")
    out += ["## What the tool reports", "",
            "| Severity | Status | Title | Message |", "|---|---|---|---|"]
    seen = set()
    for s in sorted(entry["sites"], key=lambda s: (sev_sort((s["severity"] or ["z"])[0]), s["file"], s["line"])):
        titles = s["title"] or [""]
        msgs = s["message"] or [""]
        for t in titles:
            for m in msgs:
                row = ("/".join(s["severity"]), "/".join(s["status"]), cap(t, 140), cap(m, 240))
                if row in seen:
                    continue
                seen.add(row)
                out.append("| %s | %s | %s | %s |" % (row[0], row[1], esc_cell(code_span(row[2])),
                                                      esc_cell(code_span(row[3]))))
    out += ["", "Text in angle brackets is a value the tool fills in when it runs.", ""]
    out += ["## How the tool decides", ""]
    out.append(p.get("decides") or "Needs review: the decision isn't written down yet.")
    out.append("")

    out += ["## What to do", ""]
    shown_cmds, notes = [], []
    summaries = entry["remediation"]["summaries"]
    for c in entry["remediation"]["commands"]:
        if c.startswith("<"):
            continue
        if not runnable(c):
            notes.append("The tool's remediation text says: %s" % code_span(cap(c, 200)))
            continue
        probs = validate_command(c, regs)
        if probs:
            review.append("The tool's own remediation shows `%s`, which doesn't check out: %s." % (
                c.replace("`", "'"), "; ".join(probs)))
            continue
        shown_cmds.append(c)
    shown_summaries = []
    for sm in summaries:
        if sm and not sm.startswith("<") and sm not in shown_summaries:
            shown_summaries.append(sm)
    if len(shown_summaries) == 1:
        out += ["The tool's suggestion: %s" % code_span(shown_summaries[0].rstrip(".") + "."), ""]
    elif shown_summaries:
        out += ["The tool's suggestions, by case:", ""]
        out += ["- %s" % code_span(sm.rstrip(".") + ".") for sm in shown_summaries]
        out.append("")

    def bare(c):
        return re.sub(r"^sudo\s+", "", c).strip()

    tool_cmds = []
    for c in shown_cmds:
        if bare(c) not in [bare(x) for x in tool_cmds]:
            tool_cmds.append(c)
    own_cmds, manual = [], []
    for item in p.get("fix", []):
        if item.startswith("$ "):
            probs = validate_command(item[2:], regs)
            if probs:
                raise SystemExit("gen-findings-index: %s: fix command %r: %s" % (entry["id"], item, "; ".join(probs)))
            if bare(item[2:]) in [bare(x) for x in tool_cmds] + [bare(x[2:]) for x in own_cmds]:
                continue
            own_cmds.append(item)
        else:
            manual.append((len(own_cmds), item))
    notes_text = list(notes)
    if tool_cmds:
        out += ["```console"] + ["$ %s" % c for c in tool_cmds] + ["```", ""]
    if own_cmds:
        if tool_cmds:
            out += ["Also useful:", ""]
        out += ["```console"] + own_cmds + ["```", ""]
    for _, m in manual:
        out += [m, ""]
    for m in notes_text:
        out += [m, ""]
    if not tool_cmds and not own_cmds and not manual and not notes_text:
        if entry["remediation"]["present"]:
            out += ["The fix is manual. The tool names no command for it.", ""]
        else:
            out += ["Nothing needs fixing: this finding reports a state, not a fault.", ""]
    if entry["remediation"]["risks"]:
        out += ["Risk the tool assigns to the fix: %s." % ", ".join(entry["remediation"]["risks"]), ""]

    out += ["## What the tool won't do for you", ""]
    wont = p.get("wont")
    if not wont and READ_ONLY_ID.match(entry["id"]):
        wont = "This finding comes from a check that only reads. It changes nothing on the system."
    out += [wont or DEFAULT_WONT.get(entry["tool"], ""), ""]

    if p.get("example"):
        body = [x for x in p["example"] if not x.startswith("(")]
        notes_ex = [x for x in p["example"] if x.startswith("(")]
        out += ["## Example output", "", "```text"] + body + ["```", ""]
        for x in notes_ex:
            inner = x[1:-1].strip() if x.endswith(")") else x
            out += [inner[:1].upper() + inner[1:] + ".", ""]
    related = [r for r in p.get("related", []) if r in catalog_by_id]
    if related:
        out += ["## Related findings", ""]
        for r in related:
            out.append("- [`%s`](%s.md)" % (r, r))
        out.append("")
    for r in review:
        out += ["Needs review: %s" % r, ""]
    meta = dict(id=entry["id"], kind="family" if family else "finding",
                title=(entry["titles"] or [entry["id"]])[0], tool=entry["tool"], tools=entry["tools"],
                category=entry["category"], severities=entry["severities"], statuses=entry["statuses"],
                remediation=("command" if entry["remediation"]["commands"] else
                             ("manual" if entry["remediation"]["present"] or p.get("fix") else "none")),
                risks=entry["remediation"]["risks"], since=site["since"] if site else None,
                since_is_floor=site["since_floor"] if site else False,
                url=site["url"] if site else None, needs_review=bool(review))
    if family:
        meta.update(pattern=entry["pattern"], placeholder=entry["placeholder"], instances=len(entry.get("instances", [])))
    if instance_of:
        meta.update(kind="instance", family=instance_of["id"])
    text = "\n".join(out).rstrip("\n") + "\n"
    return text.replace("__META__", json.dumps(meta, ensure_ascii=False), 1), bool(review)


def render_index(cat, review_ids, aliases=()):
    out = ["# Finding index", "",
           "Every finding id the toolkit can emit, grouped by tool and category. Each id links to its page.",
           "This file is generated by `scripts/gen-findings-index.py`; don't edit it by hand.", "",
           "- %d ids and %d families in %d tools" % (len(cat["ids"]), len(cat["families"]),
                                                    len([t for t in cat["tools"] if t != "lib"])),
           "- Pages marked \"Needs review\": %d" % len(review_ids), ""]
    entries = [(e, False) for e in cat["ids"]] + [(e, True) for e in cat["families"]]
    tools = [t for t in TOOL_ORDER if any(e["tool"] == t for e, _ in entries)]
    for t in sorted({e["tool"] for e, _ in entries} - set(tools)):
        tools.append(t)
    for tool in tools:
        group = [(e, f) for e, f in entries if e["tool"] == tool]
        out += ["## %s" % TOOL_TITLES.get(tool, tool), ""]
        cats = sorted({e["category"] for e, _ in group})
        for c in cats:
            out += ["### %s" % c, "", "| Id | Severities | Page |", "|---|---|---|"]
            for e, fam in sorted((x for x in group if x[0]["category"] == c), key=lambda x: x[0]["id"]):
                mark = " (family, %d instance pages)" % len(e.get("instances", [])) if fam and e.get("instances") else (" (family)" if fam else "")
                nr = " Needs review." if e["id"] in review_ids else ""
                out.append("| `%s`%s | %s | [%s.md](%s.md)%s |" % (e["id"], mark, ", ".join(e["severities"]),
                                                                  e["id"], e["id"], nr))
            out.append("")
    if aliases:
        out += ["## Renamed and retired ids", "",
                "Ids that %s printed and %s doesn't. The machine-readable list is [aliases.json](aliases.json)." % (
                    LAST_RELEASE, RENAMED_IN), "",
                "| Old id | Status | Replaced by |", "|---|---|---|"]
        for a in sorted(aliases, key=lambda a: a["old"]):
            new = "[`%s`](%s.md)" % (a["new"], a["new"]) if a["new"] else "Nothing"
            out.append("| [`%s`](%s.md) | %s | %s |" % (a["old"], a["old"], a["status"].capitalize(), new))
        out.append("")
    return "\n".join(out).rstrip("\n") + "\n"


def load_prose(root):
    prose = {}
    d = os.path.join(root, "docs/findings/_source")
    if os.path.isdir(d):
        for fn in sorted(os.listdir(d)):
            if fn.endswith(".json"):
                part = json.loads(read(os.path.join(d, fn)))
                for k, v in part.items():
                    if k in prose:
                        raise SystemExit("gen-findings-index: %s is described in two source files" % k)
                    prose[k] = v
    return prose


# ── handoff ─────────────────────────────────────────────────────────────────

def bundled_versions(root):
    rows = {}
    path = os.path.join(root, "vendor/BINARY-PROVENANCE.txt")
    for line in read(path).splitlines():
        if line.startswith("#") or "|" not in line:
            continue
        f = [x.strip() for x in line.split("|")]
        rows.setdefault(f[0], {})[f[3]] = dict(ref=f[1], commit=f[2], sha256=f[4])
    out = {}
    for name, targets in sorted(rows.items()):
        refs = {t["ref"] for t in targets.values()}
        out[name] = dict(version=sorted(refs)[0].lstrip("v"), ref=sorted(refs)[0], targets=targets)
    version = read(os.path.join(root, "lib/lamboot-toolkit-lib.sh"))
    m = re.search(r'^(?:readonly\s+)?LAMBOOT_TOOLKIT_VERSION="?([^"\n]+)', version, re.M)
    return dict(toolkit_version=m.group(1) if m else None, bundled=out)


def verified_facts(root, cat, regs):
    sev = {}
    for e in cat["ids"]:
        for s in e["severities"]:
            sev[s] = sev.get(s, 0) + 1
    subs = {t: len(r["subcommands"]) for t, r in sorted(regs.items())}
    return dict(
        note="Counts measured from the repository by scripts/gen-findings-index.py. Platform and test-matrix facts are kept in lamco-state evidence and aren't copied here.",
        counts=dict(finding_ids=len(cat["ids"]), finding_families=len(cat["families"]),
                    tools_with_findings=len([t for t in cat["tools"] if t != "lib"]),
                    tools_with_registry=len(regs), subcommands_by_tool=subs,
                    ids_by_tool={t: len([e for e in cat["ids"] if e["tool"] == t]) for t in cat["tools"]},
                    ids_by_highest_severity={s: len([e for e in cat["ids"] if e["severities"] and e["severities"][0] == s])
                                             for s in ("critical", "error", "warning", "info")},
                    ids_with_remediation=len([e for e in cat["ids"] if e["remediation"]["present"]])),
        schema_version="v1")


# ── main ────────────────────────────────────────────────────────────────────

def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--root", default=ROOT_DEFAULT)
    ap.add_argument("--inspect-dir", default=os.environ.get("LAMBOOT_INSPECT_SRC"))
    ap.add_argument("--check", action="store_true")
    ap.add_argument("actions", nargs="*", default=["all"])
    a = ap.parse_args()
    root = os.path.abspath(a.root)
    actions = set(a.actions)
    if "all" in actions:
        actions = {"catalog", "pages", "index", "aliases", "families", "handoff"}
    gen = load_module(os.path.join(root, "scripts/gen-id-catalog.py"), "gen_id_catalog")
    inspect_dir = a.inspect_dir
    cat_path = os.path.join(root, "docs/findings/catalog.json")
    previous = json.loads(read(cat_path)) if os.path.exists(cat_path) else None
    ids, fams = gen.build(root, inspect_dir, previous)
    cat = dict(catalog_version=1, tools=sorted({t for e in ids + fams for t in e["tools"]}), ids=ids, families=fams)

    files = {}
    if "catalog" in actions:
        files["docs/findings/catalog.json"] = js(cat)

    handoff_dir = os.path.join(root, "docs/handoff/registry")
    regs = dump_registries(root, inspect_dir, handoff_dir)
    if "handoff" in actions:
        for tool, reg in regs.items():
            files["docs/handoff/registry/%s.json" % tool] = js(reg)
        files["docs/handoff/id-catalog.json"] = js(cat)
        files["docs/handoff/bundled-versions.json"] = js(bundled_versions(root))
        files["docs/handoff/verified-facts.json"] = js(verified_facts(root, cat, regs))

    base = doc_base(root)
    history = load_history(root)
    aliases = load_aliases(root)
    check_aliases(cat, history, aliases)
    if "aliases" in actions:
        files["docs/findings/aliases.json"] = js(aliases_json(aliases))
    if "families" in actions:
        files[FAMILIES_TSV] = render_families_tsv(cat, aliases)

    def site_for(page_id, key, tool):
        since, floor = since_of(history, key, tool)
        return dict(url=page_url(base, page_id), since=since, since_floor=floor)

    prose = load_prose(root)
    by_id = {e["id"]: e for e in ids + fams}
    instance_family = {}
    for f in fams:
        for inst in f.get("instances", []):
            instance_family[inst] = f
            by_id[inst] = f
    for k in prose:
        if k not in by_id:
            raise SystemExit("gen-findings-index: the source describes %s, which isn't in the catalog" % k)
    review_ids = set()
    if actions & {"pages", "index"}:
        for e in ids + fams:
            text, needs = render_page(e, prose, regs, by_id, family=e in fams, site=site_for(e["id"], e["id"], e["tool"]))
            if needs:
                review_ids.add(e["id"])
            if "pages" in actions:
                files["docs/findings/%s.md" % e["id"]] = text
        for inst, fam in sorted(instance_family.items()):
            ie = dict(fam, id=inst)
            if fam["id"].startswith("capcheck.domain."):
                domain = inst[len("capcheck.domain."):].split(".")[0]
                ie.update(category="capcheck/" + domain, categories=["capcheck/" + domain])
            text, needs = render_page(ie, prose, regs, by_id, instance_of=fam, site=site_for(inst, fam["id"], fam["tool"]))
            if needs:
                review_ids.add(inst)
            if "pages" in actions:
                files["docs/findings/%s.md" % inst] = text
        if "pages" in actions:
            for alias in aliases:
                files["docs/findings/%s.md" % alias["old"]] = render_alias_page(alias, base, by_id)
    if "index" in actions:
        files["docs/findings/INDEX.md"] = render_index(cat, review_ids, aliases)

    stale = []
    for rel, text in sorted(files.items()):
        path = os.path.join(root, rel)
        cur = read(path) if os.path.exists(path) else None
        if cur != text:
            stale.append(rel)
            if not a.check:
                os.makedirs(os.path.dirname(path), exist_ok=True)
                with open(path, "w", encoding="utf-8") as fh:
                    fh.write(text)
    if "pages" in actions:
        keep = {os.path.basename(r) for r in files if r.startswith("docs/findings/") and r.count("/") == 2}
        keep |= {"INDEX.md", "catalog.json", "README.md"}
        d = os.path.join(root, "docs/findings")
        for fn in sorted(os.listdir(d)):
            if os.path.isfile(os.path.join(d, fn)) and fn not in keep:
                stale.append("docs/findings/%s (no such id)" % fn)
                if not a.check:
                    os.remove(os.path.join(d, fn))
    if a.check:
        if stale:
            print("gen-findings-index: out of date: %s" % ", ".join(stale[:20]) + (" ..." if len(stale) > 20 else ""),
                  file=sys.stderr)
            return 1
        return 0
    print("gen-findings-index: %d files changed, %d pages need review" % (len(stale), len(review_ids)),
          file=sys.stderr)
    return 0


if __name__ == "__main__":
    sys.exit(main())
