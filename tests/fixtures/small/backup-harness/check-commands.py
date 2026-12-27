"""Check that every lamboot command a finding suggests exists.

Usage: check-commands.py TOOLS_DIR < commands   (one command per line)

A line is a command a tool tells the user to run, such as
"sudo lamboot-backup restore <arg> --include-entries". Its tool must exist in
TOOLS_DIR, its first word after the tool must be a subcommand that tool's
registry lists (or the tool must have none), and every flag must appear in that
subcommand's syntax or argument list, or be one of the toolkit's global flags.
Words with a placeholder in them ($, <, >, {) are values and aren't checked.
Prints one line per problem; exit 1 when there is any.
"""
import json
import os
import shlex
import subprocess
import sys

GLOBAL = {"--json", "--quiet", "-q", "--verbose", "-v", "--no-color", "--dry-run", "--yes", "-y",
          "--force", "--auto", "--offline", "--backup-dir", "--help", "-h", "--version", "--json-schema",
          "--dump-registry", "--"}
cache = {}


def registry(tools_dir, tool):
    if tool not in cache:
        path = os.path.join(tools_dir, tool)
        if not os.path.isfile(path):
            cache[tool] = None
        else:
            env = dict(os.environ, LAMBOOT_LIB_DIR=os.path.join(tools_dir, "..", "lib"))
            out = subprocess.run([path, "--dump-registry"], capture_output=True, text=True, env=env, check=False)
            try:
                cache[tool] = json.loads(out.stdout)
            except ValueError:
                cache[tool] = None
    return cache[tool]


def known_flags(sub):
    text = sub.get("syntax", "") + " " + " ".join(a.get("name", "") for a in sub.get("args", []))
    flags = set()
    for word in text.replace("|", " ").replace("[", " ").replace("]", " ").split():
        if word.startswith("-"):
            flags.add(word)
    return flags


def main():
    tools_dir = sys.argv[1]
    bad = 0
    for line in sys.stdin:
        line = line.strip()
        if not line:
            continue
        words = shlex.split(line)
        if words and words[0] == "sudo":
            words = words[1:]
        if not words or not words[0].startswith("lamboot-"):
            continue
        tool, rest = words[0], words[1:]
        reg = registry(tools_dir, tool)
        if reg is None:
            print(f"{line}: there is no tool {tool}")
            bad += 1
            continue
        subs = {s["name"]: s for s in reg["subcommands"]}
        for s in reg["subcommands"]:
            for alias in s.get("aliases", []):
                subs[alias] = s
        first = next((w for w in rest if not w.startswith("-")), None)
        sub = None
        if first is not None and first in subs:
            sub = subs[first]
        elif first is not None and subs and not any(c in first for c in "$<>{}") and rest.index(first) == 0:
            print(f"{line}: {tool} has no subcommand {first}")
            bad += 1
            continue
        flags = known_flags(sub) if sub else set().union(*(known_flags(s) for s in subs.values())) if subs else set()
        for w in rest:
            if not w.startswith("-") or any(c in w for c in "$<>{}"):
                continue
            flag = w.split("=", 1)[0]
            if flag not in flags and flag not in GLOBAL:
                print(f"{line}: {tool} {first or ''} has no option {flag}".replace("  ", " "))
                bad += 1
    sys.exit(1 if bad else 0)


main()
