#!/usr/bin/env bats
# The library ship rule: packaging/lib-files.txt names every file in lib/ as
# "ship" or "noship", and the Makefile installs exactly the "ship" ones.
#
# Nothing here installs onto the machine: installs go to DESTDIR under
# BATS_TEST_TMPDIR.

load support/helpers

LIST="$BATS_TEST_DIRNAME/../packaging/lib-files.txt"

setup() {
    lbt_isolate_env
    STAGE="$BATS_TEST_TMPDIR/stage"
    mkdir -p "$STAGE"
}

listed() { awk '$1 == "ship" || $1 == "noship" { print $2 }' "$LIST" | sort; }
shipped() { awk '$1 == "ship" { print $2 }' "$LIST" | sort; }
in_lib() { (cd "$LBT_REPO/lib" && find . -maxdepth 1 -type f -printf '%f\n' | sort); }

@test "every file in lib/ is in the ship list or the noship list" {
    run comm -13 <(listed) <(in_lib)
    [ "$status" -eq 0 ]
    [ -z "$output" ] || { echo "not in packaging/lib-files.txt: $output" >&2; false; }
}

@test "every name in the list exists in lib/" {
    run comm -23 <(listed) <(in_lib)
    [ "$status" -eq 0 ]
    [ -z "$output" ] || { echo "listed but missing from lib/: $output" >&2; false; }
}

@test "no file is listed twice" {
    run bash -c "awk '\$1 == \"ship\" || \$1 == \"noship\" { print \$2 }' '$LIST' | sort | uniq -d"
    [ -z "$output" ]
}

@test "a noship line carries a reason" {
    run awk '$1 == "noship" && NF < 3 { print $2 }' "$LIST"
    [ -z "$output" ]
}

@test "a new file in lib/ that is in neither list fails the check" {
    cp -r "$LBT_REPO/lib" "$BATS_TEST_TMPDIR/lib-copy"
    : > "$BATS_TEST_TMPDIR/lib-copy/lamboot-new-engine.sh"
    run comm -13 <(listed) <(cd "$BATS_TEST_TMPDIR/lib-copy" && find . -maxdepth 1 -type f -printf '%f\n' | sort)
    [ "$output" = "lamboot-new-engine.sh" ]
}

@test "make install puts every ship file in the library directory and no noship file" {
    run make -C "$LBT_REPO" install DESTDIR="$STAGE" PREFIX=/usr ENABLE_UNITS=0 INSTALL_FIRMWARE=0 BUILD_DIR="$BATS_TEST_TMPDIR/build"
    [ "$status" -eq 0 ]
    local dir="$STAGE/usr/lib/lamboot-tools" f
    while read -r f; do
        [ -f "$dir/$f" ] || { echo "missing from the install: $f" >&2; false; }
    done < <(shipped)
    run comm -13 <(shipped) <(awk '$1 == "noship" { print $2 }' "$LIST" | sort)
    while read -r f; do
        [ ! -e "$dir/$f" ] || { echo "noship file installed: $f" >&2; false; }
    done < <(awk '$1 == "noship" { print $2 }' "$LIST")
}

@test "a library file added to the list is installed with no Makefile edit" {
    local copy="$BATS_TEST_TMPDIR/tree"
    mkdir -p "$copy"
    # A plain copy: this test also runs from the release tarball, which has no
    # publish/.
    cp -r "$LBT_REPO"/{Makefile,policy-default.toml,lib,tools,man,packaging,scripts,systemd,contrib,vendor,pve} "$copy/" 2>/dev/null || true
    mkdir -p "$copy/docs"
    cp -r "$LBT_REPO/docs/findings" "$copy/docs/"
    printf '#!/bin/bash\n: engine\n' > "$copy/lib/lamboot-new-engine.sh"
    printf 'ship    lamboot-new-engine.sh\n' >> "$copy/packaging/lib-files.txt"
    run make -C "$copy" install DESTDIR="$STAGE" PREFIX=/usr ENABLE_UNITS=0 INSTALL_FIRMWARE=0 BUILD_DIR="$BATS_TEST_TMPDIR/build"
    [ "$status" -eq 0 ]
    [ -f "$STAGE/usr/lib/lamboot-tools/lamboot-new-engine.sh" ]
    [ "$(stat -c %a "$STAGE/usr/lib/lamboot-tools/lamboot-new-engine.sh")" = 644 ]
}

@test "the Python helper in lib/ installs executable and the shell libraries do not" {
    run make -C "$LBT_REPO" install DESTDIR="$STAGE" PREFIX=/usr ENABLE_UNITS=0 INSTALL_FIRMWARE=0 BUILD_DIR="$BATS_TEST_TMPDIR/build"
    [ "$status" -eq 0 ]
    [ "$(stat -c %a "$STAGE/usr/lib/lamboot-tools/_nvram_set_first_boot.py")" = 755 ]
    [ "$(stat -c %a "$STAGE/usr/lib/lamboot-tools/lamboot-varstore.sh")" = 644 ]
}
