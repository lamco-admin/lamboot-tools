#!/usr/bin/env bats
# publish/release-version.py: every version site agrees, the apt.lamco.ai
# version sorts above Debian's for the same upstream version, and a bump in a
# scratch copy leaves every site consistent and every package file parseable.

load support/helpers
load support/dev-only

TOOL="$BATS_TEST_DIRNAME/../publish/release-version.py"

setup() {
    lbt_isolate_env
    lbt_dev_only publish
    TREE="$BATS_TEST_TMPDIR/tree"
    mkdir -p "$TREE"
    cp -r "$LBT_REPO"/{publish,packaging,lib,tools,pve,man,docs,scripts} "$TREE/"
    cp "$LBT_REPO"/{CHANGELOG.md,README.md,ROADMAP.md} "$TREE/"
    # The bumps go to the release after the tree's own, so they stay bumps when
    # the tree itself takes a new version.
    NOW=$(python3 "$TREE/publish/release-version.py" toolkit)
    local major minor
    IFS=. read -r major minor _ <<<"$NOW"
    NEXT="$major.$((minor + 1)).0"
}

@test "every version site of the tree agrees" {
    run python3 "$TOOL" check
    [ "$status" -eq 0 ] || { echo "$output" >&2; false; }
}

@test "a disagreeing site is named" {
    python3 - "$TREE" <<'PYEND'
import re, sys
p = sys.argv[1] + "/packaging/aur/lamboot-tools-bin/PKGBUILD"
s = open(p).read()
open(p, "w").write(re.sub(r"^pkgver=\S+", "pkgver=0.1.0", s, flags=re.M))
PYEND
    run python3 "$TREE/publish/release-version.py" check
    [ "$status" -eq 1 ]
    [[ "$output" == *"MISMATCH PKGBUILD: 0.1.0"* ]]
}

@test "the apt.lamco.ai version sorts above Debian's for 0.10.0 and keeps -1 before it" {
    lbt_need dpkg
    [ "$(python3 "$TOOL" apt-version 0.10.0)" = "0.10.0+lamco1-1" ]
    [ "$(python3 "$TOOL" apt-version 0.9.2)" = "0.9.2-1" ]
    dpkg --compare-versions "0.10.0+lamco1-1" gt "0.10.0+ds-1"
    dpkg --compare-versions "0.10.0+lamco1-1" gt "0.10.0+ds-2"
    dpkg --compare-versions "0.10.0+lamco1-1" gt "0.9.2+ds-2"
    # The plain revision is the one that loses to Debian's package.
    dpkg --compare-versions "0.10.0-1" lt "0.10.0+ds-1"
}

@test "a bump writes one version into every site and every package file still parses" {
    run python3 "$TREE/publish/release-version.py" bump "$NEXT" --date 2027-01-15
    [ "$status" -eq 0 ] || { echo "$output" >&2; false; }
    grep -q "^version = \"$NEXT\"" "$TREE/packaging/release.toml"
    grep -q "^readonly LAMBOOT_TOOLKIT_VERSION=\"$NEXT\"" "$TREE/lib/lamboot-toolkit-lib.sh"
    grep -q "^pkgver=$NEXT" "$TREE/packaging/aur/lamboot-tools-bin/PKGBUILD"
    grep -q "pkgver = $NEXT" "$TREE/packaging/aur/lamboot-tools-bin/.SRCINFO"
    grep -q "releases/download/v$NEXT/lamboot-tools-$NEXT.tar.gz" "$TREE/packaging/homebrew/lamboot-tools.rb"
    grep -q "^## \[$NEXT\] — 2027-01-15" "$TREE/CHANGELOG.md"
    grep -q '^## \[Unreleased\]' "$TREE/CHANGELOG.md"
    if command -v dpkg-parsechangelog >/dev/null 2>&1; then
        [ "$(dpkg-parsechangelog -l "$TREE/packaging/deb/debian/changelog" -S Version)" = "$NEXT+lamco1-1" ]
        [ "$(dpkg-parsechangelog -l "$TREE/packaging/debian-main/debian/changelog" -S Version)" = "$NEXT+ds-1" ]
    fi
    if command -v rpmspec >/dev/null 2>&1; then
        local s
        for s in lamboot-tools lamboot-tools-bin; do
            rpmspec -P "$TREE/packaging/rpm/$s.spec" | grep -q "^Version: *$NEXT$"
            rpmspec -P "$TREE/packaging/rpm/$s.spec" | grep -q "$NEXT-1$"
        done
    fi
}

