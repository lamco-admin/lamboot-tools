#!/usr/bin/env python3
"""Scan the toolkit's code for every finding id it can emit and print the catalog.

Usage: gen-id-catalog.py [--root DIR] [--inspect-dir DIR] [--out FILE] [--check FILE]

The scan reads source text only; it never runs a tool. Bash tools: every call
of emit_finding and of the wrappers listed in BASH_EMITTERS. Python tools: every
Finding(...) constructor and the helper functions that build one.

An id built at run time becomes a family: the pattern with an upper-case
placeholder (bootloader.NAME.present). The generator stops with an error for any
call it can't resolve, so a new emit site can't slip past the catalog.

lamboot-inspect's source lives in the LamBoot source (tools/lamboot_inspect);
this repository only holds a mirror made at release-build time, which can be
stale. --inspect-dir (or LAMBOOT_INSPECT_SRC) names the source to read. Without
either, the inspect entries are carried over from the existing catalog file, so a
run in a clean checkout reproduces the committed catalog.
"""
import argparse
import ast
import json
import os
import re
import sys

BASH_TOOLS = {
    "tools/lamboot-backup": "lamboot-backup",
    "tools/lamboot-diagnose": "lamboot-diagnose",
    "tools/lamboot-doctor": "lamboot-doctor",
    "tools/lamboot-esp": "lamboot-esp",
    "tools/lamboot-migrate": "lamboot-migrate",
    "tools/lamboot-repair": "lamboot-repair",
    "tools/lamboot-signing-keys": "lamboot-signing-keys",
    "tools/lamboot-toolkit": "lamboot-toolkit",
    "tools/lamboot-uki-build": "lamboot-uki-build",
    "pve/tools/lamboot-pve-fleet": "lamboot-pve-fleet",
    "pve/tools/lamboot-pve-migrate": "lamboot-pve-migrate",
    "pve/tools/lamboot-pve-setup": "lamboot-pve-setup",
    "pve/tools/lamboot-pve-ovmf-vars": "lamboot-pve-ovmf-vars",
    "lib/lamboot-toolkit-lib.sh": "lib",
    "lib/lamboot-offline-sandbox.sh": "lamboot-repair",
    "lib/lamboot-capcheck-bridge.sh": "lib",
    "lib/esp-deploy.sh": "lib",
    "lib/lamboot-esp-snapshot.sh": "lib",
    "lib/lamboot-varstore.sh": "lib",
}
PY_TOOLS = {
    "tools/lamboot_nvram": "lamboot-nvram",
    "tools/lamboot_toolkit": "lib",
}

# Positions are 0-based argument indexes; a string is a fixed value.
BASH_EMITTERS = {
    "emit_finding": dict(id=0, category=1, severity=2, status=3, title=4, message=5, rem=7),
    "scan_finding": dict(id=0, category=1, severity=2, status=3, title=4, message=5, rem=7),
    "_die_with": dict(id=1, category="toolkit", severity=2, status=3, title=4, message=5, rem=None),
    "_offline_skip": dict(id=0, category=1, severity="info", status="skip", title=2, message=3, rem=None),
    "_requires_root_skip": dict(id=0, category=1, severity="info", status="skip", title=2, message=3, rem=None),
    "_grub_reader_blscfg_skip": dict(id=0, category="bootloader", severity="info", status="skip", title=1,
                                     message="Not readable on this system: GRUB takes its entries from /boot/loader/entries (blscfg).",
                                     rem=None),
    "verify_cannot": dict(id=0, category="verify", severity="warning", status="skip", title=1, message=2,
                          rem="hint", hint=3),
    "_verify_esp_gate": dict(id=0, category="verify", severity=["warning", "info"], status="skip", title=1,
                             message="The ESP isn't readable by this user, or isn't mounted.", rem="hint-default"),
    "migrate_remove_grub_state_finding": dict(id=0, category="remove-grub", severity="info", status=["pass", "skip"],
                                              title=1, message="The state the GRUB-removal engine has on record.",
                                              rem=("Run lamboot-migrate status as root", "", None)),
    "btrfs_refused": dict(id=0, category="preflight", severity="error", status="fail", title=1, message=2,
                          rem=("Convert from live media (Method B), or put the ESP on a second disk (Method C)", "", None)),
    "_osb_finding": dict(id=0, category="repair_entries", severity=1, status=2, title=3, message=4, rem=None),
    "_osb_refuse": dict(id=1, category="repair_entries", severity="warning", status="fail", title=2, message=3, rem=None),
    "_fallback_refused": dict(id=0, category="repair_fallback", severity="warning", status="warn",
                              title="The fallback loader wasn't touched", message=1,
                              rem=("Reinstall the distribution's bootloader, then run lamboot-install",
                                   "sudo lamboot-install --signed", None)),
}
# Calls that build one finding per value of the first argument.
BASH_FAMILY_EMITTERS = {
    "_emit_bl_if_present": "esp.inventory.bootloader.NAME",
}
# Functions whose own emit calls take the id from a parameter. Their callers
# are the real emit sites (or, for the relay, the ids come from another tool).
# build_plan_from_findings is the relay's name in released trees.
BASH_WRAPPER_BODIES = {
    "scan_finding", "_offline_skip", "_requires_root_skip", "verify_cannot", "_verify_esp_gate",
    "_fallback_refused", "_die_with", "migrate_remove_grub_state_finding", "_osb_finding", "_osb_refuse",
    "_grub_reader_blscfg_skip", "btrfs_refused",
}
BASH_RELAYS = {"build_plan_from_records", "build_plan_from_findings"}

