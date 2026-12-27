#!/usr/bin/env python3
"""Audit of the dual help architecture for lamboot-diagnose, lamboot-doctor and lamboot-toolkit.

Usage: diag-doctor-toolkit-help-audit.py REPO TOOL

Prints one line per gap, "kind|detail", sorted; no output means no gap. TOOL is
lamboot-diagnose, lamboot-doctor or lamboot-toolkit. Checks, all against the
tool in REPO/tools run with LAMBOOT_LIB_DIR=REPO/lib:

  help-fails        `--help`, `help`, `help <sub>` (or an alias) doesn't exit 0
  toolkit-help      `lamboot-toolkit help <tool> <sub>` doesn't reach the page
  no-field          an entry lacks summary, syntax, category, doc_url or an example
  bad-maturity      a maturity outside stable, beta, experimental
  no-markers        offline_capable or requires_root isn't a boolean
  bad-see-also      a see-also name that isn't a subcommand or a tool
  bad-example       an example that doesn't parse against the registry
  bad-syntax        a syntax line that doesn't start with the tool
  unlisted-flag     the parser accepts a flag no registry entry shows
  unparsed-flag     a registry entry shows a flag the parser doesn't accept
  missing-flag      a flag the subcommand takes isn't in its own entry (WANT below)
  dump-disagrees    --dump-registry and a help depth say different things
  leak              a private path, repository or internal id in the registry text

For lamboot-toolkit also, against the whole suite (the tools in tools/,
pve/tools and vendor/bin):

  suite-help        `lamboot-toolkit help`, `help <tool>` or `help <tool> <sub>` fails
                    for a tool of the suite table, for a subcommand its registry lists
  own-help          `lamboot-toolkit help <own subcommand>` fails
  list-disagrees    `lamboot-toolkit list --json` and a tool's registry say different things

Everything runs as the normal user and only with --help, help, list and
--dump-registry, so the audit changes nothing.
"""
import json
import os
import re
import shlex
import subprocess
import sys

REPO, TOOL = os.path.abspath(sys.argv[1]), sys.argv[2]
TOOLS = os.path.join(REPO, "tools")
PVE = os.path.join(REPO, "pve/tools")
ARCH = subprocess.run(["uname", "-m"], capture_output=True, text=True).stdout.strip()
VENDOR = os.path.join(REPO, "vendor/bin", ARCH)
ENV = dict(os.environ, LAMBOOT_LIB_DIR=os.path.join(REPO, "lib"),
           LAMBOOT_TOOLKIT_TOOL_PATH=":".join([TOOLS, PVE, VENDOR]))
ENV.pop("LAMBOOT_TOOLKIT_NO_SIBLINGS", None)
MATURITY = {"stable", "beta", "experimental"}
FLAG = re.compile(r"(?<![\w-])(--?[A-Za-z][A-Za-z0-9-]*)")

# The flags each subcommand takes, from the code that reads them.
WANT = {
    "lamboot-diagnose": {
        "scan": "--esp --offline --category --skip --id --fail-on --min-severity --with-remediation --vars-file --watch",
        "explain": "--list --json",
    },
    "lamboot-doctor": {
        "check": "--auto --risk-limit --policy --no-repair --no-clean --offline --doctor-resume --keep-resume-state --yes",
        "clean": "--apply --only --category --backup-dir --yes",
        "restore": "--backup-dir --only --yes",
    },
    "lamboot-toolkit": {
        "explain": "--list --json",
        "update": "--check",
    },
}

LEAKS = [
    (r"(?<![\w.])~/[A-Za-z]", "a home-relative path"),
    (r"/home/[a-z][a-z0-9_-]*/", "a home directory"),
    (r"/var/tmp/", "a scratch path"),
    (r"[a-z0-9-]+\.a\.lamco\.io", "an internal host"),
    (r"\bT[1-5]-[0-9]{2}\b", "an internal finding id"),
    (r"\bLAB[CNPR]?-[0-9]{2}\b", "an internal finding id"),
    (r"\bWP[0-9]{1,2}\b", "a work package name"),
    (r"\bSDS-[0-9]", "an internal spec id"),
    (r"lamco-admin/(?:lamboot-dev|lamboot-tools-dev)\b", "a private repository"),
    (r"(?<![\w-])lamboot-dev(?![\w-])", "a private repository"),
    (r"(?<![\w-])lamco-admin(?![\w/-])", "the private admin repository"),
]

out = []


def add(kind, detail):
    out.append(f"{kind}|{detail}")


def run(args, timeout=60):
    return subprocess.run(args, stdin=subprocess.DEVNULL, capture_output=True, text=True,
                          env=ENV, timeout=timeout)


def load_registry(path):
    r = run([path, "--dump-registry"])
    try:
        return json.loads(r.stdout)
    except ValueError:
        return None