@test "a bump carries the pending Debian entry's changes into the new upstream entry" {
    local top log="$TREE/packaging/debian-main/debian/changelog"
    { printf 'lamboot-tools (%s+ds-2) UNRELEASED; urgency=medium\n\n  * A pending change. (Closes: #1234567)\n\n -- A Maintainer <maintainer@example.org>  Thu, 07 Jan 2027 12:00:00 +0000\n\n' "$NOW"
      awk '/^lamboot-tools / && !/UNRELEASED/ { on = 1 } on { print }' "$log"; } > "$log.new"
    mv "$log.new" "$log"
    python3 "$TREE/publish/release-version.py" bump "$NEXT" --date 2027-01-15 >/dev/null
    top=$(awk -v v="lamboot-tools ($NEXT+ds-1)" 'index($0, v) == 1 { on = 1 } on && /^ -- / { exit } on { print }' "$log")
    [[ "$top" == *"New upstream release."* ]]
    [[ "$top" == *"1234567"* ]]
    ! grep -q 'UNRELEASED' "$TREE/packaging/debian-main/debian/changelog"
}

# The generators run the tools and read the whole tree, so this one needs all of it.
@test "the check passes after a bump and the regeneration it asks for" {
    lbt_need make
    local full="$BATS_TEST_TMPDIR/full"
    mkdir -p "$full"
    cp -a "$LBT_REPO/." "$full/"
    python3 "$full/publish/release-version.py" bump "$NEXT" --date 2027-01-15 >/dev/null
    (cd "$full" && python3 scripts/gen-findings-index.py all && make -B man) >"$BATS_TEST_TMPDIR/regen.log" 2>&1 ||
        { tail -20 "$BATS_TEST_TMPDIR/regen.log" >&2; false; }
    run python3 "$full/publish/release-version.py" check
    [ "$status" -eq 0 ] || { echo "$output" >&2; false; }
}

@test "the findings generator's version may run one release ahead, and a bump writes it" {
    local f="$TREE/scripts/gen-findings-index.py" toolkit
    toolkit=$(python3 "$TREE/publish/release-version.py" toolkit)
    set_current() {
        awk -v v="$1" '/^CURRENT_VERSION = / { $0 = "CURRENT_VERSION = \"" v "\"" } { print }' "$f" > "$f.new"
        mv "$f.new" "$f"
    }
    local major minor patch v far
    IFS=. read -r major minor patch <<<"$toolkit"
    far="$major.$((minor + 2)).0"
    for v in "$toolkit" "$major.$minor.$((patch + 1))" "$major.$((minor + 1)).0" "$((major + 1)).0.0"; do
        set_current "$v"
        run python3 "$TREE/publish/release-version.py" check
        [[ "$output" != *"gen-findings-index.py"* ]] || { echo "$v: $output" >&2; false; }
    done
    for v in 0.0.1 "$far"; do
        set_current "$v"
        run python3 "$TREE/publish/release-version.py" check
        [ "$status" -eq 1 ]
        [[ "$output" == *"MISMATCH scripts/gen-findings-index.py: $v"* ]] || { echo "$v: $output" >&2; false; }
    done
    python3 "$TREE/publish/release-version.py" bump "$far" --date 2027-01-15 >/dev/null
    grep -q "^CURRENT_VERSION = \"$far\"" "$f"
}

@test "the .SRCINFO is what the PKGBUILD makes" {
    diff <(python3 "$TOOL" srcinfo) "$LBT_REPO/packaging/aur/lamboot-tools-bin/.SRCINFO"
}

@test "the PKGBUILD names a signing key and a signature source" {
    local pkg="$LBT_REPO/packaging/aur/lamboot-tools-bin/PKGBUILD"
    grep -q "^validpgpkeys=('CA11F781516743D5D9A1A12F17B95B68A50CD3A7')" "$pkg"
    grep -q 'tar.gz.asc' "$pkg"
}

@test "a bump writes the toolkit version into the hand-written sites and leaves each tool's own" {
    local own
    own=$(grep -m1 '^LAMBOOT_TOOL_VERSION=' "$TREE/tools/lamboot-diagnose")
    python3 "$TREE/publish/release-version.py" bump "$NEXT" --date 2027-01-15 >/dev/null
    grep -q "^__version__ = \"$NEXT\"" "$TREE/tools/lamboot_toolkit/__init__.py"
    grep -q "(lamboot-tools $NEXT)$" "$TREE/README.md"
    grep -q "download/v$NEXT/lamboot-tools-$NEXT.tar.gz" "$TREE/docs/QUICK-START.md"
    grep -q "Shipping release: lamboot-tools $NEXT" "$TREE/ROADMAP.md"
    [ "$(grep -m1 '^LAMBOOT_TOOL_VERSION=' "$TREE/tools/lamboot-diagnose")" = "$own" ]
}

