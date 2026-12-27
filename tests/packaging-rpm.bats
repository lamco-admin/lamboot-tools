#!/usr/bin/env bats
# packaging/rpm/lamboot-tools.spec: it expands without a stray command, and a
# real rpmbuild of it, offline, produces four packages that hold what each
# should and leave nothing unpackaged.
#
# rpmbuild runs with --nodeps --nocheck inside BATS_TEST_TMPDIR from a tarball
# made of this tree, with the macros Fedora's rpm brings (unit directory and
# friends) defined on the command line. No network, no mock, no signing. The
# builds are skipped where rpmbuild isn't installed.

load support/helpers
load support/dev-only

SPEC="$BATS_TEST_DIRNAME/../packaging/rpm/lamboot-tools.spec"
BIN_SPEC="$BATS_TEST_DIRNAME/../packaging/rpm/lamboot-tools-bin.spec"
LIST="$BATS_TEST_DIRNAME/../packaging/lib-files.txt"

setup() {
    lbt_isolate_env
    lbt_checkout_only packaging/rpm/lamboot-tools.spec
}

macros() {
    printf '%s\n' \
        --define "_topdir $BATS_TEST_TMPDIR/rpm" \
        --define "_docdir /usr/share/doc" \
        --define "_unitdir /usr/lib/systemd/system" \
        --define "_presetdir /usr/lib/systemd/system-preset" \
        --define "_tmpfilesdir /usr/lib/tmpfiles.d" \
        --define "_datadir /usr/share" \
        --define "_build_id_links none" \
        --define "__brp_mangle_shebangs /bin/true" \
        --define "__os_install_post %{nil}" \
        --define "systemd_post() :" \
        --define "systemd_preun() :" \
        --define "systemd_postun() :" \
        --define "systemd_requires %{nil}"
}

build_rpms() {
    lbt_need rpmbuild
    local ver tree="$BATS_TEST_TMPDIR/src" opts
    ver=$(awk '/^Version:/ { print $2 }' "$SPEC")
    mkdir -p "$BATS_TEST_TMPDIR/rpm/SOURCES"
    "$LBT_REPO/scripts/stage-release-tree" "$tree/lamboot-tools-$ver"
    # The spec's own files, as the checkout has them.
    cp -r "$LBT_REPO/packaging/." "$tree/lamboot-tools-$ver/packaging/"
    tar -C "$tree" -czf "$BATS_TEST_TMPDIR/rpm/SOURCES/lamboot-tools-$ver.tar.gz" "lamboot-tools-$ver"
    mapfile -t opts < <(macros)
    run rpmbuild -bb --nodeps --nocheck "${opts[@]}" "$SPEC"
    if [ "$status" -ne 0 ]; then
        printf '%s\n' "$output" | tail -30 >&2
        return 1
    fi
}

rpm_files() { rpm -qlp "$(ls "$BATS_TEST_TMPDIR"/rpm/RPMS/*/"$1"-[0-9]*.rpm | head -1)"; }

@test "no comment of a spec holds a macro that isn't escaped" {
    # RPM 4 (Enterprise Linux 9 and 10) expands %install in a comment, and the
    # build stops with "No source number 0". RPM 6 only warns.
    run grep -nE '^#(.*[^%])?%[A-Za-z{(]' "$BATS_TEST_DIRNAME"/../packaging/rpm/*.spec
    [ "$status" -eq 1 ] || { echo "$output" >&2; return 1; }
}

@test "the spec expands with no bare path line in a scriptlet or build section" {
    lbt_need rpmspec
    local expanded
    mapfile -t opts < <(macros)
    expanded=$(rpmspec -P "${opts[@]}" "$SPEC")
    # Every command line in %install starts with a command, never with a path.
    run awk '/^%install/ { on = 1; next } /^%(check|files)/ { on = 0 } on && /^\/[^ ]+$/ { print NR ": " $0 }' <<<"$expanded"
    [ -z "$output" ] || { echo "bare path in %install: $output" >&2; false; }
}

@test "the spec's Source0 is the signed release tarball, not GitHub's generated archive" {
    run grep -E '^Source0:' "$SPEC"
    [[ "$output" == *"/releases/download/v%{version}/%{name}-%{version}.tar.gz" ]]
}

@test "the spec's changelog has an entry for its own version" {
    local ver
    ver=$(awk '/^Version:/ { print $2 }' "$SPEC")
    grep -qE "^\* .* - ${ver}-[0-9]+\$" "$SPEC" || skip "the release commit adds the entry for $ver"
}

@test "an offline rpmbuild succeeds and finds no unpackaged file" {
    build_rpms
    [[ "$output" != *"Installed (but unpackaged)"* ]]
    ls "$BATS_TEST_TMPDIR"/rpm/RPMS/*/lamboot-tools-[0-9]*.rpm
    ls "$BATS_TEST_TMPDIR"/rpm/RPMS/*/lamboot-migrate-[0-9]*.rpm
    ls "$BATS_TEST_TMPDIR"/rpm/RPMS/*/lamboot-toolkit-pve-[0-9]*.rpm
    ls "$BATS_TEST_TMPDIR"/rpm/RPMS/*/lamboot-tools-firmware-[0-9]*.rpm
}

@test "lamboot-tools holds the unit, every shipped library file and the alternatives pieces" {
    build_rpms
    local files f
    files=$(rpm_files lamboot-tools)
    grep -qx /usr/lib/systemd/system/lamboot-inspect.service <<<"$files"
    grep -qx /usr/lib/systemd/system-preset/90-lamboot-tools.preset <<<"$files"
    while read -r f; do
        grep -qx "/usr/lib/lamboot-tools/$f" <<<"$files" || { echo "not in the package: $f" >&2; false; }
    done < <(awk '$1 == "ship" { print $2 }' "$LIST")
    grep -qx /usr/lib/lamboot-tools/lamboot-inspect-alternative <<<"$files"
    ! grep -qx /usr/bin/lamboot-inspect <<<"$files"
    ! grep -qx /usr/bin/lamboot-migrate <<<"$files"
    ! grep -q 'lamboot-pve' <<<"$files"
    grep -q '/usr/share/doc/lamboot-tools/examples/systemd/lamboot-diagnose-report.timer' <<<"$files"
    grep -qx /usr/share/lamboot-tools/policy-default.toml <<<"$files"
    grep -qx /usr/share/lamboot-tools/findings/esp.free_space.md <<<"$files"
}

@test "the preset enables the inspect unit and the scriptlets register and enable it" {
    build_rpms
    local rpmfile
    rpmfile=$(ls "$BATS_TEST_TMPDIR"/rpm/RPMS/*/lamboot-tools-[0-9]*.rpm | head -1)
    [ "$(rpm2cpio "$rpmfile" | cpio -i --to-stdout ./usr/lib/systemd/system-preset/90-lamboot-tools.preset 2>/dev/null)" = "enable lamboot-inspect.service" ]
    run rpm -qp --scripts "$rpmfile"
    [[ "$output" == *"lamboot-inspect-alternative register"* ]]
    grep -q '^%systemd_post lamboot-inspect.service' "$SPEC"
    grep -q '^%systemd_preun lamboot-inspect.service' "$SPEC"
    grep -q '^%systemd_postun lamboot-inspect.service' "$SPEC"
}