def find(name):
    for d in (TOOLS, PVE, VENDOR):
        p = os.path.join(d, name)
        if os.path.isfile(p) and os.access(p, os.X_OK):
            return p
    return None


path = os.path.join(TOOLS, TOOL)
reg = load_registry(path)
if reg is None:
    print("no-registry|--dump-registry prints no JSON")
    sys.exit(0)

subs = {s["name"]: s for s in reg["subcommands"]}
names = set(subs)
aliases = {a: s["name"] for s in reg["subcommands"] for a in s.get("aliases", [])}
every_name = names | set(aliases)
tools = {os.path.basename(p) for d in (TOOLS, PVE) if os.path.isdir(d)
         for p in os.listdir(d) if p.startswith("lamboot-")}
tools |= {"lamboot-capcheck", "lamboot-reader"}
tool_words = tools | {t[len("lamboot-"):] for t in tools}

# --- the parser's flags, from the tool and the library -------------------------
src = open(path, errors="replace").read()
own_flags = set()
m = re.search(r"^parse_args\(\) \{(.*?)^\}", src, re.M | re.S)
if m:
    for line in re.finditer(r"^\s*((?:-{1,2}[A-Za-z0-9][A-Za-z0-9-]*(?:=\*)?\|?)+)\)", m.group(1), re.M):
        own_flags |= set(re.findall(r"-{1,2}[A-Za-z0-9][A-Za-z0-9-]*", line.group(1)))
elif TOOL != "lamboot-toolkit":
    add("bad-syntax", "the tool's parse_args function wasn't found")
if TOOL == "lamboot-toolkit":
    own_flags = {"--list", "--check"}
lib = open(os.path.join(REPO, "lib/lamboot-toolkit-lib.sh"), errors="replace").read()
global_flags = set()
for line in re.finditer(r"^\s*((?:-{1,2}[A-Za-z0-9][A-Za-z0-9-]*(?:=\*)?\|?)+)\)", lib, re.M):
    global_flags |= set(re.findall(r"-{1,2}[A-Za-z0-9][A-Za-z0-9-]*", line.group(1)))
global_flags |= {"--help", "-h", "--version", "--json", "--json-schema", "--verbose", "-v", "--quiet", "-q",
                 "--no-color", "--dry-run", "--yes", "-y", "--force", "--auto", "--offline",
                 "--suggest-next-command", "--backup-dir", "--dump-registry"}
known = own_flags | global_flags

# --- the depths ----------------------------------------------------------------
for form in (["--help"], ["help"]):
    r = run([path] + form)
    if r.returncode != 0:
        add("help-fails", f"{' '.join(form)} exits {r.returncode}")
    if TOOL == "lamboot-toolkit":
        continue
    for n, s in subs.items():
        if n not in r.stdout or s["summary"] not in r.stdout:
            add("dump-disagrees", f"{' '.join(form)} doesn't list {n} with its summary")

reg_flags = set()
for n, s in subs.items():
    text = " ".join([s.get("syntax", "")] + [a["name"] for a in s.get("args", [])])
    entry_flags = set(FLAG.findall(text))
    reg_flags |= entry_flags

    for k in ("summary", "syntax", "category", "doc_url"):
        if not s.get(k):
            add("no-field", f"{n}: no {k}")
    if not s.get("examples"):
        add("no-field", f"{n}: no example")
    if s.get("maturity") not in MATURITY:
        add("bad-maturity", f"{n}: {s.get('maturity')!r}")
    if not isinstance(s.get("offline_capable"), bool) or not isinstance(s.get("requires_root"), bool):
        add("no-markers", f"{n}: offline_capable or requires_root missing")
    for sa in s.get("see_also") or []:
        sa = sa.strip()
        if sa and sa not in every_name and sa not in tool_words:
            add("bad-see-also", f"{n}: {sa}")
    syn = s.get("syntax", "")
    if not syn.startswith(TOOL):
        add("bad-syntax", f"{n}: {syn[:60]}")

    for ex in s.get("examples") or []:
        seg = re.sub(r"^sudo\s+", "", ex.strip())
        seg = re.split(r"\s+\|\s+", seg)[0]
        try:
            toks = shlex.split(seg)
        except ValueError:
            add("bad-example", f"{n}: {ex[:70]}")
            continue
        bad = not toks or toks[0] != TOOL
        if not bad:
            sub = next((t for t in toks[1:] if not t.startswith("-")), None)
            # diagnose and doctor take their default subcommand without the word,
            # and diagnose takes a category word in its place
            if TOOL == "lamboot-toolkit" and sub not in every_name:
                bad = True
            for w in toks[1:]:
                if w == "--":
                    break
                mm = re.match(r"^--?[A-Za-z][A-Za-z0-9-]*(=|$)", w)
                if mm and w.split("=", 1)[0] not in known:
                    bad = True
        if bad:
            add("bad-example", f"{n}: {ex[:70]}")

    for flag in WANT.get(TOOL, {}).get(n, "").split():
        if flag not in entry_flags and not re.search(r"(?<![\w-])" + re.escape(flag) + r"(?![\w-])", text + " " + s.get("notes", "")):
            add("missing-flag", f"{n}: {flag}")

    for form in [["help", n]] + [["help", a] for a in s.get("aliases", [])]:
        r = run([path] + list(form))
        if r.returncode != 0 or "SYNTAX:" not in r.stdout:
            add("help-fails", f"{' '.join(form)} exits {r.returncode}")
            continue
        for want, label in ((syn, "syntax"), (s["summary"], "summary"), (f"Maturity: {s['maturity']}", "maturity")):
            if want not in r.stdout:
                add("dump-disagrees", f"help {n}: {label} differs from --dump-registry")
        for a in s.get("args", []):
            if a["name"] not in r.stdout:
                add("dump-disagrees", f"help {n}: argument {a['name']} missing")
        for ex in s.get("examples", []):
            if ex not in r.stdout:
                add("dump-disagrees", f"help {n}: an example is missing")
    if TOOL != "lamboot-toolkit":
        tk = os.path.join(TOOLS, "lamboot-toolkit")
        for word in [n] + list(s.get("aliases", [])):
            r = run([tk, "help", TOOL, word])
            if r.returncode != 0 or "SYNTAX:" not in r.stdout:
                add("toolkit-help", f"lamboot-toolkit help {TOOL} {word} exits {r.returncode}")

    blob = json.dumps(s)
    for rx, why in LEAKS:
        mm = re.search(rx, blob)
        if mm:
            add("leak", f"{n}: {why}: {mm.group(0)}")

