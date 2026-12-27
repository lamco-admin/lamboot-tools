#!/usr/bin/env python3
"""Checks that the shipped documents describe the code.

Usage: docs_lint.py REPO CHECK [FILE...]

CHECK is one of:
  commands   every fenced command line that starts with a lamboot tool name
             parses against that tool's registry
  names      every lamboot-* word names a real tool, library, file or package
  links      every relative link resolves
  banned     no old domain name, private path, internal id or lab VM number
  versions   no version string other than the ones the tree reports
  exitcodes  EXIT-CODES.md and the library name the same codes
  specs      each spec's status table equals the one verify-claims.sh prints

Every check prints one line per problem, "FILE:LINE: message", and exits 1
when it printed any. Read-only: the tools run only with --dump-registry,
--help or --version, as the normal user.
"""
import json
import os
import re
import shlex
import subprocess
import sys

REPO = sys.argv[1]
CHECK = sys.argv[2]
FILES = sys.argv[3:]

TOOL_DIRS = ["tools", "pve/tools"]
# Bundled binaries: the flag set comes from their own --help.
VENDORED = {"lamboot-capcheck", "lamboot-reader"}

# Run by a unit and not typed by a person, so the README's list leaves it out.
INTERNAL = {"lamboot-migrate": {"remove-grub-armed"}}

GLOBAL_FLAGS = {
    "--help", "-h", "--version", "--json", "--json-schema", "--verbose", "-v",
    "--quiet", "-q", "--no-color", "--dry-run", "--yes", "-y", "--force",
    "--auto", "--offline", "--suggest-next-command", "--dump-registry",
}

FLAG_RE = re.compile(r"(?<![\w-])(--?[A-Za-z][A-Za-z0-9-]*)")


def run(args, **kw):
    env = dict(os.environ, LAMBOOT_LIB_DIR=os.path.join(REPO, "lib"), NO_COLOR="1")
    return subprocess.run(args, capture_output=True, text=True, env=env, timeout=60, **kw)


def tool_path(name):
    for d in TOOL_DIRS:
        p = os.path.join(REPO, d, name)
        if os.path.isfile(p):
            return p
    return None


def all_tool_names():
    names = set()
    for d in TOOL_DIRS:
        full = os.path.join(REPO, d)
        if os.path.isdir(full):
            names |= {n for n in os.listdir(full)
                      if n.startswith("lamboot-") and os.path.isfile(os.path.join(full, n))}
    return names | VENDORED


_cache = {}


