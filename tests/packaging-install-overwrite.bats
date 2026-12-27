#!/usr/bin/env bats
# An install over an older one replaces every file, and an install step that
# fails stops the install. Ubuntu 26.04's install is uutils coreutils, which
# can't copy /dev/stdin over an existing file: the old library stayed in place
# and `make install` still ended as a success.

setup() {
    REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
    cp -a "$REPO" "$BATS_TEST_TMPDIR/src"
    SRC="$BATS_TEST_TMPDIR/src" DEST="$BATS_TEST_TMPDIR/dest" STUB="$BATS_TEST_TMPDIR/install"
    REAL="$(command -v install)"
}

# uutils: refuses /dev/stdin when the destination exists.
uutils_like() {
    cat > "$STUB" <<SH
#!/bin/sh
stdin=0 last=
for a in "\$@"; do [ "\$a" = /dev/stdin ] && stdin=1; last=\$a; done
if [ \$stdin = 1 ] && [ -e "\$last" ]; then echo "install: No such file or directory" >&2; exit 1; fi
exec "$REAL" "\$@"
SH
    chmod +x "$STUB"
}

# fails_on NAME: an install that can't write the file NAME.
fails_on() {
    cat > "$STUB" <<SH
#!/bin/sh
last=
for a in "\$@"; do last=\$a; done
case "\$*" in *"$1"*) case "\$1" in -d) ;; *) echo "install: cannot create \$last" >&2; exit 1 ;; esac ;; esac
exec "$REAL" "\$@"
SH
    chmod +x "$STUB"
}

run_make() { run make -s -C "$SRC" "$@" DESTDIR="$DEST" PREFIX=/usr/local ENABLE_UNITS=0 INSTALL_FIRMWARE=0 INSTALL="$STUB"; }

@test "installing over an older install replaces the library files" {
    uutils_like
    mkdir -p "$DEST/usr/local/lib/lamboot-tools"
    for f in lamboot-toolkit-lib.sh lamboot-grub-removal.sh; do echo '# from an older release' > "$DEST/usr/local/lib/lamboot-tools/$f"; done
    run_make install
    [ "$status" -eq 0 ] || { echo "$output" | tail -5 >&2; return 1; }
    ! grep -rl 'from an older release' "$DEST/usr/local/lib/lamboot-tools"
}

@test "installing over an older install replaces the systemd units" {
    uutils_like
    run_make install
    [ "$status" -eq 0 ]
    find "$DEST" -type f \( -name '*.service' -o -name '*.timer' \) ! -path '*/examples/*' > "$BATS_TEST_TMPDIR/units"
    [ -s "$BATS_TEST_TMPDIR/units" ]
    while read -r f; do echo '# from an older release' > "$f"; done < "$BATS_TEST_TMPDIR/units"
    run_make install
    [ "$status" -eq 0 ] || { echo "$output" | tail -5 >&2; return 1; }
    ! grep -rl 'from an older release' "$DEST"
}

@test "nothing pipes into install" {
    ! grep -nE '^[^#]*/dev/stdin' "$REPO/Makefile" "$REPO/scripts/install-pve" | grep -v '@#'
}

@test "the Proxmox install over an older one replaces tools, libraries and units" {
    uutils_like
    run_make install-pve
    [ "$status" -eq 0 ] || { echo "$output" | tail -5 >&2; return 1; }
    find "$DEST" -type f -name 'lamboot*' ! -name '*.1' > "$BATS_TEST_TMPDIR/files"
    [ -s "$BATS_TEST_TMPDIR/files" ]
    while read -r f; do echo '# from an older release' > "$f"; done < "$BATS_TEST_TMPDIR/files"
    run_make install-pve
    [ "$status" -eq 0 ] || { echo "$output" | tail -5 >&2; return 1; }
    ! grep -rl 'from an older release' "$DEST"
}

@test "make install fails when a library file can't be installed" {
    fails_on lamboot-grub-removal.sh
    run_make install
    [ "$status" -ne 0 ]
    [[ "$output" != *"installed /usr/local/lib/lamboot-tools/lamboot-grub-removal.sh"* ]]
}

@test "make install fails when a tool or a man page can't be installed" {
    local f
    for f in lamboot-diagnose lamboot-backup.1; do
        rm -rf "$DEST"; fails_on "$f"
        run_make install
        [ "$status" -ne 0 ] || { echo "$f: the install ended as a success" >&2; return 1; }
    done
}

@test "make install-inlined fails when a tool can't be installed" {
    fails_on lamboot-diagnose
    run_make install-inlined
    [ "$status" -ne 0 ]
}
