#!/usr/bin/env python3
"""Audit of the dual help architecture for every tool.

Usage: help_audit.py REPO

Prints one line per gap, "tool|kind|detail", sorted. Kinds:
  help-fails        `<tool> --help` or `<tool> help` doesn't exit 0
  sub-help-fails    `<tool> help <sub>` doesn't exit 0 or lacks a SYNTAX section
  toolkit-help      `lamboot-toolkit help <tool> <sub>` doesn't reach the page
  no-field          a registry entry lacks summary, syntax, an example or a maturity
  bad-maturity      a maturity outside stable, beta, experimental
  no-markers        an entry lacks offline_capable or requires_root
  bad-see-also      a see-also name that isn't a subcommand or a tool
  bad-example       an example that doesn't parse against the registry
  unlisted-flag     the parser accepts a flag no registry entry shows
  unparsed-flag     a registry entry shows a flag the parser doesn't accept
  no-registry       the tool has no registry to dump
Read-only: tools run only with --help, help and --dump-registry as the normal user.
"""
import json, os, re, shlex, subprocess, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
REPO = sys.argv[1]
sys.argv = [sys.argv[0], REPO, "none"]
import docs_lint as L  # noqa: E402

MATURITY = {"stable", "beta", "experimental"}
out = []

def add(tool, kind, detail):
    out.append(f"{tool}|{kind}|{detail}")

def runp(args):
    return L.run(args)

tools = sorted(n for n in L.all_tool_names() if n not in L.VENDORED and "alternative" not in n)
all_names = set(tools) | L.VENDORED
for t in tools:
    path = L.tool_path(t)
    reg = None
    if path:
        r = runp([path, "--dump-registry"])
        if r.returncode == 0 and r.stdout.lstrip().startswith("{"):
            reg = json.loads(r.stdout)
        r = runp([path, "--help"])
        if r.returncode != 0:
            add(t, "help-fails", f"--help exits {r.returncode}")
        r = runp([path, "help"])
        if r.returncode != 0:
            add(t, "help-fails", f"help exits {r.returncode}")
    if reg is None:
        add(t, "no-registry", "--dump-registry prints no JSON registry")
        continue
    subs = {s["name"] for s in reg["subcommands"]}
    reg_flags = set()
    for s in reg["subcommands"]:
        n = s["name"]
        for k in ("summary", "syntax"):
            if not s.get(k):
                add(t, "no-field", f"{n}: no {k}")
        if not s.get("examples"):
            add(t, "no-field", f"{n}: no example")
        if "maturity" in s:
            if s["maturity"] not in MATURITY:
                add(t, "bad-maturity", f"{n}: {s['maturity']!r}")
        elif path:
            add(t, "no-field", f"{n}: no maturity")
        if path and ("offline_capable" not in s or "requires_root" not in s):
            add(t, "no-markers", f"{n}: offline_capable or requires_root missing")
        for sa in s.get("see_also") or []:
            sa = sa.strip()
            if sa and sa not in subs and sa not in all_names and sa not in {x.split("-", 1)[-1] for x in all_names}:
                add(t, "bad-see-also", f"{n}: {sa}")
        for ex in s.get("examples") or []:
            seg = L.command_segments(ex.strip())
            if not seg:
                continue
            try:
                toks = shlex.split(seg)
            except ValueError:
                continue
            if toks[0] != t:
                continue
            known = set(L.GLOBAL_FLAGS)
            _, by_sub, tf = L.load_tool(t)
            known |= tf | by_sub.get(n, set())
            for w in toks[1:]:
                if w == "--":
                    break
                if w.startswith("-") and re.match(r"^--?[A-Za-z][A-Za-z0-9-]*(=|$)", w):
                    f = w.split("=", 1)[0]
                    if f not in known:
                        add(t, "bad-example", f"{n}: {ex.strip()[:80]}")
                        break
        text = " ".join([s.get("syntax", "")] + [a["name"] for a in s.get("args", [])])
        reg_flags |= set(L.FLAG_RE.findall(text))
        if path:
            r = runp([path, "help", n])
            if r.returncode != 0 or "SYNTAX" not in r.stdout:
                add(t, "sub-help-fails", f"help {n} exits {r.returncode}" + ("" if "SYNTAX" in r.stdout else ", no SYNTAX"))
            tk = L.tool_path("lamboot-toolkit")
            if tk and t != "lamboot-toolkit":
                r2 = runp([tk, "help", t, n])
                if r2.returncode != 0 or n not in r2.stdout:
                    add(t, "toolkit-help", f"lamboot-toolkit help {t} {n} exits {r2.returncode}")
    if path:
        _, _, parser_flags = L.load_tool(t)
        skip = L.GLOBAL_FLAGS
        libtext = open(os.path.join(REPO, "lib/lamboot-toolkit-lib.sh"), errors="replace").read()
        lib_flags = set()
        for m in re.finditer(r"^\s*((?:-{1,2}[A-Za-z0-9][A-Za-z0-9-]*(?:=\*)?\|?)+)\)", libtext, re.M):
            lib_flags |= set(re.findall(r"-{1,2}[A-Za-z0-9][A-Za-z0-9-]*", m.group(1)))
        own = parser_flags - lib_flags
        for f in sorted(own - reg_flags - skip) if t != "lamboot-toolkit" else []:
            if f.startswith("-") and not f.startswith("--") and len(f) == 2:
                continue
            add(t, "unlisted-flag", f)
        for f in sorted(reg_flags - parser_flags - skip):
            add(t, "unparsed-flag", f)
print("\n".join(sorted(set(out))))