def load_tool(name):
    """Return (subcommands, flags_by_sub, tool_flags, strict) for a tool."""
    if name in _cache:
        return _cache[name]
    subs, by_sub, tool_flags = {}, {}, set()
    path = tool_path(name)
    reg = None
    if path:
        r = run([path, "--dump-registry"])
        if r.returncode == 0 and r.stdout.lstrip().startswith("{"):
            reg = json.loads(r.stdout)
    if reg:
        for s in reg["subcommands"]:
            text = " ".join([s.get("syntax", ""), s.get("summary", ""), " ".join(s.get("examples", [])),
                             " ".join(s.get("notes", []) if isinstance(s.get("notes"), list) else [str(s.get("notes", ""))])]
                            + [a["name"] + " " + a.get("description", "") for a in s.get("args", [])])
            flags = set(FLAG_RE.findall(text))
            for key in [s["name"]] + list(s.get("aliases", [])):
                subs[key] = s["name"]
                by_sub[key] = flags
    # Flags the tool's own parser handles, whether or not the registry lists them.
    srcs = []
    if path:
        srcs.append(path)
        pkg = os.path.join(os.path.dirname(path), name.replace("-", "_"))
        if os.path.isdir(pkg):
            for f in os.listdir(pkg):
                if f.endswith(".py"):
                    srcs.append(os.path.join(pkg, f))
    if path and open(path, errors="replace").readline().startswith("#!/bin/bash"):
        srcs.append(os.path.join(REPO, "lib/lamboot-toolkit-lib.sh"))
    for src in srcs:
        try:
            text = open(src, errors="replace").read()
        except OSError:
            continue
        for m in re.finditer(r"^\s*((?:-{1,2}[A-Za-z0-9][A-Za-z0-9-]*(?:=\*)?\|?)+)\)", text, re.M):
            for fl in re.findall(r"-{1,2}[A-Za-z0-9][A-Za-z0-9-]*", m.group(1)):
                tool_flags.add(fl)
        # The toolkit reads its subcommands' own flags by comparing words. In
        # other tools such a comparison is about another program's arguments.
        if name == "lamboot-toolkit":
            tool_flags |= set(re.findall(r"""==\s*["']?(--[A-Za-z][A-Za-z0-9-]*)""", text))
        for m in re.finditer(r"add_argument\(([^)]*)\)", text):
            tool_flags |= set(re.findall(r"""["'](-{1,2}[A-Za-z0-9][A-Za-z0-9-]*)["']""", m.group(1)))
    if (name in VENDORED or not reg) and path is None and name in VENDORED:
        for arch in ("x86_64", "aarch64"):
            b = os.path.join(REPO, "vendor/bin", arch, name)
            if os.path.isfile(b) and os.access(b, os.X_OK):
                try:
                    r = run([b, "--help"])
                    tool_flags |= set(FLAG_RE.findall(r.stdout + r.stderr))
                    break
                except Exception:
                    continue
    elif path and not reg:
        r = run([path, "--help"])
        tool_flags |= set(FLAG_RE.findall(r.stdout + r.stderr))
    _cache[name] = (subs, by_sub, tool_flags)
    return _cache[name]


def fenced_lines(path):
    """Yield (lineno, text) of command lines inside fenced blocks, with
    backslash continuations joined and prompts removed."""
    lines = open(path, errors="replace").read().split("\n")
    in_block, lang, buf, start = False, "", "", 0
    for i, line in enumerate(lines, 1):
        if line.lstrip().startswith("```"):
            if in_block:
                in_block = False
                if buf:
                    yield start, lang, buf
                    buf = ""
            else:
                in_block, lang = True, line.strip()[3:].strip()
            continue
        if not in_block:
            for m in re.finditer(r"`([^`\n]+)`", line):
                if re.match(r"^(\$ )?(sudo\s+)?lamboot-[a-z]", m.group(1)) and " " in m.group(1):
                    yield i, "inline", m.group(1)
            continue
        if buf:
            buf += " " + line.strip()
        else:
            buf, start = line.strip(), i
        if buf.endswith("\\"):
            buf = buf[:-1].rstrip()
            continue
        yield start, lang, buf
        buf = ""


PLANNED = re.compile(r"planned for|not yet|not lab-verified|# planned", re.I)


def command_segments(text):
    text = re.sub(r"^\$\s+", "", text)
    text = re.sub(r"^(sudo(\s+-\S+)*\s+)+", "", text)
    text = re.sub(r"^(\w+=\S+\s+)+", "", text)
    text = re.sub(r"^(sudo(\s+-\S+)*\s+)+", "", text)
    if not text.startswith("lamboot-"):
        return None
    text = re.split(r"\s+#\s|\s+#$", text)[0]
    text = re.split(r"\s*(?:\|\||&&|\||;|>>?|2>|<)\s*", text)[0]
    return text.strip()


