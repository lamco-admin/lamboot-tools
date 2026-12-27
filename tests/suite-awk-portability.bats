#!/usr/bin/env bats
# Debian and Ubuntu ship mawk and Alpine ships busybox awk. A shell script of
# this tree uses no function or variable that only gawk has.

load support/helpers

@test "no shipped shell script uses a gawk-only awk construct" {
    cd "$LBT_REPO"
    local f bad=""
    while IFS= read -r f; do
        head -n 1 "$f" | grep -q '^#!.*sh' || continue
        bad+=$(grep -nHE '(^|[^.A-Za-z0-9_])(strtonum|gensub|asorti?|systime|strftime|mktime)[[:space:]]*\(|PROCINFO|IGNORECASE|BEGINFILE|ENDFILE|(^|[^.A-Za-z0-9_])match\([^()]*,[^()]*,[[:space:]]*[A-Za-z_]+\)' "$f" | grep -vE '^[^:]+:[0-9]+:[[:space:]]*#' || true)
    done < <(find tools lib pve/tools scripts publish -type f ! -name '*.py' ! -name '*.json')
    [ -z "$bad" ] || { echo "$bad"; return 1; }
}

# mawk and busybox awk don't take these inside a program: GNU escapes, intervals
# (mawk before 1.3.4) and the GNU-only words. Gawk invocations by name count too.
@test "no shipped awk program uses a GNU escape, an interval or a GNU-only word" {
    cd "$LBT_REPO"
    run python3 - tools lib pve/tools scripts publish packaging contrib systemd Makefile <<'PYEND'
import os, re, sys
checks = [r'\\[swyBSW<>]', r'\{[0-9]+(,[0-9]*)?\}', r'\b(and|or|xor|compl|lshift|rshift|patsplit|typeof|isarray)\s*\(',
          r'\bswitch\s*\(|\b(FPAT|FIELDWIDTHS)\b|\|&|@include']
program = re.compile(r"""\bawk\b(?:\s+-[vF]\s*(?:"[^"]*"|'[^']*'|[^\s'"]+))*\s+'([^']*)'""")
files = []
for root in sys.argv[1:]:
    if os.path.isfile(root):
        files.append(root)
    for base, _, names in os.walk(root):
        files += [os.path.join(base, n) for n in names if not n.endswith((".py", ".json", ".pyc"))]
for path in files:
    text = open(path, errors="replace").read()
    for m in re.finditer(r"(?m)^[^#\n]*?(?:^|[;|&(]\s*)gawk\s", text):
        print(f"{path}: calls gawk by name")
    for m in program.finditer(text):
        for check in checks:
            for hit in re.finditer(check, m.group(1)):
                print(f"{path}:{text[:m.start(1) + hit.start()].count(chr(10)) + 1}: {hit.group(0)}")
PYEND
    [ "$status" -eq 0 ] && [ -z "$output" ] || { echo "$output" >&2; false; }
}