# Every id built at run time: the raw template the scan sees -> the family.
# name: the family's file name and id pattern; the placeholder is upper case so
# it can't collide with a real id, which is lower case.
FAMILIES = {
    "bootloader.<name>.present": ("bootloader.NAME.present", "NAME", "the bootloader's short name, for example grub, systemd-boot or lamboot"),
    "bootloader.<name>.pe_format": ("bootloader.NAME.pe_format", "NAME", "the bootloader's short name"),
    "bls.<value>.valid": ("bls.ENTRY.valid", "ENTRY", "the file name of the BLS entry without .conf"),
    "esp.inventory.bootloader.<name>": ("esp.inventory.bootloader.NAME", "NAME", "the bootloader's short name"),
    "ukibuild.inspect.section<name>": ("ukibuild.inspect.sectionNAME", "NAME", "the PE section name, including its leading dot (.linux, .initrd)"),
    "fleet.vm.<vmid>.integration": ("fleet.vm.VMID.integration", "VMID", "the Proxmox VM id"),
    "fleet.vm.<vmid>.hookscript_unavailable": ("fleet.vm.VMID.hookscript_unavailable", "VMID", "the Proxmox VM id"),
    "fleet.verify.<vmid>": ("fleet.verify.VMID", "VMID", "the Proxmox VM id"),
    "fleet.audit.<vmid>.migration": ("fleet.audit.VMID.migration", "VMID", "the Proxmox VM id"),
    "keys.status.var_<name>": ("keys.status.var_NAME", "NAME", "the UEFI variable name: PK, KEK, db or dbx"),
    "nvram.<category>": ("nvram.CATEGORY", "CATEGORY", "the entry category"),
    "claim.<name>": ("claim.NAME", "NAME", "the claim's name"),
}
# Families that released versions built and the current code doesn't. Only a
# --historical scan accepts them (the alias list reads released trees); the
# current scan still stops on them, so a new family has to be declared above.
HISTORICAL_FAMILIES = {
    "kernel.<ver>.initrd": ("kernel.VER.initrd", "VER", "the kernel version"),
}
HISTORICAL = False
# Value sources for families whose values the code lists.
CAPCHECK_BRIDGE = "lib/lamboot-capcheck-bridge.sh"
CAPCHECK_FAMILIES = {
    "capcheck.domain.DOMAIN.CHECK": ("DOMAIN.CHECK", "the capcheck domain, a dot, then the check's name without its domain prefix"),
    "capcheck.quirk.QUIRK": ("QUIRK", "the id of a matched entry in capcheck's quirks database"),
}

# What a placeholder may match in an emitted id, as a POSIX extended regular
# expression that bash's [[ =~ ]] and Python's re read the same way. A class
# that excludes the dot keeps a placeholder inside its own segment; the ones
# that allow dots are anchored by the literal text after them. The default is
# one segment.
PLACEHOLDER_CLASS = {
    "value": ".+",      # a BLS entry file name: 6.12.0-1.fc45.x86_64 has dots
    "check": ".+",      # capcheck's check name, which can carry a dot
    "quirk-id": ".+",   # a quirk id from capcheck's database
    "ver": ".+",        # a kernel version
    "vmid": "[0-9]+",   # a Proxmox VM id
}
PLACEHOLDER_DEFAULT = "[^.]+"
# The section name keeps its leading dot (.linux), so it is the one placeholder
# inside a segment that must allow dots.
PLACEHOLDER_BY_FAMILY = {"ukibuild.inspect.sectionNAME": {"name": ".+"}}


def family_regex(family_id, pattern):
    """The anchored ERE that an emitted id of this family matches."""
    classes = dict(PLACEHOLDER_CLASS, **PLACEHOLDER_BY_FAMILY.get(family_id, {}))
    out = ["^"]
    for part in re.split(r"(<[^>]+>)", pattern):
        if part.startswith("<") and part.endswith(">"):
            out.append(classes.get(part[1:-1], PLACEHOLDER_DEFAULT))
        else:
            out.append(re.sub(r"([.+*?()\[\]{}^$|\\])", r"\\\1", part))
    out.append("$")
    return "".join(out)


# A value the family's other ids have but this one doesn't (limine is a text file, so no PE check).
INSTANCE_EXCLUDE = {"bootloader.NAME.pe_format": {"limine"}}

US = "\x1f"


class ScanError(Exception):
    pass


def read(path):
    with open(path, encoding="utf-8") as fh:
        return fh.read()


# ── bash ────────────────────────────────────────────────────────────────────

