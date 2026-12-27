#!/usr/bin/env bats
# lamboot-uki-build CLI + PE-parse tests.

bats_require_minimum_version 1.5.0  # for `run --separate-stderr`

setup() {
    TOOL="$BATS_TEST_DIRNAME/../tools/lamboot-uki-build"
    LIB_DIR="$BATS_TEST_DIRNAME/../lib"
    [ -x "$TOOL" ] || skip "lamboot-uki-build not executable"
    export LAMBOOT_LIB_DIR="$LIB_DIR"
}

require_jq() {
    lbt_need jq
}

require_ukify() {
    lbt_need ukify
}

@test "uki-build --version prints tool + toolkit version" {
    run "$TOOL" --version
    [ "$status" -eq 0 ]
    [[ "$output" == *"lamboot-uki-build"* ]]
    [[ "$output" == *"lamboot-tools"* ]]
}

@test "uki-build help lists all four subcommands" {
    run "$TOOL" help
    [ "$status" -eq 0 ]
    [[ "$output" == *"build"* ]]
    [[ "$output" == *"inspect"* ]]
    [[ "$output" == *"sign"* ]]
    [[ "$output" == *"verify"* ]]
    [[ "$output" == *"[beta]"* ]]
}

@test "uki-build help build shows detail with arguments" {
    run "$TOOL" help build
    [ "$status" -eq 0 ]
    [[ "$output" == *"SYNTAX"* ]]
    [[ "$output" == *"--kernel"* ]]
    [[ "$output" == *"--initrd"* ]]
}

@test "uki-build help sign shows key + cert requirements" {
    run "$TOOL" help sign
    [ "$status" -eq 0 ]
    [[ "$output" == *"--key"* ]]
    [[ "$output" == *"--cert"* ]]
}

@test "uki-build --json-schema returns schema declaration" {
    run "$TOOL" --json-schema
    [ "$status" -eq 0 ]
    [[ "$output" == *"schema"* ]]
}

@test "uki-build with no subcommand errors" {
    run "$TOOL"
    [ "$status" -ne 0 ]
}

@test "uki-build inspect without arg errors" {
    run "$TOOL" inspect
    [ "$status" -ne 0 ]
}

@test "uki-build sign without key errors" {
    TMP="$(mktemp)"
    run "$TOOL" sign "$TMP"
    [ "$status" -ne 0 ]
    [[ "$output" == *"--key"* ]]
    rm -f "$TMP"
}

@test "uki-build verify without cert errors" {
    TMP="$(mktemp)"
    run "$TOOL" verify "$TMP"
    [ "$status" -ne 0 ]
    [[ "$output" == *"--cert"* ]]
    rm -f "$TMP"
}

@test "uki-build build with no kernel uses the running kernel and refuses clearly when it has no image" {
    mkdir -p "$BATS_TEST_TMPDIR/bin" "$BATS_TEST_TMPDIR/emptyroot"
    printf '#!/bin/bash\n[ "$1" = -r ] && echo 9.9.9-lbt && exit 0\nexec /usr/bin/uname "$@"\n' > "$BATS_TEST_TMPDIR/bin/uname"
    chmod +x "$BATS_TEST_TMPDIR/bin/uname"
    PATH="$BATS_TEST_TMPDIR/bin:$PATH" run "$TOOL" build "$BATS_TEST_TMPDIR/nonexistent.efi" --root "$BATS_TEST_TMPDIR/emptyroot"
    [ "$status" -eq 4 ]
    [[ "$output" == *"No kernel image found for kernel 9.9.9-lbt"* ]]
}

@test "uki-build build with missing kernel file errors" {
    run "$TOOL" build /tmp/nope.efi --kernel /tmp/definitely-not-a-kernel-$$
    [ "$status" -ne 0 ]
}

@test "uki-build inspect errors on non-PE file" {
    TMP="$(mktemp)"
    printf 'not a PE file' > "$TMP"
    run "$TOOL" inspect "$TMP"
    [ "$status" -ne 0 ]
    rm -f "$TMP"
}

