#!/usr/bin/env bats
# install-hook reads the package's hook scripts from one directory. make install
# puts them there, the installed tool looks there (the default is set at install
# time like the library path), and a missing directory and a directory others can
# write are two different messages with two different exit codes.

bats_require_minimum_version 1.5.0
load support/helpers

setup() {
    lbt_isolate_env
    PFX="$BATS_TEST_TMPDIR/prefix"; STAGE="$BATS_TEST_TMPDIR/stage"; ROOT="$BATS_TEST_TMPDIR/root"
    # What a build needs, inside the root the hooks are written into.
    mkdir -p "$ROOT/usr/bin" "$ROOT/usr/lib/systemd/boot/efi"
    : > "$ROOT/usr/bin/ukify"; chmod +x "$ROOT/usr/bin/ukify"
    : > "$ROOT/usr/lib/systemd/boot/efi/linuxx64.efi.stub"
    mkdir -p "$PFX" "$STAGE" "$ROOT/etc/kernel"
    MK=(make -C "$LBT_REPO" --no-print-directory ENABLE_UNITS=0 BUILD_DIR="$BATS_TEST_TMPDIR/build")
}

# as_root TOOL ARGS...: the installed tool without its root check (a test isn't root).
as_root() {
    local tool="$1"; shift
    grep -v '^main "\$@"$' "$tool" > "$BATS_TEST_TMPDIR/inst.copy"
    printf '#!/bin/bash\nsource %q\nrequire_root() { :; }\nmain "$@"\n' "$BATS_TEST_TMPDIR/inst.copy" > "$BATS_TEST_TMPDIR/inst-driver"
    chmod +x "$BATS_TEST_TMPDIR/inst-driver"
    "$BATS_TEST_TMPDIR/inst-driver" "$@"
}

@test "make install puts the hook scripts in the data directory, with their execute bits, and not in the examples" {
    run "${MK[@]}" install DESTDIR="$STAGE" PREFIX=/usr
    [ "$status" -eq 0 ]
    H="$STAGE/usr/share/lamboot-tools/kernel-hooks"
    [ -x "$H/debian/postinst.d/zz-lamboot-uki" ]
    [ -x "$H/debian/postrm.d/zz-lamboot-uki" ]
    [ -x "$H/kernel-install/91-lamboot-uki.install" ]
    [ -x "$H/pacman/lamboot-uki-pacman" ]
    [ -f "$H/pacman/zz-lamboot-uki.hook" ]
    [ ! -e "$STAGE/usr/share/doc/lamboot-tools/examples/kernel-hooks" ]
    [ -z "$(find "$H" -perm /022 -o -perm /002)" ] || { find "$H" -perm /022 >&2; false; }
}

@test "uninstall removes them" {
    "${MK[@]}" install DESTDIR="$STAGE" PREFIX=/usr >/dev/null
    run "${MK[@]}" uninstall DESTDIR="$STAGE" PREFIX=/usr
    [ "$status" -eq 0 ]
    [ ! -e "$STAGE/usr/share/lamboot-tools" ]
}

@test "after make install to a prefix, install-hook --dry-run finds the hooks with no option (sourced form)" {
    "${MK[@]}" install PREFIX="$PFX" >/dev/null
    run --separate-stderr as_root "$PFX/bin/lamboot-uki-build" install-hook --family debian --root "$ROOT" --dry-run
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"would write $ROOT/etc/kernel/postinst.d/zz-lamboot-uki from $PFX/share/lamboot-tools/kernel-hooks/debian/postinst.d/zz-lamboot-uki"* ]]
}

@test "the same for the inlined form" {
    "${MK[@]}" install-inlined PREFIX="$PFX" >/dev/null
    run --separate-stderr as_root "$PFX/bin/lamboot-uki-build" install-hook --family kernel-install --root "$ROOT" --dry-run
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"from $PFX/share/lamboot-tools/kernel-hooks/kernel-install/91-lamboot-uki.install"* ]]
}

@test "install-hook writes the hooks of the installed prefix, and the pacman hook's Exec points at the installed script" {
    "${MK[@]}" install PREFIX="$PFX" >/dev/null
    run as_root "$PFX/bin/lamboot-uki-build" install-hook --family pacman --root "$ROOT" --yes
    [ "$status" -eq 0 ]
    grep -qx "Exec = $PFX/share/lamboot-tools/kernel-hooks/pacman/lamboot-uki-pacman" "$ROOT/etc/pacman.d/hooks/zz-lamboot-uki.hook"
    run as_root "$PFX/bin/lamboot-uki-build" install-hook --family pacman --root "$ROOT" --yes
    [ "$status" -eq 0 ]
}

@test "a hook directory that isn't there says the hooks aren't installed (exit 7) and names the place and --hook-dir" {
    "${MK[@]}" install PREFIX="$PFX" >/dev/null
    rm -rf "$PFX/share/lamboot-tools/kernel-hooks"
    run --separate-stderr as_root "$PFX/bin/lamboot-uki-build" install-hook --family debian --root "$ROOT" --dry-run
    [ "$status" -eq 7 ]
    [[ "$stderr" == *"aren't installed"* && "$stderr" == *"$PFX/share/lamboot-tools/kernel-hooks"* && "$stderr" == *"--hook-dir"* ]]
    [[ "$stderr" != *"writable by other users"* ]]
}

@test "a hook directory others can write is refused as unsafe (exit 4) and says so" {
    "${MK[@]}" install PREFIX="$PFX" >/dev/null
    chmod 0777 "$PFX/share/lamboot-tools/kernel-hooks"
    run --separate-stderr as_root "$PFX/bin/lamboot-uki-build" install-hook --family debian --root "$ROOT" --dry-run
    [ "$status" -eq 4 ]
    [[ "$stderr" == *"writable by other users"* ]]
    [[ "$stderr" != *"aren't installed"* ]]
}

@test "a hook directory missing one of the family's scripts is named by that script" {
    "${MK[@]}" install PREFIX="$PFX" >/dev/null
    rm "$PFX/share/lamboot-tools/kernel-hooks/debian/postrm.d/zz-lamboot-uki"
    run --separate-stderr as_root "$PFX/bin/lamboot-uki-build" install-hook --family debian --root "$ROOT" --dry-run
    [ "$status" -ne 0 ]
    [[ "$stderr" == *"postrm.d/zz-lamboot-uki"* ]]
}