def skip_cmdsub(s, i):
    """Index just past the ) that closes a $( whose body starts at s[i]."""
    n, depth = len(s), 1
    while i < n:
        c = s[i]
        if c == "\\":
            i += 2
            continue
        if c == "'":
            j = s.find("'", i + 1)
            i = (j if j >= 0 else n) + 1
            continue
        if c == '"':
            i = skip_dquote(s, i + 1)
            continue
        if c == "$" and s[i + 1:i + 2] == "(":
            i = skip_cmdsub(s, i + 2)
            continue
        if c == "(":
            depth += 1
        elif c == ")":
            depth -= 1
            if depth == 0:
                return i + 1
        i += 1
    return n


def skip_dquote(s, i):
    """Index just past the " that closes a double-quoted string whose body starts at s[i]."""
    n = len(s)
    while i < n:
        c = s[i]
        if c == "\\":
            i += 2
            continue
        if c == "$" and s[i + 1:i + 2] == "(":
            i = skip_cmdsub(s, i + 2)
            continue
        if c == '"':
            return i + 1
        i += 1
    return n


def shell_words(src, i):
    """Return the words of the command starting at i, up to its end."""
    words, cur, n = [], "", len(src)

    def flush():
        nonlocal cur
        if cur != "":
            words.append(cur)
            cur = ""

    while i < n:
        c = src[i]
        if c == "\\" and i + 1 < n:
            if src[i + 1] == "\n":
                i += 2
                continue
            cur += src[i:i + 2]
            i += 2
            continue
        if c in " \t":
            flush()
            i += 1
            continue
        if c in "\n;&|)}":
            flush()
            break
        if c == "'":
            j = src.index("'", i + 1)
            cur += src[i:j + 1]
            i = j + 1
            continue
        if c == '"':
            j = skip_dquote(src, i + 1)
            cur += src[i:j]
            i = j
            continue
        if c == "$" and src[i + 1:i + 2] == "(":
            j = skip_cmdsub(src, i + 2)
            cur += src[i:j]
            i = j
            continue
        if c == "$" and src[i + 1:i + 2] == "{":
            j = src.index("}", i)
            cur += src[i:j + 1]
            i = j + 1
            continue
        cur += c
        i += 1
    flush()
    return words


def dequote(word):
    """The text of a shell word. A variable or substitution becomes <name>."""
    out, i, n = "", 0, len(word)
    while i < n:
        c = word[i]
        if c == "'":
            j = word.find("'", i + 1)
            if j < 0:
                j = n
            out += word[i + 1:j]
            i = j + 1
        elif c == '"':
            j = skip_dquote(word, i + 1)
            out += dequote_inner(word[i + 1:max(i + 1, j - 1)])
            i = j
        elif c == "\\" and i + 1 < n:
            out += word[i + 1]
            i += 2
        elif c == "$":
            piece, i = variable(word, i)
            out += piece
        else:
            out += c
            i += 1
    return out


def dequote_inner(s):
    out, i, n = "", 0, len(s)
    while i < n:
        c = s[i]
        if c == "\\" and i + 1 < n:
            nxt = s[i + 1]
            out += nxt if nxt in '"$`\\' else c + nxt
            i += 2
        elif c == "$":
            piece, i = variable(s, i)
            out += piece
        else:
            out += c
            i += 1
    return out


def variable(s, i):
    """A $... expansion at s[i]: return (<placeholder>, next index)."""
    nxt = s[i + 1:i + 2]
    if nxt == "(":
        return "<value>", skip_cmdsub(s, i + 2)
    if nxt == "{":
        j = s.find("}", i)
        if j < 0:
            j = len(s) - 1
        inner = s[i + 2:j]
        m = re.match(r"[#!]?([A-Za-z_][A-Za-z_0-9]*)", inner)
        return "<%s>" % (m.group(1) if m else "value"), j + 1
    m = re.match(r"[A-Za-z_][A-Za-z_0-9]*|[0-9@*#?]", s[i + 1:])
    if m:
        return "<%s>" % m.group(0), i + 1 + len(m.group(0))
    return "$", i + 1


def has_var(word):
    return "$" in word and not re.fullmatch(r"'[^']*'", word)


def function_ranges(lines):
    """[(name, first_line, last_line)] of the file's functions (1-based)."""
    out, cur = [], None
    for no, line in enumerate(lines, 1):
        m = re.match(r"^(?:function\s+)?([A-Za-z_][A-Za-z_0-9]*)\(\)\s*\{", line)
        if m and cur is None:
            if re.search(r"\}\s*(#.*)?$", line):
                out.append((m.group(1), no, no))
                continue
            cur = [m.group(1), no]
        elif cur and re.match(r"^\}", line):
            out.append((cur[0], cur[1], no))
            cur = None
    return out


def enclosing(funcs, no):
    for name, a, b in funcs:
        if a <= no <= b:
            return name, a, b
    return None, 1, 10 ** 9


def literal_values(lines, funcs, no, var, depth=0):
    """Literal strings a variable can hold at line no, from its assignments in
    the enclosing function. None when it can't be resolved."""
    _, a, b = enclosing(funcs, no)
    pat = re.compile(r"(?:^|[\s;(])(?:local\s+)?(?:-[A-Za-z]+\s+)?%s=" % re.escape(var))
    vals = []
    for ln in range(a, min(b, no) + 1):
        for m in pat.finditer(lines[ln - 1]):
            words = shell_words(lines[ln - 1] + "\n", m.end())
            vals.append(dequote(words[0]) if words else "")
    return vals or None


