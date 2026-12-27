#!/usr/bin/env bats
# packaging/deb: the apt.lamco.ai packages. One source builds three: the
# toolkit, the single-file lamboot-migrate and the Proxmox companion.
#
# The build runs dpkg-buildpackage -b in a scratch copy of the tree laid out as
# the release tarball is, once for amd64 and once for arm64 (the vendored
# aarch64 binaries need no arm64 toolchain: the packages hold no compiled code
# of their own). Offline; skipped where dpkg-buildpackage or debhelper is missing.

load support/helpers
load support/dev-only

DEB_DIR="$BATS_TEST_DIRNAME/../packaging/deb/debian"
LIST="$BATS_TEST_DIRNAME/../packaging/lib-files.txt"

# Lay the scratch tree out as the tarball is, then build for one architecture.
build_for() {
    local arch="$1" dest="$2" src="$BATS_TEST_DIRNAME/.." tree
    tree="$dest/lamboot-tools-src"
    "$src/scripts/stage-release-tree" "$tree"
    rm -rf "$tree/pve/tests" "$tree/tests"
    cp -r "$DEB_DIR" "$tree/debian"
    local flags=(-us -uc -b -d)
    [ "$arch" = native ] || flags+=("-a$arch")
    (cd "$tree" && dpkg-buildpackage "${flags[@]}" >"$dest/build.log" 2>&1) || { tail -20 "$dest/build.log" >&2; return 1; }
}

# The Debian main source: the same tarball, with the repack's exclusions applied.
build_debian_main() {
    local dest="$1" src="$BATS_TEST_DIRNAME/.." tree
    tree="$dest/lamboot-tools-src"
    "$src/scripts/stage-release-tree" "$tree"
    rm -rf "$tree/vendor/bin" "$tree/tools/lamboot-inspect" "$tree/tools/lamboot_inspect" \
        "$tree/tools/lamboot-inspect-alternative" "$tree/man/lamboot-inspect.1"
    cp -r "$src/packaging/debian-main/debian" "$tree/debian"
    (cd "$tree" && DEB_BUILD_OPTIONS=nocheck dpkg-buildpackage -us -uc -b -d >"$dest/build.log" 2>&1) \
        || { tail -20 "$dest/build.log" >&2; return 1; }
}

setup_file() {
    command -v dpkg-buildpackage >/dev/null 2>&1 || return 0
    [ -d "$DEB_DIR" ] || return 0
    export TMPDIR="$BATS_FILE_TMPDIR"
    mkdir -p "$BATS_FILE_TMPDIR/native" "$BATS_FILE_TMPDIR/arm64"
    build_for native "$BATS_FILE_TMPDIR/native"
    build_for arm64 "$BATS_FILE_TMPDIR/arm64"
    mkdir -p "$BATS_FILE_TMPDIR/main"
    build_debian_main "$BATS_FILE_TMPDIR/main"
}

setup() {
    lbt_need dpkg-buildpackage
    lbt_checkout_only packaging/deb
    N="$BATS_FILE_TMPDIR/native"
    A="$BATS_FILE_TMPDIR/arm64"
}

deb_of() { ls "$1"/lamboot-tools-src/../"$2"_*.deb | head -1; }
files_of() { dpkg-deb -c "$1" | awk '{ print $6 }' | sed 's|^\./|/|'; }

@test "the source builds three binary packages" {
    ls "$N"/"lamboot-tools_"*.deb "$N"/"lamboot-migrate_"*.deb "$N"/"lamboot-toolkit-pve_"*.deb
}

@test "lamboot-tools holds every shipped library file, the unit, the examples and the alternatives pieces" {
    local f files
    files=$(files_of "$(deb_of "$N" lamboot-tools)")
    while read -r f; do
        grep -qx "/usr/lib/lamboot-tools/$f" <<<"$files" || { echo "not in the package: $f" >&2; false; }
    done < <(awk '$1 == "ship" { print $2 }' "$LIST")
    grep -qx /usr/lib/systemd/system/lamboot-inspect.service <<<"$files"
    grep -qx /usr/share/doc/lamboot-tools/examples/systemd/lamboot-diagnose-report.timer <<<"$files"
    grep -qx /usr/lib/lamboot-tools/lamboot-inspect-alternative <<<"$files"
    grep -qx /usr/bin/lamboot-nvram <<<"$files"
    grep -qx /usr/share/lamboot-tools/policy-default.toml <<<"$files"
    grep -qx /usr/share/lamboot-tools/findings/esp.free_space.md <<<"$files"
    ! grep -qx /usr/bin/lamboot-inspect <<<"$files"
    ! grep -qx /usr/bin/lamboot-migrate <<<"$files"
    ! grep -q lamboot-pve <<<"$files"
}