def check_commands(files):
    bad = 0
    for f in files:
        for ln, lang, raw in fenced_lines(f):
            if PLANNED.search(raw):
                continue
            seg = command_segments(raw)
            if not seg:
                continue
            try:
                toks = shlex.split(seg)
            except ValueError:
                toks = seg.split()
            name = toks[0]
            if name not in all_tool_names() and name not in {"lamboot-install", "lamboot-tools", "lamboot-dev"}:
                print(f"{f}:{ln}: no such tool: {name}")
                bad += 1
                continue
            if name in {"lamboot-install", "lamboot-dev"}:
                continue
            subs, by_sub, tool_flags = load_tool(name)
            rest = toks[1:]
            sub = None
            for t in rest:
                if t.startswith("-"):
                    continue
                if t in subs:
                    sub = subs[t]
                elif t == "help":
                    sub = "help"
                break
            # a positional word where this tool has subcommands only
            if subs and rest and sub is None:
                first = next((t for t in rest if not t.startswith("-")), None)
                if first and first != "help" and re.fullmatch(r"[a-z][a-z-]*", first) and name in STRICT_SUBCOMMANDS:
                    print(f"{f}:{ln}: {name} has no subcommand '{first}'")
                    bad += 1
                    continue
            known = set(GLOBAL_FLAGS) | tool_flags
            if sub:
                known |= by_sub.get(sub, set())
            else:
                for v in by_sub.values():
                    known |= v
            for t in rest:
                if t == "--":
                    break
                if not t.startswith("-") or t in {"-", "--"}:
                    continue
                flag = t.split("=", 1)[0]
                if not re.match(r"^--?[A-Za-z][A-Za-z0-9-]*(=|$)", t):
                    continue
                if flag not in known:
                    print(f"{f}:{ln}: {name}{' ' + sub if sub else ''} has no option {flag}")
                    bad += 1
    return bad


# Tools where the first word after the name must be a subcommand.
STRICT_SUBCOMMANDS = {
    "lamboot-toolkit", "lamboot-backup", "lamboot-esp", "lamboot-migrate", "lamboot-nvram",
    "lamboot-signing-keys", "lamboot-uki-build", "lamboot-pve-fleet", "lamboot-pve-migrate",
    "lamboot-pve-setup",
}

KNOWN_NAMES = {
    "lamboot-tools", "lamboot-toolkit-pve", "lamboot-monitor", "lamboot-install", "lamboot-dev", "lamboot-mark-success",
    "lamboot-toolkit-lib", "lamboot-toolkit-help", "lamboot-capcheck-bridge", "lamboot-varstore",
    "lamboot-grub-removal", "lamboot-offline-sandbox", "lamboot-esp-snapshot", "lamboot-envelope",
    "lamboot-tools-schema", "lamboot-tools-dev", "lamboot-tools-bin", "lamboot-migrate-standalone",
    "lamboot-tools-firmware", "lamboot-uki", "lamboot-rollback", "lamboot-hookscript", "lamboot-pve",
    "lamboot-tools-pve", "lamboot-kernel-hook", "lamboot-keys", "lamboot-ovmf-vars",
}


def check_names(files):
    bad = 0
    tools = all_tool_names()
    extra = set(KNOWN_NAMES)
    for f in files:
        for i, line in enumerate(open(f, errors="replace"), 1):
            for m in re.finditer(r"(?<![\w/.-])(lamboot-[a-z][a-z0-9-]*)", line):
                w = m.group(1).rstrip("-")
                # a release tarball's name; the versions check reads its number
                if w in tools or w in extra or re.fullmatch(r"lamboot-tools-\d+", w):
                    continue
                if os.path.exists(os.path.join(REPO, "lib", w + ".sh")):
                    continue
                if w + ".sh" in {x for x in os.listdir(os.path.join(REPO, "lib"))}:
                    continue
                print(f"{f}:{i}: unknown name: {w}")
                bad += 1
    return bad


LINK_RE = re.compile(r"(?<!\!)\[[^\]]*\]\(([^)\s]+)(?:\s+\"[^\"]*\")?\)")