def remediation_of(word, lines, funcs, no):
    """(present, summary, command, risk) from a remediation argument."""
    if word is None:
        return dict(present=False, summary="", command="", risk=None, source="none")
    plain = dequote(word) if not word.startswith('"$(') else None
    if word in ("'{}'", '"{}"', "{}"):
        return dict(present=False, summary="", command="", risk=None, source="none")
    m = re.match(r'^"\$\((\s*)(_?remediation_json_argv|_?remediation_json)\s', word)
    if m:
        inner = word[3:-2] if word.endswith(')"') else word[3:-1]
        ws = shell_words(inner + "\n", 0)
        kind = ws[0]
        ws = [dequote(w) for w in ws[1:]]
        if "argv" in kind:
            argv = ws[3:]
            cmd = " ".join(a for a in argv if a)
            return dict(present=True, summary=ws[1] if len(ws) > 1 else "", command="sudo " + cmd,
                        risk=ws[2] if len(ws) > 2 else None, source="argv")
        risk = ws[3] if len(ws) > 3 and ws[3] in ("safe", "moderate", "destructive") else None
        return dict(present=True, summary=ws[1] if len(ws) > 1 else "", command=ws[2] if len(ws) > 2 else "",
                    risk=risk, source="text")
    if re.fullmatch(r'"?\$\{?[A-Za-z_0-9]+\}?"?', word):
        return dict(present=True, summary="", command="", risk=None, source="variable")
    if plain is not None and plain.startswith("{"):
        return dict(present=True, summary="", command="", risk=None, source="literal")
    return dict(present=True, summary="", command="", risk=None, source="variable")


def field(words, spec, key):
    """The raw shell word for an argument, or the fixed value the table gives."""
    v = spec.get(key)
    if isinstance(v, int):
        return words[v] if v < len(words) else None
    return v


def spec_value(words, spec, key):
    v = spec.get(key)
    if isinstance(v, int):
        return words[v] if v < len(words) else None
    return v


def fixed_or_word(words, spec, key):
    v = spec.get(key)
    if isinstance(v, int):
        return dequote(words[v]) if v < len(words) else ""
    return v or ""


def scan_bash_file(rel, tool, root):
    src = read(os.path.join(root, rel))
    lines = src.split("\n")
    funcs = function_ranges(lines)
    names = "|".join(sorted(map(re.escape, list(BASH_EMITTERS) + list(BASH_FAMILY_EMITTERS)), key=len, reverse=True))
    rx = re.compile(r"(?m)(?:^|[;&|(){]|\bthen\b|\bdo\b|&&|\|\|)[ \t]*(?:!\s*)?(%s)\b(?=[ \t\\])" % names)
    sites, family_values = [], {}
    for m in rx.finditer(src):
        name = m.group(1)
        no = src.count("\n", 0, m.start(1)) + 1
        if lines[no - 1].lstrip().startswith("#"):
            continue
        fn = enclosing(funcs, no)[0]
        words = shell_words(src, m.end(1))
        if name in BASH_FAMILY_EMITTERS:
            if fn in BASH_WRAPPER_BODIES or fn == "_emit_bl_if_present":
                continue
            family_values.setdefault(BASH_FAMILY_EMITTERS[name], []).append(dequote(words[0]))
            continue
        spec = BASH_EMITTERS[name]
        if fn in BASH_WRAPPER_BODIES:
            continue
        if fn in BASH_RELAYS and name == "emit_finding":
            continue
        id_word = field(words, spec, "id")
        if id_word is None:
            raise ScanError("%s:%d: %s call without an id" % (rel, no, name))
        raw_ids = resolve_ids(id_word, lines, funcs, no, rel)
        sevs = resolve_values(spec_value(words, spec, "severity"), lines, funcs, no, "severity")
        stats = resolve_values(spec_value(words, spec, "status"), lines, funcs, no, "status")
        cats = resolve_values(spec_value(words, spec, "category"), lines, funcs, no, "category")
        title = fixed_or_word(words, spec, "title")
        message = fixed_or_word(words, spec, "message")
        rem_spec = spec.get("rem")
        if isinstance(rem_spec, tuple):
            rem = dict(present=True, summary=rem_spec[0], command=rem_spec[1], risk=rem_spec[2], source="text")
        elif rem_spec == "hint":
            hint = dequote(words[spec["hint"]]) if len(words) > spec["hint"] else "Run lamboot-migrate verify as root"
            rem = dict(present=True, summary=hint, command="", risk=None, source="text")
        elif rem_spec == "hint-default":
            rem = dict(present=True, summary="Run lamboot-migrate verify as root", command="", risk=None, source="text")
        elif rem_spec is None:
            rem = remediation_of(None, lines, funcs, no)
        else:
            rem = remediation_of(words[rem_spec] if rem_spec < len(words) else None, lines, funcs, no)
        for raw in raw_ids:
            sites.append(dict(raw_id=raw, tool=tool, file=rel, line=no, category=cats, severity=sevs,
                              status=stats, title=title, message=message, remediation=rem,
                              emitter=name))
    return sites, family_values