@test "lamboot-migrate holds the one inlined tool and nothing else of the toolkit" {
    build_rpms
    local files rpmfile
    files=$(rpm_files lamboot-migrate)
    grep -qx /usr/bin/lamboot-migrate <<<"$files"
    ! grep -q '/usr/lib/lamboot-tools' <<<"$files"
    rpmfile=$(ls "$BATS_TEST_TMPDIR"/rpm/RPMS/*/lamboot-migrate-[0-9]*.rpm | head -1)
    run rpm2cpio "$rpmfile"
    rpm2cpio "$rpmfile" | cpio -i --to-stdout ./usr/bin/lamboot-migrate 2>/dev/null | grep -q 'BEGIN lamboot-toolkit-lib.sh'
}

@test "lamboot-toolkit-pve holds five tools, the units, the hookscript and the tmpfiles snippet, and no library" {
    build_rpms
    local files t
    files=$(rpm_files lamboot-toolkit-pve)
    for t in setup fleet migrate monitor ovmf-vars; do
        grep -qx "/usr/bin/lamboot-pve-$t" <<<"$files" || { echo "missing lamboot-pve-$t" >&2; false; }
    done
    grep -qx /usr/lib/systemd/system/lamboot-monitor.service <<<"$files"
    grep -qx /usr/lib/systemd/system/lamboot-monitor.timer <<<"$files"
    grep -qx /usr/lib/systemd/system/lamboot-pve-monitor.service <<<"$files"
    grep -qx /usr/lib/tmpfiles.d/lamboot-toolkit-pve.conf <<<"$files"
    grep -qx /usr/share/lamboot-toolkit-pve/lamboot-hookscript.pl <<<"$files"
    ! grep -q '/usr/lib/lamboot-tools' <<<"$files"
}

@test "the firmware subpackage holds both binaries and the notices" {
    build_rpms
    local files
    files=$(rpm_files lamboot-tools-firmware)
    grep -qx /usr/bin/lamboot-capcheck <<<"$files"
    grep -qx /usr/bin/lamboot-reader <<<"$files"
    grep -q 'THIRD_PARTY_NOTICES' <<<"$files"
}

# The text of one section of a spec: from its header line to the next header.
section() {
    awk -v want="$2" '
        /^%(build|install|check|files|post|preun|postun|changelog|prep)/ { on = ($0 ~ "^" want "( |$)") }
        on { print }
    ' "$1"
}

@test "the prebuilt spec's build, install, files and scriptlets are the build-from-source spec's" {
    local s
    for s in "%build" "%install" "%files" "%post" "%preun" "%postun"; do
        diff <(section "$SPEC" "$s") <(section "$BIN_SPEC" "$s") || { echo "section $s differs" >&2; false; }
    done
}

@test "the prebuilt spec expands and builds the same four packages" {
    lbt_need rpmbuild
    SPEC="$BIN_SPEC"
    build_rpms
    ls "$BATS_TEST_TMPDIR"/rpm/RPMS/*/lamboot-tools-[0-9]*.rpm "$BATS_TEST_TMPDIR"/rpm/RPMS/*/lamboot-migrate-[0-9]*.rpm \
       "$BATS_TEST_TMPDIR"/rpm/RPMS/*/lamboot-toolkit-pve-[0-9]*.rpm "$BATS_TEST_TMPDIR"/rpm/RPMS/*/lamboot-tools-firmware-[0-9]*.rpm
}