r = run([path, "--help"])
for rx, why in LEAKS:
    mm = re.search(rx, r.stdout)
    if mm:
        add("leak", f"--help: {why}: {mm.group(0)}")

for f in sorted(own_flags - reg_flags - global_flags):
    if f.startswith("-") and not f.startswith("--") and len(f) == 2:
        continue
    add("unlisted-flag", f)
for f in sorted(reg_flags - own_flags - global_flags):
    add("unparsed-flag", f)

# --- the suite entry point: every tool, every subcommand --------------------------
if TOOL == "lamboot-toolkit":
    tk = path
    for n in sorted(names):
        r = run([tk, "help", n])
        if r.returncode != 0 or "SYNTAX:" not in r.stdout:
            add("own-help", f"lamboot-toolkit help {n} exits {r.returncode}")
    r = run([tk, "help"])
    table = re.findall(r'^\s+"(lamboot-[a-z0-9-]+)\|', src, re.M)
    listing = run([tk, "list", "--json"])
    try:
        inventory = {t["name"]: t for t in json.loads(listing.stdout)["data"]["tools"]}
    except (ValueError, KeyError):
        inventory = {}
        add("list-disagrees", "list --json isn't an envelope with data.tools")
    for t in table:
        p = find(t)
        r = run([tk, "help", t])
        if r.returncode != 0 or not r.stdout.strip():
            add("suite-help", f"lamboot-toolkit help {t} exits {r.returncode}")
        if p is None:
            add("suite-help", f"{t} isn't found by the audit, so its pages can't be checked")
            continue
        inv = inventory.get(t)
        if not inv or not inv.get("installed"):
            add("list-disagrees", f"list --json doesn't show {t} as installed")
        treg = load_registry(p)
        if treg is None:
            # A tool that publishes no registry (the mirrored LamBoot sources, the
            # bundled programs) gets its own `help` or its --help text; there is no
            # list of subcommands to walk.
            r = run([tk, "help", t, "x-no-such-subcommand"])
            if r.returncode != 0 or not r.stdout.strip():
                add("suite-help", f"lamboot-toolkit help {t} <sub> exits {r.returncode}")
            continue
        subnames = [s["name"] for s in treg["subcommands"]]
        if inv and subnames and inv.get("maturity") != treg["subcommands"][0].get("maturity"):
            add("list-disagrees", f"{t}: list says {inv.get('maturity')!r}, its registry's first entry says {treg['subcommands'][0].get('maturity')!r}")
        for sn in subnames:
            r = run([tk, "help", t, sn])
            if r.returncode != 0 or not r.stdout.strip():
                add("suite-help", f"lamboot-toolkit help {t} {sn} exits {r.returncode}")
    for t in ("lamboot-capcheck", "lamboot-reader"):
        p = find(t)
        if p is None:
            continue
        r = run([p, "help"])
        if r.returncode != 0:
            add("suite-help", f"{t} help exits {r.returncode}")
        r = run([tk, "help", t])
        if r.returncode != 0 or not r.stdout.strip():
            add("suite-help", f"lamboot-toolkit help {t} exits {r.returncode}")

print("\n".join(sorted(set(out))))