def resolve_ids(word, lines, funcs, no, rel):
    text = dequote(word)
    var = re.fullmatch(r"<([A-Za-z_][A-Za-z_0-9]*)>", text)
    if var:
        vals = literal_values(lines, funcs, no, var.group(1))
        if not vals or any(not re.search(r"[A-Za-z]", v) for v in vals):
            raise ScanError("%s:%d: can't resolve the finding id %s" % (rel, no, word))
        return vals
    return [text]


def resolve_values(value, lines, funcs, no, what):
    """The literal values of a severity, status or category argument. A fixed
    string or list from the emitter table passes through; a shell word is
    dequoted, and a variable is read from its assignments in the function."""
    if value is None:
        return []
    if isinstance(value, list):
        return value
    if not (value.startswith('"') or value.startswith("'") or value.startswith("$")):
        return [value]
    text = dequote(value)
    var = re.fullmatch(r"<([A-Za-z_][A-Za-z_0-9]*)>", text)
    if var:
        vals = literal_values(lines, funcs, no, var.group(1))
        if vals:
            out = []
            for v in vals:
                out.extend(re.findall(r"[a-z_]+", v) if what in ("severity", "status") and "<" in v else [v])
            return sorted(set(out))
        return ["<variable>"]
    if re.fullmatch(r"<[0-9@*]>", text):
        return ["<argument>"]
    return [text]


# ── python ──────────────────────────────────────────────────────────────────

def _tail_name(node):
    if isinstance(node, ast.Attribute):
        return node.attr
    if isinstance(node, ast.Name):
        return node.id
    return "value"


def py_strings(node, env, local, depth=0):
    """Possible values of an expression: list of strings; f-strings become
    templates with <name>."""
    if isinstance(node, ast.Constant) and isinstance(node.value, str):
        return [node.value]
    if isinstance(node, ast.JoinedStr):
        out = ""
        for v in node.values:
            if isinstance(v, ast.Constant):
                out += str(v.value)
            else:
                out += "<%s>" % _tail_name(v.value)
        return [out]
    if isinstance(node, ast.Attribute) and node.attr.startswith("SEV_"):
        return [node.attr[4:].lower()]
    if isinstance(node, ast.IfExp):
        return py_strings(node.body, env, local, depth) + py_strings(node.orelse, env, local, depth)
    if isinstance(node, ast.Name):
        if node.id in env:
            return env[node.id]
        if node.id in local:
            vals = []
            for v in local[node.id]:
                vals.extend(py_strings(v, env, local, depth + 1) if depth < 4 else ["<value>"])
            return vals
        return ["<%s>" % node.id]
    if (isinstance(node, ast.Call) and isinstance(node.func, ast.Attribute) and node.func.attr == "get"
            and isinstance(node.func.value, ast.Name) and node.func.value.id in local
            and isinstance(local[node.func.value.id][0], ast.Dict)):
        vals = []
        for v in local[node.func.value.id][0].values:
            vals.extend(py_strings(v, env, local, depth))
        if len(node.args) > 1:
            vals.extend(py_strings(node.args[1], env, local, depth))
        return vals
    return ["<value>"]


