#!/usr/bin/env bats
# packaging/dependencies.tsv is the one table the channels' dependencies come
# from: each row must be declared, at the stated level, in every channel that
# carries it, and a declared package must be in the table.

load support/helpers
load support/dev-only

setup() {
    lbt_isolate_env
    TABLE="$LBT_REPO/packaging/dependencies.tsv"
    lbt_checkout_only packaging/deb
}

# check CHANNEL: print one line per problem.
check() {
    python3 - "$LBT_REPO" "$1" <<'PYEND'
import re, sys
root, channel = sys.argv[1], sys.argv[2]
col = {"apt": 2, "debian": 3, "rpm": 4, "arch": 5}[channel]
rows = [l.rstrip("\n").split("\t") for l in open(f"{root}/packaging/dependencies.tsv") if l.strip() and not l.startswith("#")]

def deb_fields(path):
    text = open(path).read()
    stanza = text.split("\nPackage: lamboot-tools\n", 1)[1].split("\n\n", 1)[0]
    stanza = re.sub(r"\n ", " ", stanza)
    out = {}
    for key in ("Depends", "Recommends", "Suggests"):
        m = re.search(r"^%s:(.*)$" % key, stanza, re.M)
        names = set()
        if m:
            for part in m.group(1).split(","):
                part = re.sub(r"\(.*?\)", "", part).strip()
                if part and not part.startswith("$"):
                    names.add(part.split("|")[0].strip())
        out[key.lower()] = names
    return out

def rpm_fields(path):
    text = open(path).read().split("\n%package", 1)[0]
    out = {"depends": set(), "recommends": set(), "suggests": set()}
    for key, level in (("Requires", "depends"), ("Recommends", "recommends"), ("Suggests", "suggests")):
        for m in re.finditer(r"^%s:\s*(\S+)" % key, text, re.M):
            out[level].add(m.group(1))
    return out

def arch_fields(path):
    text = open(path).read()
    dep = re.search(r"^depends=\((.*?)\)", text, re.M | re.S).group(1)
    opt = re.search(r"^optdepends=\((.*?)\)", text, re.M | re.S).group(1)
    return {"depends": set(re.findall(r"'([^':]+)'", dep)),
            "optional": set(re.findall(r"'([^':]+):", opt))}

if channel == "apt":
    f = deb_fields(f"{root}/packaging/deb/debian/control")
elif channel == "debian":
    f = deb_fields(f"{root}/packaging/debian-main/debian/control")
elif channel == "rpm":
    f = rpm_fields(f"{root}/packaging/rpm/lamboot-tools.spec")
    g = rpm_fields(f"{root}/packaging/rpm/lamboot-tools-bin.spec")
    if f != g:
        print("the two toolkit specs declare different dependencies")
else:
    f = arch_fields(f"{root}/packaging/aur/lamboot-tools-bin/PKGBUILD")

declared = set()
for need, level, *cols in rows:
    name = cols[col - 2]
    if name == "-":
        continue
    declared.add(name)
    where = f["depends"] if level == "depends" else (f["optional"] if channel == "arch" else f[level])
    if name not in where:
        print(f"{channel}: {need} should be {level}: {name}")
# Nothing weak may be declared that the table doesn't know.
known = {c[col - 2] for _, _, *c in rows}
for level in ("recommends", "suggests", "optional"):
    for name in f.get(level, ()):
        if name not in known:
            print(f"{channel}: {name} is declared ({level}) and not in packaging/dependencies.tsv")
PYEND
}

@test "the apt.lamco.ai package declares what the table says" {
    run check apt
    [ -z "$output" ] || { echo "$output" >&2; false; }
}

@test "the Debian package declares what the table says" {
    run check debian
    [ -z "$output" ] || { echo "$output" >&2; false; }
}

@test "both toolkit RPM specs declare what the table says" {
    run check rpm
    [ -z "$output" ] || { echo "$output" >&2; false; }
}

@test "the Arch package declares what the table says" {
    run check arch
    [ -z "$output" ] || { echo "$output" >&2; false; }
}

@test "the pve packages recommend bubblewrap and the virt-firmware tools" {
    grep -q 'bubblewrap' "$LBT_REPO/packaging/deb/debian/control"
    awk '/^%package -n lamboot-toolkit-pve/,/^%description -n lamboot-toolkit-pve/' "$LBT_REPO/packaging/rpm/lamboot-tools.spec" | grep -q '^Recommends:.*bubblewrap'
    awk '/^%package -n lamboot-toolkit-pve/,/^%description -n lamboot-toolkit-pve/' "$LBT_REPO/packaging/rpm/lamboot-tools.spec" | grep -q '^Recommends:.*virt-firmware'
}

@test "no package depends on gawk: the tools use only what every awk has" {
    cd "$LBT_REPO/packaging"
    run grep -rnE "^(Requires|BuildRequires|Recommends|Depends|Build-Depends):[^#]*gawk|^[[:space:]]+gawk( <[^>]*>)?,?$|'gawk'" deb debian-main rpm aur
    [ "$status" -eq 1 ] || { echo "$output" >&2; false; }
}

@test "every RPM that ships a tool requires the awk file" {
    local spec
    for spec in lamboot-tools lamboot-tools-bin; do
        [ "$(grep -c '^Requires: *\/usr\/bin\/awk$' "$LBT_REPO/packaging/rpm/$spec.spec")" -eq 2 ]
        awk '/^%package -n lamboot-migrate/,/^%description -n lamboot-migrate/' "$LBT_REPO/packaging/rpm/$spec.spec" | grep -q '^Requires: */usr/bin/awk$'
    done
    grep -q '^Requires: */usr/bin/awk$' "$LBT_REPO/packaging/rpm/lamboot-migrate-standalone.spec"
}