def check_links(files):
    bad = 0
    for f in files:
        base = os.path.dirname(os.path.abspath(f))
        in_fence = False
        for i, line in enumerate(open(f, errors="replace"), 1):
            if line.lstrip().startswith("```"):
                in_fence = not in_fence
                continue
            if in_fence:
                continue
            for m in LINK_RE.finditer(line):
                target = m.group(1)
                if re.match(r"^[a-z][a-z0-9+.-]*:", target) or target.startswith("#"):
                    continue
                path = target.split("#", 1)[0]
                if not path:
                    continue
                if not os.path.exists(os.path.normpath(os.path.join(base, path))):
                    print(f"{f}:{i}: broken link: {target}")
                    bad += 1
    return bad


def banned_patterns():
    dom = "lamboot" + "." + "dev"
    return [
        (re.escape(dom), "the old domain name"),
        (r"(?<![\w.])~/[A-Za-z]", "a home-relative path"),
        (r"/home/[a-z][a-z0-9_-]*/", "a home directory"),
        (r"/var/tmp/", "a scratch path"),
        (r"[a-z0-9-]+\.a\.lamco\.io", "an internal host"),
        (r"\bssh [a-z][a-z0-9_-]*@[a-z0-9.-]+", "an ssh login"),
        (r"\bT[1-5]-[0-9]{2}\b", "an internal finding id"),
        (r"\bLAB[CNP]?-[0-9]{2}\b", "an internal finding id"),
        (r"\bWP[0-9]{1,2}\b", "a work package name"),
        (r"\bVM[ -]?(?:104|120|130|140|201|370|372|384|385|386|391|392)\b", "a lab VM number"),
        (r"lamco-admin/(?:lamboot-dev|lamboot-tools-dev)\b", "a private repository"),
        (r"(?<![\w-])lamboot-dev(?![\w-])", "a private repository"),
        (r"(?<![\w-])lamco-admin(?![\w/-])", "the private admin repository"),
    ]


def check_banned(files):
    bad = 0
    pats = [(re.compile(p), why) for p, why in banned_patterns()]
    for f in files:
        for i, line in enumerate(open(f, errors="replace"), 1):
            for rx, why in pats:
                m = rx.search(line)
                if m:
                    print(f"{f}:{i}: {why}: {m.group(0)}")
                    bad += 1
    return bad


def tree_versions():
    out = set()
    lib = open(os.path.join(REPO, "lib/lamboot-toolkit-lib.sh")).read()
    m = re.search(r'LAMBOOT_TOOLKIT_VERSION="([^"]+)"', lib)
    toolkit = m.group(1)
    out.add(toolkit)
    for d in TOOL_DIRS:
        full = os.path.join(REPO, d)
        for n in os.listdir(full):
            p = os.path.join(full, n)
            if os.path.isfile(p):
                t = open(p, errors="replace").read()
                for mm in re.finditer(r'LAMBOOT_TOOL_VERSION="([^"]+)"', t):
                    out.add(mm.group(1))
    prov = os.path.join(REPO, "vendor/BINARY-PROVENANCE.txt")
    if os.path.isfile(prov):
        for line in open(prov):
            parts = [p.strip() for p in line.split("|")]
            if len(parts) > 2 and parts[1].startswith("v"):
                out.add(parts[1][1:])
    return toolkit, {re.sub(r"-dev$", "", v) for v in out}


PLANNED_VERSIONS = {"0.11.0", "0.12.0", "0.13.0"}
SEMVER = re.compile(r"(?<![\w.-])(\d+\.\d+\.\d+)(?![\w.]*\d)(-[a-z]\w*)?")


def check_versions(files):
    bad = 0
    toolkit, tree_ok = tree_versions()
    for f in files:
        ok = set(tree_ok)
        text = open(f, errors="replace").read()
        for m in re.finditer(r"<!-- docs-lint versions ([0-9. ]+) -->", text):
            ok |= set(m.group(1).split())
        for i, line in enumerate(text.split("\n"), 1):
            for m in SEMVER.finditer(line):
                v = m.group(1)
                if v in ok:
                    continue
                if v in PLANNED_VERSIONS and re.search(r"planned for|staged for|in " + re.escape(v), line):
                    continue
                if m.group(2) or re.search(r"kernel|vmlinuz|initrd|uname|linux-image", line, re.I):
                    continue
                print(f"{f}:{i}: version {v} is not one this tree reports (toolkit {toolkit})")
                bad += 1
    return bad