def scan_python_file(rel, tool, root, display=None):
    src = read(os.path.join(root, rel) if root else rel)
    tree = ast.parse(src)
    shown = display or rel
    func_defs = {}
    for fn in ast.walk(tree):
        if isinstance(fn, ast.FunctionDef):
            func_defs[fn.name] = fn
    wrappers = {}
    sites = []

    module_consts = {}
    for node in tree.body:
        if isinstance(node, ast.Assign) and len(node.targets) == 1 and isinstance(node.targets[0], ast.Name):
            module_consts[node.targets[0].id] = [node.value]

    def call_args(fname, pname, index):
        """Argument nodes every call of fname passes for parameter pname."""
        found = []
        for c in ast.walk(tree):
            if isinstance(c, ast.Call) and _tail_name(c.func) == fname:
                for k in c.keywords:
                    if k.arg == pname:
                        found.append(k.value)
                if index is not None and index < len(c.args):
                    found.append(c.args[index])
        return found

    def local_assigns(fn):
        out = dict(module_consts)
        if fn is None:
            return out
        params = [a.arg for a in fn.args.args]
        defaults = {}
        pos_defaults = fn.args.defaults
        for p, d in zip(params[len(params) - len(pos_defaults):], pos_defaults):
            defaults[p] = d
        for i, p in enumerate(params):
            nodes = ([defaults[p]] if p in defaults else []) + call_args(fn.name, p, i)
            if nodes:
                out[p] = nodes
        for node in ast.walk(fn):
            if isinstance(node, ast.Assign) and len(node.targets) == 1 and isinstance(node.targets[0], ast.Name):
                out.setdefault(node.targets[0].id, []).append(node.value)
        return out

    parent_fn = {}
    for fn in func_defs.values():
        for node in ast.walk(fn):
            parent_fn.setdefault(id(node), fn)

    def kw_map(call):
        return {k.arg: k.value for k in call.keywords if k.arg}

    finding_calls = []
    for node in ast.walk(tree):
        if isinstance(node, ast.Call) and _tail_name(node.func) == "Finding":
            finding_calls.append(node)

    for call in finding_calls:
        kws = kw_map(call)
        if "id" not in kws:
            raise ScanError("%s:%d: Finding without id=" % (shown, call.lineno))
        fn = parent_fn.get(id(call))
        params = [a.arg for a in fn.args.args] if fn else []
        idnode = kws["id"]
        if isinstance(idnode, ast.Name) and idnode.id in params:
            wrappers[fn.name] = (fn, call)
            continue
        sites.append((call, fn, {}, call.lineno))

    for fname, (fn, call) in wrappers.items():
        params = [a.arg for a in fn.args.args]
        defaults = {}
        pos_defaults = fn.args.defaults
        for p, d in zip(params[len(params) - len(pos_defaults):], pos_defaults):
            defaults[p] = d
        for p, d in zip([a.arg for a in fn.args.kwonlyargs], fn.args.kw_defaults):
            if d is not None:
                defaults[p] = d
        calls = [c for c in ast.walk(tree) if isinstance(c, ast.Call) and _tail_name(c.func) == fname]
        by_arg = []
        if not calls:
            raise ScanError("%s: wrapper %s is never called" % (shown, fname))
        for c in calls:
            env = {}
            for i, a in enumerate(c.args):
                if i < len(params):
                    env[params[i]] = a
            for k in c.keywords:
                if k.arg:
                    env[k.arg] = k.value
            for p, d in defaults.items():
                env.setdefault(p, d)
            by_arg.append((env, c.lineno))
        for env, line in by_arg:
            sites.append((call, fn, env, line))

    out = []
    for call, fn, env_nodes, line in sites:
        kws = kw_map(call)
        local = local_assigns(fn)
        env = {k: py_strings(v, {}, {}) for k, v in env_nodes.items()}

        def get(key, default=None):
            node = kws.get(key)
            if node is None:
                return [default] if default is not None else []
            return py_strings(node, env, local)

        rem_node = kws.get("remediation")
        if isinstance(rem_node, ast.Name):
            rem_node = env_nodes.get(rem_node.id) or (module_consts.get(rem_node.id) or [None])[0] or rem_node
        if isinstance(rem_node, ast.Name) and rem_node.id in module_consts:
            rem_node = module_consts[rem_node.id][0]
        remediation = dict(present=False, summary="", command="", risk=None, source="none")
        if rem_node is not None and not (isinstance(rem_node, ast.Constant) and rem_node.value is None):
            if isinstance(rem_node, ast.Call):
                a = rem_node.args
                summary = py_strings(a[0], env, local)[0] if a else ""
                cmd = py_strings(a[1], env, local)[0] if len(a) > 1 else ""
                remediation = dict(present=True, summary=summary, command=cmd, risk=None, source="text")
            else:
                remediation = dict(present=True, summary="", command="", risk=None, source="variable")
        out.append(dict(
            raw_ids=get("id"), tool=tool, file=shown, line=line,
            category=get("category"), severity=get("severity"), status=get("status"),
            title=get("title"), message=get("message"), remediation=remediation, emitter="Finding"))
    return out


# ── capcheck ────────────────────────────────────────────────────────────────

def capcheck_sites(root):
    rel = CAPCHECK_BRIDGE
    lines = read(os.path.join(root, rel)).split("\n")
    out = []
    for no, line in enumerate(lines, 1):
        m = re.search(r'"(capcheck\.(?:domain|quirk)\.[^"]*)"\s+as\s+\$fid|id:\s*"(capcheck\.(?:domain|quirk)\.[^"]*)"', line)
        if not m:
            continue
        template = m.group(1) or m.group(2)
        key = "capcheck.domain.DOMAIN.CHECK" if ".domain." in template else "capcheck.quirk.QUIRK"
        out.append((key, no))
    found = {k for k, _ in out}
    if found != set(CAPCHECK_FAMILIES):
        raise ScanError("%s: expected the families %s, found %s" % (rel, sorted(CAPCHECK_FAMILIES), sorted(found)))
    return out


# ── assembly ────────────────────────────────────────────────────────────────

def clean_list(vals):
    seen = []
    for v in vals:
        if v not in seen:
            seen.append(v)
    return seen


def capcheck_check_values(root):
    path = os.path.join(root, "docs/findings/_source/data/capcheck-checks.json")
    if not os.path.exists(path):
        return None
    data = json.loads(read(path))
    return ["%s.%s" % (d, c) for d, checks in data["domains"].items() for c in checks]


def nvram_category_values(root):
    src = read(os.path.join(root, "tools/lamboot_nvram/model.py"))
    consts = dict(re.findall(r'^(CAT_[A-Z_]+)\s*=\s*"([^"]+)"', src, re.M))
    m = re.search(r"^ALL_CATEGORIES\s*=\s*\(([^)]*)\)", src, re.M)
    if not m:
        raise ScanError("tools/lamboot_nvram/model.py: ALL_CATEGORIES not found")
    return [consts[n.strip()] for n in m.group(1).split(",") if n.strip()]