@test "after a bump the check names the generated files until they're regenerated" {
    python3 "$TREE/publish/release-version.py" bump "$NEXT" --date 2027-01-15 >/dev/null
    run python3 "$TREE/publish/release-version.py" --check
    [ "$status" -eq 1 ]
    [[ "$output" == *"MISMATCH docs/handoff/registry/lamboot-esp.json: $NOW (expected $NEXT)"* ]]
}

@test "a disagreeing hand-written site and a stale copy of a tool's version are named" {
    local f="$TREE/tools/lamboot_toolkit/__init__.py" own
    own=$(awk -F'"' '/^LAMBOOT_TOOL_VERSION=/ { print $2; exit }' "$TREE/tools/lamboot-migrate")
    printf '__version__ = "0.1.0"\n' > "$f"
    printf 'LAMBOOT_TOOL_VERSION="7.7.7"\n' > "$TREE/tools/lamboot-migrate"
    run python3 "$TREE/publish/release-version.py" check
    [ "$status" -eq 1 ]
    [[ "$output" == *"MISMATCH tools/lamboot_toolkit/__init__.py: 0.1.0"* ]]
    [[ "$output" == *"lamboot-migrate-standalone.spec: $own (expected 7.7.7)"* ]]
}

# Anything shaped like a version site has to be one the script knows.
@test "the script knows every version site in the tree" {
    run python3 - "$LBT_REPO" <<'PYEND'
import importlib.util, os, re, sys
root = sys.argv[1]
spec = importlib.util.spec_from_file_location("rv", root + "/publish/release-version.py")
rv = importlib.util.module_from_spec(spec)
spec.loader.exec_module(rv)
V = r"\d+\.\d+\.\d+"
forms = re.compile("|".join([
    r'^[ \t]*(?:readonly )?[A-Z_]*VERSION ?= ?"%s"' % V, r'^__version__ = "%s"' % V, r"^pkgver ?= ?%s" % V,
    r"^Version:\s+%s" % V, r"^%%global toolkit_version\s+%s" % V, r'"toolkit_version": "%s"' % V,
    r"releases/download/v%s" % V, r"lamboot-tools-%s\.tar" % V, r'^\.TH .*"lamboot-tools %s"' % V,
    r"\(lamboot-tools %s\)" % V, r"Shipping release: lamboot-tools %s" % V, r"Toolkit v%s" % V]), re.M)
# Records and design texts that name a version on purpose.
history = ("CHANGELOG.md", "docs/archive/", "docs/analysis/", "docs/lamboot-migrate/", "docs/findings/",
           "docs/SPEC-", "docs/handoff/samples/", "docs/handoff/id-catalog.json", "tests/", "pve/tests/",
           "tools/tests/", "vendor/", "build/", "dist/", ".git/")
fixed = {str(p.relative_to(rv.ROOT)) for p in (rv.TOML, rv.LIB, *rv.SPECS, rv.STANDALONE, rv.PKGBUILD,
                                              rv.SRCINFO, rv.FORMULA)}
known = [(p, pat) for p, pat in rv.TOOL_SITES.values()] + [(p, pat) for p, pat, _ in rv.TEXT_SITES] + [rv.NEXT_SITE]
used = set()
for base, dirs, names in os.walk(root):
    for name in names:
        path = os.path.join(base, name)
        rel = os.path.relpath(path, root)
        if rel.startswith(history) or name == "changelog" or os.path.islink(path):
            continue
        try:
            text = open(path, encoding="utf-8").read()
        except (UnicodeDecodeError, OSError):
            continue
        line_of = lambda i: text.count("\n", 0, i)
        covered = {line_of(m.start(1)) for p, pat in known if p == rel for m in re.finditer(pat, text, re.M)}
        covered |= {line_of(m.start(1)) for g, pat, _ in rv.GENERATED if rv.Path(rel).match(g)
                    for m in re.finditer(pat, text, re.M)}
        for m in forms.finditer(text):
            line = text.splitlines()[line_of(m.start())]
            if line_of(m.start()) in covered or rel in fixed:
                continue
            excused = [(p, var) for p, var, why in rv.NOT_SITES if p == rel and why and var + "=" in line]
            if excused:
                used.update(excused)
                continue
            print(f"{rel}:{line_of(m.start()) + 1}: {line.strip()[:100]}")
for p, var, why in rv.NOT_SITES:
    if (p, var) not in used:
        print(f"stale non-site entry: {p} {var}")
PYEND
    [ "$status" -eq 0 ] && [ -z "$output" ] || { echo "$output" >&2; false; }
}