def check_exitcodes(files):
    bad = 0
    lib = open(os.path.join(REPO, "lib/lamboot-toolkit-lib.sh")).read()
    code = {m.group(1): int(m.group(2)) for m in re.finditer(r"readonly (EXIT_[A-Z_]+)=(\d+)", lib)}
    for f in files:
        doc = {}
        for i, line in enumerate(open(f, errors="replace"), 1):
            m = re.match(r"\|\s*(\d+)\s*\|\s*`(EXIT_[A-Z_]+)`", line)
            if m:
                doc[m.group(2)] = int(m.group(1))
        for k, v in doc.items():
            if code.get(k) != v:
                print(f"{f}: {k}={v} in the document, {code.get(k)} in the library")
                bad += 1
        for k, v in code.items():
            if k not in doc:
                print(f"{f}: {k}={v} is in the library and not in the table")
                bad += 1
    return bad


def check_specs(files):
    bad = 0
    r = subprocess.run(["bash", os.path.join(REPO, "scripts/verify-claims.sh"), "--gaps"],
                       capture_output=True, text=True, cwd=REPO,
                       env=dict(os.environ, LAMBOOT_LIB_DIR=os.path.join(REPO, "lib"), NO_COLOR="1"))
    tables = {}
    cur = None
    for line in r.stdout.split("\n"):
        m = re.match(r"### (lamboot-[a-z-]+) \(documented in (SPEC-[A-Z-]+\.md)\)", line)
        if m:
            cur = m.group(2)
            tables[cur] = []
            continue
        if cur and line.startswith("|"):
            tables[cur].append(line)
        elif cur and line.strip() == "" and tables[cur]:
            cur = None
    for f in files:
        base = os.path.basename(f)
        want = tables.get(base)
        if want is None:
            continue
        got, on = [], False
        for line in open(f, errors="replace"):
            line = line.rstrip("\n")
            if line.startswith("## Implemented and not yet"):
                on = True
                continue
            if on and line.startswith("|"):
                got.append(line)
            elif on and got and not line.startswith("|"):
                break
        if got != want:
            print(f"{f}: the implemented/not-yet table differs from `scripts/verify-claims.sh --gaps`")
            bad += 1
    return bad


def registry_subcommands(name):
    subs, by_sub, _ = load_tool(name)
    return {v for v in subs.values()}


def registry_offline(name):
    path = tool_path(name)
    if not path:
        return None
    r = run([path, "--dump-registry"])
    if r.returncode != 0 or not r.stdout.lstrip().startswith("{"):
        return None
    return {s["name"] for s in json.loads(r.stdout)["subcommands"] if s.get("offline_capable")}


def check_glance(files):
    """The subcommand block of README.md equals the registries, both ways."""
    bad = 0
    f = files[0]
    lines = open(f, errors="replace").read().split("\n")
    try:
        start = next(i for i, l in enumerate(lines) if l.startswith("## Subcommands at a glance"))
    except StopIteration:
        print(f"{f}: no 'Subcommands at a glance' section")
        return 1
    block, on = [], False
    for l in lines[start:]:
        if l.startswith("```"):
            if on:
                break
            on = True
            continue
        if on:
            block.append(l)
    entries, cur = {}, None
    for l in block:
        m = re.match(r"^(lamboot-[a-z-]+)\s+(.*)$", l)
        if m:
            cur = m.group(1)
            entries[cur] = m.group(2)
        elif cur and l.strip():
            entries[cur] += " " + l.strip()
    documented = {t: {w for w in re.split(r"[\s·]+", v) if w} for t, v in entries.items()}
    for t, subs in documented.items():
        real = registry_subcommands(t)
        for w in sorted(subs - real):
            print(f"{f}: {t} {w} is documented and the registry has no such subcommand")
            bad += 1
        for w in sorted(real - subs - INTERNAL.get(t, set())):
            print(f"{f}: {t} {w} is in the registry and missing from the glance block")
            bad += 1
    for t in sorted(all_tool_names() - VENDORED):
        if t in documented:
            continue
        if load_tool(t)[0]:
            print(f"{f}: {t} has a registry and no line in the glance block")
            bad += 1
    return bad