def inspect_claim_values(inspect_dir):
    src = read(os.path.join(inspect_dir, "verify.py"))
    return re.findall(r'Claim\(\s*name="([^"]+)"', src)


def fam_pattern_for(raw):
    if raw in FAMILIES:
        return FAMILIES[raw]
    if HISTORICAL and raw in HISTORICAL_FAMILIES:
        return HISTORICAL_FAMILIES[raw]
    return None


def build(root, inspect_dir, previous):
    raw_sites = []
    family_values = {}
    for rel, tool in BASH_TOOLS.items():
        if not os.path.exists(os.path.join(root, rel)):
            continue
        sites, fv = scan_bash_file(rel, tool, root)
        raw_sites.extend(dict(s, raw_ids=[s["raw_id"]]) for s in sites)
        for k, v in fv.items():
            family_values.setdefault(k, []).extend(v)

    for d, tool in PY_TOOLS.items():
        dpath = os.path.join(root, d)
        if not os.path.isdir(dpath):
            continue
        for fn in sorted(os.listdir(dpath)):
            if fn.endswith(".py"):
                raw_sites.extend(scan_python_file("%s/%s" % (d, fn), tool, root))

    carried = []
    if inspect_dir:
        for fn in sorted(os.listdir(inspect_dir)):
            if fn.endswith(".py"):
                disp = "tools/lamboot_inspect/%s" % fn
                full = os.path.join(inspect_dir, fn)
                raw_sites.extend(scan_python_file(full, "lamboot-inspect", None, disp))
    elif previous:
        carried = [e for e in previous.get("ids", []) if "lamboot-inspect" in e["tools"]]
        carried_fam = [f for f in previous.get("families", []) if f["tool"] == "lamboot-inspect"]
    else:
        carried_fam = []

    ids, fams = {}, {}

    def add(raw, site, lo=None):
        if "<" in raw:
            fam = fam_pattern_for(raw)
            if not fam:
                raise ScanError("%s:%d: the id template %r isn't a known family; add it to FAMILIES"
                                % (site["file"], site["line"], raw))
            key = fam[0]
            entry = fams.setdefault(key, dict(id=key, pattern=raw, placeholder=fam[1], placeholder_means=fam[2],
                                              tools=[], sites=[], values=None))
        else:
            key = raw
            entry = ids.setdefault(key, dict(id=key, tools=[], sites=[]))
        if site["tool"] not in entry["tools"]:
            entry["tools"].append(site["tool"])
        entry["sites"].append(dict(
            tool=site["tool"], file=site["file"], line=site["line"],
            category=clean_list(site["category"]), severity=clean_list(site["severity"]),
            status=clean_list(site["status"]), title=clean_list(site["title"]) if isinstance(site["title"], list)
            else [site["title"]], message=clean_list(site["message"]) if isinstance(site["message"], list)
            else [site["message"]], remediation=site["remediation"]))

    for s in raw_sites:
        for raw in s["raw_ids"]:
            if HISTORICAL and raw == "<value>":
                continue
            add(raw, s)

    for key, vals in family_values.items():
        if key in fams:
            fams[key]["values"] = sorted(set(vals))
    # Family-emitter families: the wrapper's own site names the family.
    for key, vals in family_values.items():
        if key not in fams:
            first = vals and True
            fams[key] = dict(id=key, pattern="esp.inventory.bootloader.<name>", placeholder="NAME",
                             placeholder_means=FAMILIES["esp.inventory.bootloader.<name>"][2],
                             tools=["lamboot-esp"], sites=[], values=sorted(set(vals)))

    diag = os.path.join(root, "tools/lamboot-diagnose")
    if os.path.exists(diag):
        names = sorted(set(re.findall(r"DIAG_LOADER_NAMES\+=\(([A-Za-z0-9-]+)\)", read(diag))))
        for key in ("bootloader.NAME.present", "bootloader.NAME.pe_format"):
            if key in fams and names:
                fams[key]["values"] = names
    keys_tool = os.path.join(root, "tools/lamboot-signing-keys")
    if os.path.exists(keys_tool) and "keys.status.var_NAME" in fams:
        loop = re.findall(r"for name in ((?:[A-Za-z0-9]+ ?)+); do", read(keys_tool))
        for cand in loop:
            if "PK" in cand.split():
                fams["keys.status.var_NAME"]["values"] = cand.split()
                break
    if "nvram.CATEGORY" in fams:
        fams["nvram.CATEGORY"]["values"] = nvram_category_values(root)
    if inspect_dir and "claim.NAME" in fams:
        fams["claim.NAME"]["values"] = inspect_claim_values(inspect_dir)

    # The esp.inventory.bootloader family is built inside the helper.
    helper_sites = []
    path = os.path.join(root, "tools/lamboot-esp")
    if os.path.exists(path):
        lines = read(path).split("\n")
        for no, line in enumerate(lines, 1):
            if re.match(r'\s*emit_finding "esp\.inventory\.bootloader\.\$\{name\}"', line):
                helper_sites.append(no)
    for key, (ph, means) in CAPCHECK_FAMILIES.items():
        fams[key] = dict(id=key, pattern=key.replace("DOMAIN", "<domain>").replace("CHECK", "<check>")
                         .replace("QUIRK", "<quirk-id>"), placeholder=ph, placeholder_means=means,
                         tools=["lamboot-doctor"], sites=[],
                         values=capcheck_check_values(root) if key == "capcheck.domain.DOMAIN.CHECK" else None)
    for key, no in capcheck_sites(root):
        fams[key]["sites"].append(dict(tool="lib", file=CAPCHECK_BRIDGE, line=no, category=["capcheck/DOMAIN" if "domain" in key else "capcheck/quirk"],
                                       severity=["error", "warning", "info"] if "domain" in key else ["critical", "error", "warning", "info"],
                                       status=["fail", "warn"] if "domain" in key else ["warn"],
                                       title=["(the check's own text)"], message=[""], remediation=dict(present=True, summary="", command="", risk=None, source="text")))

    out_ids = []
    for key in sorted(ids):
        e = ids[key]
        out_ids.append(finish(e))
    out_fams = [finish(fams[k], family=True) for k in sorted(fams)]
    if carried:
        out_ids.extend(carried)
        out_ids.sort(key=lambda e: e["id"])
        for f in carried_fam:
            f.pop("match", None)
            f["match"] = family_regex(f["id"], f["pattern"])
        out_fams.extend(carried_fam)
        out_fams.sort(key=lambda e: e["id"])
    return out_ids, out_fams