@test "lamboot-tools enables the verdict unit on install and registers the alternative" {
    local ctl="$BATS_TEST_TMPDIR/ctl"
    dpkg-deb -e "$(deb_of "$N" lamboot-tools)" "$ctl"
    grep -q "deb-systemd-helper enable 'lamboot-inspect.service'" "$ctl/postinst"
    grep -q 'lamboot-inspect-alternative register' "$ctl/postinst"
    [ -x "$ctl/postrm" ]
}

@test "the amd64 package carries the x86_64 static binaries" {
    local deb="$(deb_of "$N" lamboot-tools)" b
    [ "$(dpkg-deb -f "$deb" Architecture)" = amd64 ]
    for b in lamboot-capcheck lamboot-reader; do
        dpkg-deb --fsys-tarfile "$deb" | tar -xO "./usr/bin/$b" | file - | grep -qE 'x86-64.*(statically linked|static-pie linked)'
    done
}

@test "the arm64 package carries the aarch64 static binaries and the same files" {
    local deb="$(deb_of "$A" lamboot-tools)" b
    [ "$(dpkg-deb -f "$deb" Architecture)" = arm64 ]
    for b in lamboot-capcheck lamboot-reader; do
        dpkg-deb --fsys-tarfile "$deb" | tar -xO "./usr/bin/$b" | file - | grep -q 'ARM aarch64.*statically linked'
    done
    diff <(files_of "$(deb_of "$N" lamboot-tools)") <(files_of "$deb")
}

@test "lamboot-migrate holds the single-file tool and its page, and replaces the old toolkit's copy" {
    local deb="$(deb_of "$N" lamboot-migrate)"
    [ "$(files_of "$deb" | grep -v '/usr/share/doc/' | grep -v '/$')" = "$(printf '%s\n' /usr/bin/lamboot-migrate /usr/share/man/man1/lamboot-migrate.1.gz)" ]
    dpkg-deb --fsys-tarfile "$deb" | tar -xO ./usr/bin/lamboot-migrate | grep -q 'BEGIN lamboot-toolkit-lib.sh'
    [ "$(dpkg-deb -f "$deb" Architecture)" = all ]
    dpkg-deb -f "$deb" Replaces | grep -q 'lamboot-tools (<< 0.10.0)'
    dpkg-deb -f "$deb" Breaks | grep -q 'lamboot-tools (<< 0.10.0)'
}

@test "lamboot-toolkit-pve holds five tools, units, hookscript, samples and no library" {
    local files t
    files=$(files_of "$(deb_of "$N" lamboot-toolkit-pve)")
    for t in setup fleet migrate monitor ovmf-vars; do
        grep -qx "/usr/bin/lamboot-pve-$t" <<<"$files" || { echo "missing lamboot-pve-$t" >&2; false; }
    done
    grep -qx /usr/lib/systemd/system/lamboot-monitor.service <<<"$files"
    grep -qx /usr/lib/systemd/system/lamboot-monitor.timer <<<"$files"
    grep -qx /usr/lib/systemd/system/lamboot-pve-monitor.service <<<"$files"
    grep -qx /usr/lib/tmpfiles.d/lamboot-toolkit-pve.conf <<<"$files"
    grep -qx /usr/share/lamboot-toolkit-pve/lamboot-hookscript.pl <<<"$files"
    grep -qx /usr/share/doc/lamboot-toolkit-pve/examples/fleet.toml.example <<<"$files"
    grep -qx /etc/logrotate.d/lamboot-toolkit-pve <<<"$files"
    grep -qx /usr/share/man/man1/lamboot-pve-monitor.1.gz <<<"$files"
    grep -qx /usr/share/man/man1/lamboot-pve-ovmf-vars.1.gz <<<"$files"
    ! grep -q '/usr/lib/lamboot-tools' <<<"$files"
}

