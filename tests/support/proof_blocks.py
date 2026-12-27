#!/usr/bin/env python3
"""Do the help outputs quoted in the correction sheets still match the tools?

Usage: proof_blocks.py REPO
Runs every quoted command that only prints help or a schema, and lists each
block whose text differs. Scans of a host aren't rerun.
"""
import glob, os, re, subprocess, sys

repo = sys.argv[1]
env = dict(os.environ, LAMBOOT_LIB_DIR=f"{repo}/lib", LC_ALL="C.UTF-8",
           PATH=f"{repo}/tools:{repo}/pve/tools:" + os.environ["PATH"])
HELP_ONLY = re.compile(r"lamboot-[a-z-]+ help\b|lamboot-[a-z-]+( [a-z-]+)? (--help|--json-schema)\b")
for sheet in sorted(glob.glob(f"{repo}/docs/handoff/website/corrections/*.md")):
    for block in re.findall(r"```console\n(.*?)\n```", open(sheet).read(), re.S):
        commands = [line for line in block.split("\n") if line.startswith("$ ")]
        if len(commands) != 1 or not HELP_ONLY.match(commands[0][2:]) or "lamboot-reader" in commands[0]:
            continue
        out = subprocess.run(["bash", "-c", commands[0][2:]], capture_output=True, text=True,
                             env=env, timeout=60).stdout.rstrip("\n")
        if f"{commands[0]}\n{out}" != block:
            print(f"{os.path.basename(sheet)}: stale: {commands[0]}")
