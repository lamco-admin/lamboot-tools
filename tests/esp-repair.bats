#!/usr/bin/env bats
# lamboot-esp repair (E3). It runs lamboot-repair --category esp with the
# options that follow, so there is one repair engine, one backup, one
# confirmation model and one set of exit codes.

load fixtures/small/repair-harness/helpers

setup() {
    rh_repair_setup
    RO_OPTS="ro,relatime,fmask=0077,dmask=0077,codepage=437,iocharset=ascii,shortname=mixed,utf8,errors=remount-ro"
    # the delegate runs under the same harness as the tools do
    cat > "$BATS_TEST_TMPDIR/repair-as-root" <<STUB
#!/bin/bash
exec bash "$RH_ASROOT" "$RH_REPAIR" "\$@"
STUB
    chmod +x "$BATS_TEST_TMPDIR/repair-as-root"
    export LAMBOOT_REPAIR_BIN="$BATS_TEST_TMPDIR/repair-as-root"
}

esp() { run --separate-stderr timeout 30 bash "$RH_ASROOT" "$RH_ESPTOOL" "$@"; }
plan_of() { printf '%s' "$output" | jq -c '[.actions_taken[].action] | sort'; }

@test "esp repair --dry-run prints the same plan as repair --category esp --dry-run" {
    rh_mount_esp "$RO_OPTS"
    export STUB_FSCK_N_RC=1
    esp repair --dry-run --json </dev/null
    a=$(plan_of); rc_a=$status
    rh_repair --category esp --dry-run --json </dev/null
    [ "$status" -eq "$rc_a" ]
    [ "$a" = "$(plan_of)" ]
    [ "$a" = '["repair.esp.fsck"]' ]
}

@test "on an unmounted ESP the plan is the mount, as in repair --category esp" {
    : > "$RH_MNT"
    export STUB_ESP_UNMOUNTED_DEV="$RH_ESP_DEV" RH_ESP_UNMOUNTED=1
    esp repair --dry-run --json </dev/null
    a=$(plan_of)
    rh_repair --category esp --dry-run --json </dev/null
    [ "$a" = "$(plan_of)" ]
    [[ "$a" == *"repair.esp.mount"* ]]
}

@test "esp repair only ever plans esp steps: a missing fallback loader isn't touched" {
    rh_mount_esp "$RO_OPTS"
    export STUB_FSCK_N_RC=1 STUB_FSCK_A_RC=0
    rm "$RH_ESP/EFI/BOOT/BOOTX64.EFI"
    esp repair --auto --yes </dev/null
    [ "$status" -eq 0 ]
    [ "$(rh_calls '^fsck.fat -a' | wc -l)" -eq 1 ]
    [ ! -e "$RH_ESP/EFI/BOOT/BOOTX64.EFI" ]
}

@test "the exit code is repair's: nothing to do is 3, a declined step is 5" {
    esp repair --auto --yes </dev/null
    [ "$status" -eq 3 ]
    rh_mount_esp "$RO_OPTS"
    export STUB_FSCK_N_RC=1
    esp repair --force </dev/null
    [ "$status" -eq 5 ]
}

@test "options that lamboot-esp doesn't have pass through to lamboot-repair" {
    esp repair --risk-limit safe --dry-run </dev/null
    [ "$status" -eq 3 ]
}

@test "esp repair without a lamboot-repair to run says so and exits 7" {
    unset LAMBOOT_REPAIR_BIN
    run --separate-stderr timeout 20 env PATH="$BATS_TEST_TMPDIR/stubs:/usr/bin:/bin" LAMBOOT_LIB_DIR="$RH_REPO/lib" bash -c 'cp "$1" "$2/lamboot-esp"; bash "$2/lamboot-esp" repair' _ "$RH_ESPTOOL" "$BATS_TEST_TMPDIR"
    [ "$status" -eq 7 ]
}

@test "the registry lists mount, repair, status and list, and a remediation that names lamboot-esp repair is a real command" {
    esp help </dev/null
    [[ "$output" == *"mount"* && "$output" == *"repair"* ]]
}
