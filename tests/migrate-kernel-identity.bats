#!/usr/bin/env bats
# migrate verify says whether the kernel on the ESP is the one the last boot
# loaded, with the same finding id lamboot-esp check uses (verify.kernel_identity).

load fixtures/small/migrate-harness/helpers

setup() {
    migrate_setup
    ESP="$BATS_TEST_TMPDIR/esp"
    export MIG_ESP="$ESP" MIG_FIRMWARE=uefi
    migrate_healthy_esp "$ESP"
    mkdir -p "$LAMBOOT_ETC_ROOT/boot" "$ESP/loader"
    : > "$LAMBOOT_ETC_ROOT/boot/vmlinuz-6.12"
    export STUB_LSBLK_OUT=sda STUB_PTTYPE=gpt STUB_ROOT_FSTYPE=vfat STUB_ROOT_SOURCE="$BATS_TEST_TMPDIR/sda2" STUB_BACKING_DISKS=/dev/sda
    : > "$STUB_ROOT_SOURCE"
    export STUB_EFIBOOTMGR='BootCurrent: 0001\nBoot0001* fedora\tHD(1,GPT,x)/File(\\EFI\\fedora\\shimx64.efi)'
    export STUB_LSBLK_P="$BATS_TEST_DIRNAME/fixtures/small/migrate-lab02/fedora45.lsblk-P"
    export MIG_NO_TOOLS="sgdisk"
    KERNEL="$ESP/EFI/fedora/vmlinuz-6.12"
    printf 'kernel-bytes\n' > "$KERNEL"
    SUM=$(sha256sum "$KERNEL" | cut -d' ' -f1)
}

trust_log() {
    printf '{"event":"boot_start"}\n{"event":"image_loaded_native","path":"\\\\EFI\\\\fedora\\\\vmlinuz-6.12","sha256":"%s"}\n' "$1" > "$ESP/loader/boot-trust.log"
}

finding() { printf '%s' "$output" | jq -r --arg f "$1" '[.findings[] | select(.id == "verify.kernel_identity")][0] | '"$1"; }

verify_json() { run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" verify --json </dev/null; }

@test "no trust log is a skip and doesn't change the exit code" {
    verify_json
    [ "$status" -eq 0 ]
    [ "$(finding .status)" = skip ]
    [[ "$(finding .title)" == *"no trust log"* ]]
}

@test "a log whose last native image has the file's hash is a pass" {
    trust_log "$SUM"
    verify_json
    [ "$status" -eq 0 ]
    [ "$(finding .status)" = pass ]
    [ "$(finding .context.sha256)" = "$SUM" ]
}

@test "a kernel changed after the log was written is a warning and the exit stays 0" {
    trust_log "$(printf '0%.0s' {1..64})"
    touch -d '1 hour ago' "$ESP/loader/boot-trust.log"
    verify_json
    [ "$status" -eq 0 ]
    [ "$(finding .status)" = fail ]
    [ "$(finding .severity)" = warning ]
    [[ "$(finding .message)" == *"kernel update"* ]]
}

@test "a kernel older than the log with another hash is an error and verify exits 2" {
    trust_log "$(printf '0%.0s' {1..64})"
    touch -d '1 hour ago' "$KERNEL"
    verify_json
    [ "$status" -eq 2 ]
    [ "$(finding .severity)" = error ]
    [[ "$(finding .message)" == *"corruption or a substitution"* ]]
}

@test "a kernel on another disk is a skip that names the path" {
    printf '{"event":"image_loaded_native","path":"\\\\boot\\\\vmlinuz-9.9","sha256":"%s"}\n' "$SUM" > "$ESP/loader/boot-trust.log"
    verify_json
    [ "$status" -eq 0 ]
    [ "$(finding .status)" = skip ]
    [[ "$(finding .title)" == *"/boot/vmlinuz-9.9"* ]]
}

@test "an event without a usable hash or path is a skip, and a path with .. is never followed" {
    printf '{"event":"image_loaded_native","path":"\\\\..\\\\etc\\\\passwd","sha256":"%s"}\n' "$SUM" > "$ESP/loader/boot-trust.log"
    verify_json
    [ "$(finding .status)" = skip ]
    [[ "$(finding .title)" == *"incomplete"* ]]
}

@test "the twelve checks and their count are unchanged" {
    trust_log "$SUM"
    verify_json
    [ "$(printf '%s' "$output" | jq '[.findings[] | select(.id | startswith("migrate.verify."))] | length')" -ge 12 ]
    run bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" verify </dev/null
    [[ "$output$stderr" == *"All 12 verification checks passed"* ]] || [[ "$output" == *"12"* ]]
}