def check_offline(files):
    """The offline table of CLI-CONTRACTS.md equals the registries' offline_capable flags."""
    bad = 0
    f = files[0]
    doc = {}
    for l in open(f, errors="replace"):
        m = re.match(r"^\|\s*`(lamboot-[a-z-]+)`\s*\|\s*(.*?)\s*\|\s*$", l)
        if m and "`" in m.group(2):
            doc[m.group(1)] = set(re.findall(r"`([a-z-]+)`", m.group(2)))
    seen = set()
    for t in sorted(all_tool_names() - VENDORED):
        real = registry_offline(t)
        if real is None:
            continue
        seen.add(t)
        want = doc.get(t, set())
        if want != real:
            print(f"{f}: {t} offline subcommands: document {sorted(want)}, registry {sorted(real)}")
            bad += 1
    return bad


def check_banned_light(files):
    bad = 0
    keep = ("old domain", "internal finding id", "work package", "lab VM number", "internal host")
    pats = [(re.compile(p), why) for p, why in banned_patterns() if any(k in why for k in keep)]
    for f in files:
        for i, line in enumerate(open(f, errors="replace"), 1):
            for rx, why in pats:
                m = rx.search(line)
                if m:
                    print(f"{f}:{i}: {why}: {m.group(0)}")
                    bad += 1
    return bad


def check_readme_docs_refs(files):
    """The public sync ships no docs/ files, so a shipped file must not name one."""
    bad = 0
    rx = re.compile(r"\bdocs/[A-Z][A-Z0-9_.-]*\.md\b", re.I)
    for f in files:
        for i, line in enumerate(open(f, errors="replace"), 1):
            m = rx.search(line)
            if m:
                print(f"{f}:{i}: names {m.group(0)}, which the public tree doesn't ship")
                bad += 1
    return bad


def check_dashes(files):
    """No em or en dash in prose (code blocks and code spans carry real tool output)."""
    bad = 0
    for f in files:
        in_fence = False
        for i, line in enumerate(open(f, errors="replace"), 1):
            if line.lstrip().startswith("```"):
                in_fence = not in_fence
                continue
            if in_fence:
                continue
            prose = re.sub(r"`[^`]*`", "", line)
            if "\u2014" in prose or "\u2013" in prose:
                print(f"{f}:{i}: em or en dash in prose")
                bad += 1
    return bad


def check_attribution(files):
    """The words are assembled from pieces so this file doesn't carry them."""
    bad = 0
    words = ["Cl" + "aude", "Anthr" + "opic", "co-authored" + "-by", "generated" + " with", "cl" + "aude.ai"]
    rx = re.compile("|".join(re.escape(w) for w in words), re.I)
    keep = re.compile(r"CL" + r"AUDE\.md")
    for f in files:
        for i, line in enumerate(open(f, errors="replace"), 1):
            if rx.search(keep.sub("", line)):
                print(f"{f}:{i}: attribution text")
                bad += 1
    return bad


CHECKS = {
    "dashes": check_dashes, "attribution": check_attribution,
    "glance": check_glance, "offline": check_offline, "banned-light": check_banned_light,
    "docs-refs": check_readme_docs_refs,
    "commands": check_commands, "names": check_names, "links": check_links,
    "banned": check_banned, "versions": check_versions, "exitcodes": check_exitcodes,
    "specs": check_specs,
}

if __name__ == "__main__":
    sys.exit(1 if CHECKS[CHECK](FILES) else 0)