@test "lamboot-toolkit-pve installs its timer without enabling it, and depends on what a Proxmox node has" {
    local deb="$(deb_of "$N" lamboot-toolkit-pve)" ctl="$BATS_TEST_TMPDIR/ctl"
    dpkg-deb -e "$deb" "$ctl"
    ! grep -qE "deb-systemd-helper enable 'lamboot-monitor.timer'" "$ctl/postinst" \
        || grep -B2 "deb-systemd-helper enable 'lamboot-monitor.timer'" "$ctl/postinst" | grep -q was-enabled
    ! grep -qE "deb-systemd-helper enable 'lamboot-pve-monitor.service'" "$ctl/postinst" \
        || grep -B2 "deb-systemd-helper enable 'lamboot-pve-monitor.service'" "$ctl/postinst" | grep -q was-enabled
    local deps
    deps=$(dpkg-deb -f "$deb" Depends)
    [[ "$deps" == *perl* && "$deps" == *"python3 (>= 3.11)"* && "$deps" == *"lamboot-tools (= "* ]]
    dpkg-deb -f "$deb" Recommends | grep -q bubblewrap
    dpkg-deb -f "$deb" Recommends | grep -q python3-virt-firmware
}

@test "lamboot-tools recommends the packages its tools call" {
    local rec
    rec=$(dpkg-deb -f "$(deb_of "$N" lamboot-tools)" Recommends)
    local p
    for p in lamboot-migrate openssl binutils python3-virt-firmware mokutil sbsigntool bubblewrap parted; do
        [[ "$rec" == *"$p"* ]] || { echo "Recommends lacks $p" >&2; false; }
    done
}

# The packages are Debian packages (distribution "stable", for apt.lamco.ai): judge
# them by Debian's rules wherever the suite runs. Ubuntu's lintian, on the CI
# runner, takes its own vendor profile otherwise and rejects the distribution name.
@test "lintian finds no error or warning in the packages built for either architecture" {
    lbt_need lintian
    local out
    out=$(lintian --no-cfg --profile debian "$N"/*.changes "$A"/*.changes 2>&1 | grep -E '^[EW]:' || true)
    [ -z "$out" ] || { echo "$out" >&2; false; }
}

@test "Debian main's package holds the unit and every library file, and no inspect or vendored binary" {
    local deb files f
    deb=$(ls "$BATS_FILE_TMPDIR"/main/lamboot-tools_*_all.deb | head -1)
    files=$(files_of "$deb")
    grep -qx /usr/lib/systemd/system/lamboot-inspect.service <<<"$files"
    while read -r f; do
        grep -qx "/usr/lib/lamboot-tools/$f" <<<"$files" || { echo "not in the package: $f" >&2; false; }
    done < <(awk '$1 == "ship" { print $2 }' "$LIST")
    ! grep -q 'lamboot-inspect$' <<<"$files"
    ! grep -q 'lamboot_inspect' <<<"$files"
    ! grep -q 'bin/lamboot-capcheck' <<<"$files"
    grep -qx /usr/share/lamboot-tools/policy-default.toml <<<"$files"
    grep -qx /usr/share/lamboot-tools/findings/esp.free_space.md <<<"$files"
    ! grep -q 'lamboot-pve' <<<"$files"
    dpkg-deb -f "$deb" Recommends | grep -q lamboot-capcheck
    dpkg-deb -e "$deb" "$BATS_TEST_TMPDIR/ctl"
    grep -q "deb-systemd-helper enable 'lamboot-inspect.service'" "$BATS_TEST_TMPDIR/ctl/postinst"
}

@test "lintian finds no error or warning in Debian main's package" {
    lbt_need lintian
    local out
    out=$(lintian --no-cfg --profile debian "$BATS_FILE_TMPDIR"/main/*.changes 2>&1 | grep -E '^[EW]:' || true)
    [ -z "$out" ] || { echo "$out" >&2; false; }
}