# The mirrored tools carry LamBoot's version, so they aren't in the table.
@test "every tool changed since 0.9.2 has its own version above 0.9.2's" {
    run python3 - "$LBT_REPO" <<'PYEND'
import hashlib, importlib.util, sys
from pathlib import Path
root = Path(sys.argv[1])
spec = importlib.util.spec_from_file_location("rv", root / "publish/release-version.py")
rv = importlib.util.module_from_spec(spec)
spec.loader.exec_module(rv)
rows = [l.split("\t") for l in (root / "tests/fixtures/tool-versions-0.9.2.tsv").read_text().splitlines() if not l.startswith("#")]
for name in sorted(set(rv.TOOL_SITES) - set(rv.MIRRORED) - {r[0] for r in rows}):
    # A tool that 0.9.2 didn't carry has no earlier version to differ from.
    print(f"{name}: not in the table")
for name, old, digest in rows:
    path = root / rv.TOOL_SITES[name][0]
    files = sorted(path.parent.glob("*.py")) if path.suffix == ".py" else [path]
    changed = hashlib.sha256(b"".join(f.read_bytes() for f in files)).hexdigest() != digest
    if changed and rv.vtuple(rv.tool_version(name)) <= rv.vtuple(old):
        print(f"{name}: changed since 0.9.2 and still says {rv.tool_version(name)} (0.9.2 had {old})")
PYEND
    [ "$status" -eq 0 ] && [ -z "$output" ] || { echo "$output" >&2; false; }
}

@test "a tool's version changed by hand in one site fails the check, for every tool" {
    local name file n=0
    while read -r name file; do
        cp "$TREE/$file" "$BATS_TEST_TMPDIR/keep"
        awk '!done && /^(LAMBOOT_TOOL_VERSION|__version__ )=/ { sub(/[0-9]+\.[0-9]+\.[0-9]+/, "7.7.7"); done = 1 } { print }' \
            "$BATS_TEST_TMPDIR/keep" > "$TREE/$file"
        run python3 "$TREE/publish/release-version.py" check
        [ "$status" -eq 1 ] && [[ "$output" == *"/$name.json: "*"(expected 7.7.7)"* ]] ||
            { echo "$name: $output" >&2; false; }
        cp "$BATS_TEST_TMPDIR/keep" "$TREE/$file"
        n=$((n + 1))
    done < <(python3 -c 'import runpy, sys
m = runpy.run_path(sys.argv[1], run_name="x")
print("\n".join(f"{n} {p}" for n, (p, _) in m["TOOL_SITES"].items() if n not in m["MIRRORED"]))' "$TREE/publish/release-version.py")
    [ "$n" -ge 13 ]
}

@test "a copy of a tool's version changed by hand is named" {
    local f="$TREE/man/lamboot-esp.1"
    awk '/^\.TH / { sub(/lamboot-esp [0-9.]+/, "lamboot-esp 7.7.7") } { print }' "$f" > "$f.new"
    mv "$f.new" "$f"
    run python3 "$TREE/publish/release-version.py" check
    [ "$status" -eq 1 ]
    [[ "$output" == *"MISMATCH man/lamboot-esp.1: 7.7.7"* ]]
}

@test "the tool subcommand writes every hand-written site of one tool and no other" {
    local other
    other=$(grep -m1 '^LAMBOOT_TOOL_VERSION=' "$TREE/tools/lamboot-esp")
    run python3 "$TREE/publish/release-version.py" tool lamboot-migrate 9.1.0 --date 2027-01-15
    [ "$status" -eq 0 ] || { echo "$output" >&2; false; }
    grep -q '^LAMBOOT_TOOL_VERSION="9.1.0"' "$TREE/tools/lamboot-migrate"
    grep -q '^Version:        9.1.0$' "$TREE/packaging/rpm/lamboot-migrate-standalone.spec"
    grep -q '^\* Fri Jan 15 2027 .* - 9.1.0-1$' "$TREE/packaging/rpm/lamboot-migrate-standalone.spec"
    [ "$(grep -m1 '^LAMBOOT_TOOL_VERSION=' "$TREE/tools/lamboot-esp")" = "$other" ]
    run python3 "$TREE/publish/release-version.py" tool lamboot-diagnose 9.2.0
    [ "$status" -eq 0 ] || { echo "$output" >&2; false; }
    grep -q '^lamboot-diagnose 9.2.0 (lamboot-tools' "$TREE/README.md"
    grep -q '^  "version": "9.2.0"' "$TREE/docs/JSON-SCHEMA.md"
}

@test "the tool subcommand refuses a mirrored tool, an unknown one and a version that isn't higher" {
    run python3 "$TREE/publish/release-version.py" tool lamboot-pve-monitor 9.0.0
    [ "$status" -eq 1 ]
    [[ "$output" == *"mirrored from lamboot-dev"* ]]
    run python3 "$TREE/publish/release-version.py" tool lamboot-nothing 9.0.0
    [ "$status" -eq 1 ]
    run python3 "$TREE/publish/release-version.py" tool lamboot-esp 0.1.0
    [ "$status" -eq 1 ]
    [[ "$output" == *"isn't higher"* ]]
}
