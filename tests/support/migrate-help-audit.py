#!/usr/bin/env python3
"""Audit of the dual help architecture for lamboot-migrate.

Usage: migrate-help-audit.py REPO

Prints one line per gap, "kind|detail", sorted; no output means no gap. Checks,
all against REPO/tools/lamboot-migrate run with LAMBOOT_LIB_DIR=REPO/lib:

  help-fails        `--help`, `help` or `help <sub>` doesn't exit 0
  toolkit-help      `lamboot-toolkit help lamboot-migrate <sub>` doesn't reach the page
  no-field          an entry lacks summary, syntax, category, doc_url or an example
  bad-maturity      a maturity outside stable, beta, experimental
  no-markers        offline_capable or requires_root isn't a boolean
  bad-see-also      a see-also name that isn't a subcommand or a tool
  bad-example       an example that doesn't parse against the registry
  bad-syntax        a syntax line that doesn't start with the tool and subcommand
  unlisted-flag     the parser accepts a flag no registry entry shows
  unparsed-flag     a registry entry shows a flag the parser doesn't accept
  missing-flag      a flag the subcommand takes isn't in its own entry (WANT below)
  dump-disagrees    --dump-registry and a help depth say different things
  leak              a private path, repository or internal id in the registry text
                    or anywhere in the tool's source
  stale             a sentence the tool's behavior has outgrown (STALE below)
  missing-text      a sentence the help must say plainly (MUST_SAY below)

Everything runs as the normal user and only with --help, help and
--dump-registry, so the audit changes nothing.
"""
import json
import os
import re
import shlex
import subprocess
import sys

REPO, TOOL = os.path.abspath(sys.argv[1]), "lamboot-migrate"
TOOLS = os.path.join(REPO, "tools")
ENV = dict(os.environ, LAMBOOT_LIB_DIR=os.path.join(REPO, "lib"),
           LAMBOOT_TOOLKIT_TOOL_PATH=TOOLS, LAMBOOT_TOOLKIT_NO_SIBLINGS="1")
MATURITY = {"stable", "beta", "experimental"}
FLAG = re.compile(r"(?<![\w-])(--?[A-Za-z][A-Za-z0-9-]*(?:=now)?)")

# The flags each subcommand takes, from the code that reads them. The audit
# demands each one in that subcommand's own entry (syntax or argument names).
WANT = {
    "lamboot-migrate": {
        "to-uefi": "--disk --target-disk --esp-disk --esp-size --bootloader --method --cmdline --backup-dir --stage --skip-verify --keep-legacy-mbr --reboot --yes",
        "to-lamboot": "--esp --cmdline --preserve-grub --remove-grub --remove-grub=now --unsigned --reboot --yes",
        "to-uki": "--kernel --esp --cmdline --key --cert --passphrase --keep --reboot --yes",
        "remove-grub": "--disarm --json --yes",
        "verify": "--all --path --esp --json",
        "rollback": "--backup-dir --disk --yes",
        "preflight": "--disk --esp-disk --method --esp-size --capcheck-gate --json",
        "status": "--json",
    },
}

# Sentences the help can't carry any more.
STALE = [
    (r"--yes, --auto and --force don't answer", "the old confirmation statement"),
    (r"A typed word is always required", "the old rollback statement"),
    (r"\(DANGEROUS\)", "the old --remove-grub text"),
    (r"after verify passes", "the old --remove-grub text"),
    (r"pipe the word", "the old unattended advice"),
    (r"Where to store the backup", "the old --backup-dir text"),
    (r"\bSDS-[0-9]", "an internal spec id"),
]

# Text the registry has to say plainly: (subcommand, what it must contain, why).
MUST_SAY = [
    ("to-uefi", "--yes", "what answers the conversion prompt"),
    ("to-uefi", "--auto and --force alone don't answer it", "the narrowing from 0.9.2"),
    ("to-lamboot", "first boot where LamBoot proves", "that --remove-grub arms"),
    ("to-lamboot", "remove-grub-without-boot-test", "the immediate form's second word"),
    ("to-lamboot", "no flag answers it", "that the immediate word needs typing"),
    ("to-lamboot", "proxmox-boot-tool", "the refusal"),
    ("rollback", "restore-running-disk", "the escalation word"),
    ("rollback", "--yes answers the rollback prompt", "what answers it"),
    ("remove-grub", "restore-grub", "the rollback word"),
    ("verify", "before 0.10.0", "the older-backup text"),
]

