#!/usr/bin/env bats
# lamboot-esp check: verify.kernel_identity (E6). The kernel the last boot
# loaded is the sha256 in the trust log's last image_loaded_native event, and
# the check compares it with the same file on disk. SPEC-LAMBOOT-BOOT-AUDIT-
# AND-HYGIENE section 6.1.

load fixtures/small/repair-harness/helpers

setup() {
    rh_setup
    rh_esp_installed
    rh_mount_esp
    mkdir -p "$RH_ESP/EFI/Linux"
    printf 'KERNEL-BYTES\n' > "$RH_ESP/EFI/Linux/linux.efi"
    SUM=$(sha256sum "$RH_ESP/EFI/Linux/linux.efi" | cut -d' ' -f1)
}

esp() { run --separate-stderr timeout 20 bash "$RH_ASROOT" "$RH_ESPTOOL" "$@"; }
trust_log() {
    printf '{"seq":0,"event":"boot_start","path":"","size":0,"sha256":"","verified_via":"","status":"","note":"version=0.17.1"}\n' > "$RH_ESP/loader/boot-trust.log"
    printf '{"seq":3,"event":"image_loaded_native","path":"\\\\EFI\\\\Linux\\\\linux.efi","size":0,"sha256":"%s","verified_via":"x","status":"SUCCESS"}\n' "$1" >> "$RH_ESP/loader/boot-trust.log"
}
identity() { printf '%s' "$output" | jq -c '.findings[] | select(.id == "verify.kernel_identity") | {severity, status}'; }

@test "the trust log's hash equals the kernel on disk: a pass" {
    trust_log "$SUM"
    esp check --esp "$RH_ESP" --json </dev/null
    [ "$(identity)" = '{"severity":"info","status":"pass"}' ]
}

@test "a hash that differs from a kernel older than the log is an error, and says corruption or substitution" {
    trust_log "$(printf '0%.0s' $(seq 64))"
    touch -d '2020-01-01' "$RH_ESP/EFI/Linux/linux.efi"
    esp check --esp "$RH_ESP" --json </dev/null
    [ "$(identity)" = '{"severity":"error","status":"fail"}' ]
    [ "$status" -ne 0 ]
    printf '%s' "$output" | jq -e '.findings[] | select(.id == "verify.kernel_identity") | .message | test("corruption or a substitution")' >/dev/null
}

@test "a kernel newer than the log may be an update since that boot: a warning" {
    trust_log "$(printf '0%.0s' $(seq 64))"
    touch -d '2020-01-01' "$RH_ESP/loader/boot-trust.log"
    esp check --esp "$RH_ESP" --json </dev/null
    [ "$(identity)" = '{"severity":"warning","status":"fail"}' ]
}

@test "no trust log on the ESP: a skip, not a failure" {
    esp check --esp "$RH_ESP" --json </dev/null
    [ "$(identity)" = '{"severity":"info","status":"skip"}' ]
}

@test "a trust log with no native image event is a skip" {
    printf '{"seq":0,"event":"boot_start","path":"","size":0,"sha256":"","verified_via":"","status":"","note":"x"}\n' > "$RH_ESP/loader/boot-trust.log"
    esp check --esp "$RH_ESP" --json </dev/null
    [ "$(identity)" = '{"severity":"info","status":"skip"}' ]
}

@test "a kernel that isn't on a filesystem the check can read (a layout that keeps it on another disk) is a skip" {
    trust_log "$SUM"
    rm "$RH_ESP/EFI/Linux/linux.efi"
    esp check --esp "$RH_ESP" --json </dev/null
    [ "$(identity)" = '{"severity":"info","status":"skip"}' ]
}

@test "a path that climbs out with .. is not followed" {
    printf '{"seq":3,"event":"image_loaded_native","path":"\\\\..\\\\..\\\\etc\\\\passwd","size":0,"sha256":"%s","verified_via":"x","status":"SUCCESS"}\n' "$SUM" > "$RH_ESP/loader/boot-trust.log"
    esp check --esp "$RH_ESP" --json </dev/null
    [ "$(identity)" = '{"severity":"info","status":"skip"}' ]
}

@test "the last native image is the one compared, not an earlier one" {
    trust_log "$(printf '0%.0s' $(seq 64))"
    printf '{"seq":4,"event":"image_loaded_native","path":"\\\\EFI\\\\Linux\\\\linux.efi","size":0,"sha256":"%s","verified_via":"x","status":"SUCCESS"}\n' "$SUM" >> "$RH_ESP/loader/boot-trust.log"
    esp check --esp "$RH_ESP" --json </dev/null
    [ "$(identity)" = '{"severity":"info","status":"pass"}' ]
}

@test "the check reads the log and the kernel and changes nothing" {
    trust_log "$SUM"
    before=$(rh_tree "$RH_ESP")
    esp check --esp "$RH_ESP" </dev/null
    [ "$before" = "$(rh_tree "$RH_ESP")" ]
}