def finish(e, family=False):
    sites = sorted(e["sites"], key=lambda s: (s["file"], s["line"]))
    sev, stat, cats, titles, rems = [], [], [], [], []
    for s in sites:
        sev += s["severity"]
        stat += s["status"]
        cats += s["category"]
        titles += [t for t in s["title"] if t]
        rems.append(s["remediation"])
    order = ["critical", "error", "warning", "info"]
    sev = sorted(set(sev), key=lambda v: order.index(v) if v in order else 9)
    present = [r for r in rems if r["present"]]
    risks = sorted({r["risk"] for r in present if r["risk"]})
    commands = clean_list([r["command"] for r in present if r["command"]])
    summaries = clean_list([r["summary"] for r in present if r["summary"]])
    tools = list(e["tools"])
    primary = [t for t in tools if t != "lib"] or tools
    out = dict(id=e["id"], tool=primary[0] if primary else "", tools=sorted(tools), category=clean_list(cats)[0] if cats else "",
               categories=sorted(set(cats)), severities=sev, statuses=sorted(set(stat)), titles=clean_list(titles),
               remediation=dict(present=bool(present), every_site=bool(present) and len(present) == len(rems),
                                risks=risks, commands=commands, summaries=summaries),
               sites=[dict(file=s["file"], line=s["line"], severity=s["severity"], status=s["status"],
                           title=s["title"], message=s["message"],
                           remediation=dict(present=bool(s["remediation"]["present"]),
                                            summary=s["remediation"]["summary"],
                                            command=s["remediation"]["command"],
                                            risk=s["remediation"]["risk"])) for s in sites])
    if family:
        out.update(pattern=e["pattern"], placeholder=e["placeholder"], placeholder_means=e["placeholder_means"],
                   values=e["values"])
        skip = INSTANCE_EXCLUDE.get(e["id"], set())
        out["instances"] = [re.sub(r"[A-Z]+(?:\.[A-Z]+)*", v, e["id"], count=1)
                            for v in (e["values"] or []) if v not in skip]
        out["match"] = family_regex(e["id"], e["pattern"])
    return out


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--root", default=os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    ap.add_argument("--inspect-dir", default=os.environ.get("LAMBOOT_INSPECT_SRC"))
    ap.add_argument("--out", help="write the catalog here instead of stdout")
    ap.add_argument("--check", metavar="FILE", help="exit 1 unless FILE equals a fresh run")
    ap.add_argument("--historical", action="store_true",
                    help="accept the families of released trees (for scanning an old checkout)")
    ap.add_argument("--previous", help="catalog to carry the inspect entries from (default: the --out or --check file)")
    a = ap.parse_args()
    global HISTORICAL
    HISTORICAL = a.historical
    root = os.path.abspath(a.root)
    inspect_dir = a.inspect_dir
    prev_path = a.previous or a.check or a.out
    previous = None
    if prev_path and os.path.exists(prev_path):
        previous = json.loads(read(prev_path))
    try:
        ids, fams = build(root, inspect_dir, previous)
    except ScanError as exc:
        print("gen-id-catalog: %s" % exc, file=sys.stderr)
        return 1
    tools = sorted({t for e in ids + fams for t in e["tools"]})
    doc = dict(catalog_version=1, tools=tools, ids=ids, families=fams)
    text = json.dumps(doc, indent=1, sort_keys=False, ensure_ascii=False) + "\n"
    if a.check:
        if read(a.check) != text:
            print("gen-id-catalog: %s is stale; run scripts/gen-id-catalog.py --out %s" % (a.check, a.check),
                  file=sys.stderr)
            return 1
        return 0
    if a.out:
        with open(a.out, "w", encoding="utf-8") as fh:
            fh.write(text)
    else:
        sys.stdout.write(text)
    return 0


if __name__ == "__main__":
    sys.exit(main())