LEAKS = [
    (r"(?<![\w.])~/[A-Za-z]", "a home-relative path"),
    (r"/home/[a-z][a-z0-9_-]*/", "a home directory"),
    (r"/var/tmp/", "a scratch path"),
    (r"[a-z0-9-]+\.a\.lamco\.io", "an internal host"),
    (r"\bT[1-5]-[0-9]{2}\b", "an internal finding id"),
    (r"\bLAB[CNP]?-[0-9]{2}\b", "an internal finding id"),
    (r"\bWP[0-9]{1,2}\b", "a work package name"),
    (r"\bSDS-[0-9]", "an internal spec id"),
    (r"lamco-admin/(?:lamboot-dev|lamboot-tools-dev)\b", "a private repository"),
    (r"(?<![\w-])lamboot-dev(?![\w-])", "a private repository"),
    (r"(?<![\w-])lamco-admin(?![\w/-])", "the private admin repository"),
    (r"\bKEY-GENERATION\b|\bOVMF-VARS-PROXMOX\b", "a private document name"),
]

out = []


def add(kind, detail):
    out.append(f"{kind}|{detail}")


def run(args, timeout=60):
    return subprocess.run(args, stdin=subprocess.DEVNULL, capture_output=True, text=True,
                          env=ENV, timeout=timeout)


path = os.path.join(TOOLS, TOOL)
r = run([path, "--dump-registry"])
try:
    reg = json.loads(r.stdout)
except ValueError:
    print("no-registry|--dump-registry prints no JSON")
    sys.exit(0)

subs = {s["name"]: s for s in reg["subcommands"]}
names = set(subs)
aliases = {a: s["name"] for s in reg["subcommands"] for a in s.get("aliases", [])}
every_name = names | set(aliases)
tools = {os.path.basename(p) for d in (TOOLS, os.path.join(REPO, "pve/tools")) if os.path.isdir(d)
         for p in os.listdir(d) if p.startswith("lamboot-")}
tool_words = tools | {t[len("lamboot-"):] for t in tools}

# --- the parser's flags, from the tool and the library -------------------------
src = open(path, errors="replace").read()
m = re.search(r"^_migrate_option\(\) \{(.*?)^\}", src, re.M | re.S)
own_flags = set()
if m:
    for line in re.finditer(r"^\s*((?:-{1,2}[A-Za-z0-9][A-Za-z0-9-]*(?:=[A-Za-z*]+)?\|?)+)\)", m.group(1), re.M):
        own_flags |= set(re.findall(r"-{1,2}[A-Za-z0-9][A-Za-z0-9-]*(?:=[a-z]+)?", line.group(1)))
else:
    add("bad-syntax", "the tool's option function wasn't found")
lib = open(os.path.join(REPO, "lib/lamboot-toolkit-lib.sh"), errors="replace").read()
global_flags = set()
for line in re.finditer(r"^\s*((?:-{1,2}[A-Za-z0-9][A-Za-z0-9-]*(?:=[A-Za-z*]+)?\|?)+)\)", lib, re.M):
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
    for n, s in subs.items():
        if n not in r.stdout or s["summary"] not in r.stdout:
            add("dump-disagrees", f"{' '.join(form)} doesn't list {n} with its summary")

# the flags the registry shows, per entry and in all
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
    if not (syn.startswith(f"{TOOL} {n}") or any(syn.startswith(f"{TOOL} {a}") for a in s.get("aliases", []))):
        add("bad-syntax", f"{n}: {syn[:60]}")

    for ex in s.get("examples") or []:
        seg = ex.strip()
        seg = re.sub(r"^sudo\s+", "", seg)
        seg = re.split(r"\s+#\s", seg)[0]
        seg = re.split(r"\s+\|\s+", seg)[0]
        try:
            toks = shlex.split(seg)
        except ValueError:
            add("bad-example", f"{n}: {ex[:70]}")
            continue
        bad = False
        if not toks or toks[0] != TOOL:
            bad = True
        else:
            sub = next((t for t in toks[1:] if not t.startswith("-")), None)
            if sub not in every_name:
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

# --- the whole source: private paths and internal ids in comments and messages --
for lineno, line in enumerate(src.splitlines(), 1):
    for rx, why in LEAKS:
        mm = re.search(rx, line)
        if mm:
            add("leak", f"tools/{TOOL}:{lineno}: {why}: {mm.group(0)}")

# --- sentences the help has outgrown, and ones it must say -----------------------
helptext = {n: json.dumps(s) for n, s in subs.items()}
for n, blob in helptext.items():
    for rx, why in STALE:
        mm = re.search(rx, blob)
        if mm:
            add("stale", f"{n}: {why}: {mm.group(0)[:50]}")
for n, want, why in MUST_SAY:
    if n in subs and want not in " ".join(
            [subs[n].get("notes", "")] + [a["description"] for a in subs[n].get("args", [])]):
        add("missing-text", f"{n}: {why} ({want})")

print("\n".join(sorted(set(out))))