@test "uki-build inspect errors on empty file" {
    TMP="$(mktemp)"
    run "$TOOL" inspect "$TMP"
    [ "$status" -ne 0 ]
    rm -f "$TMP"
}

@test "uki-build inspect parses installed UEFI binary (if available)" {
    require_jq
    # Find any available PE binary on the system to verify header parsing works
    local pe_file=""
    for candidate in /usr/lib/shim/shimx64.efi.signed /usr/lib/shim/shimx64.efi /boot/efi/EFI/debian/shimx64.efi /boot/efi/EFI/ubuntu/shimx64.efi /boot/efi/EFI/fedora/shimx64.efi /boot/efi/EFI/BOOT/BOOTX64.EFI; do
        if [ -r "$candidate" ]; then
            pe_file="$candidate"
            break
        fi
    done
    [ -n "$pe_file" ] || skip "no readable UEFI binary on this host"

    run "$TOOL" inspect "$pe_file" --json
    # Shown by bats only when the test fails: which file, and what the tool said.
    echo "inspected: $pe_file ($(readlink -f "$pe_file")), status $status"
    echo "$output" | head -c 1500
    [ "$status" -eq 0 ]
    # Expect at least a PE header finding
    echo "$output" | jq -e '.findings[] | select(.id == "ukibuild.inspect.header")' >/dev/null
}

@test "uki-build unknown flag errors" {
    run "$TOOL" --not-a-flag
    [ "$status" -ne 0 ]
}

@test "uki-build unknown subcommand errors" {
    run "$TOOL" bogus-sub
    [ "$status" -ne 0 ]
}

@test "uki-build --backend with unknown value errors during build" {
    run "$TOOL" build /tmp/x.efi --kernel /tmp/nonexistent --backend bogus
    [ "$status" -ne 0 ]
}

@test "uki-build build --dry-run reports planned build" {
    require_jq
    lbt_need python3
    # The objcopy plan needs a stub; the dry run now reads it (the build would).
    python3 "$BATS_TEST_DIRNAME/fixtures/small/make-stub.py" "$BATS_TEST_TMPDIR/stub.efi" --image-base 0x140000000
    head -c 4096 /dev/urandom > "$BATS_TEST_TMPDIR/kernel"
    printf 'ID=x\n' > "$BATS_TEST_TMPDIR/osrel"
    export LAMBOOT_LOCK_FILE="$BATS_TEST_TMPDIR/lock" LAMBOOT_BACKUP_ROOT="$BATS_TEST_TMPDIR/backups"

    run --separate-stderr "$TOOL" build "$BATS_TEST_TMPDIR/test-uki.efi" --kernel "$BATS_TEST_TMPDIR/kernel" \
        --osrel "$BATS_TEST_TMPDIR/osrel" --stub "$BATS_TEST_TMPDIR/stub.efi" --backend objcopy \
        --initrd "$BATS_TEST_TMPDIR/kernel" --uname 6.1.0-t --cmdline "root=UUID=test" --dry-run --json
    [ "$status" -eq 0 ]
    echo "$output" | jq -e '.findings[] | select(.id == "ukibuild.build.dry_run") | .context.sections | length == 5' >/dev/null
    # Should NOT have created the output
    [ ! -e "$BATS_TEST_TMPDIR/test-uki.efi" ]
}

@test "uki-build --no-color yields no ANSI" {
    run "$TOOL" help --no-color
    # shellcheck disable=SC2196
    if printf '%s' "$output" | grep -qE $'\033\\['; then
        return 1
    fi
}

@test "uki-build inspect follows a symlink to the binary" {
    require_jq
    local real=""
    for candidate in /usr/lib/shim/shimx64.efi.signed /usr/lib/shim/shimx64.efi /boot/efi/EFI/BOOT/BOOTX64.EFI; do
        if [ -r "$candidate" ]; then real="$(readlink -f "$candidate")"; break; fi
    done
    [ -n "$real" ] || skip "no readable UEFI binary on this host"
    ln -s "$real" "$BATS_TEST_TMPDIR/link.efi"
    run "$TOOL" inspect "$BATS_TEST_TMPDIR/link.efi" --json
    echo "$output" | head -c 600
    [ "$status" -eq 0 ]
}
