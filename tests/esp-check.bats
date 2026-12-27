#!/usr/bin/env bats
# lamboot-esp check: the filesystem check (T1-04, esp half) and the manifest
# version (T5-15).

load fixtures/small/repair-harness/helpers

setup() {
    rh_setup
    rh_esp_installed
    export RH_ESP_DEV="$BATS_TEST_TMPDIR/dev-esp1"
    : > "$RH_ESP_DEV"
}

esp() { run --separate-stderr timeout 20 bash "$RH_ASROOT" "$RH_ESPTOOL" "$@"; }

@test "check on a read-write mounted ESP doesn't run fsck.fat and doesn't call a healthy ESP damaged" {
    rh_mount_esp "rw,relatime,fmask=0077"
    export STUB_FSCK_N_RC=1
    esp check --esp "$RH_ESP" --json
    [ -z "$(rh_calls '^fsck.fat')" ]
    printf '%s' "$output" | jq -e '[.findings[] | select(.id == "esp.filesystem.integrity") | select(.status == "skip")] | length == 1' >/dev/null
    printf '%s' "$output" | jq -e '[.findings[] | select(.message | test("has issues"))] | length == 0' >/dev/null
}

@test "check on a read-only mounted ESP runs fsck.fat -n, and a real problem is a warning that points at lamboot-esp repair" {
    rh_mount_esp "ro,relatime"
    export STUB_FSCK_N_RC=1
    esp check --esp "$RH_ESP" --json
    [ "$(rh_calls '^fsck.fat -n' | wc -l)" -eq 1 ]
    printf '%s' "$output" | jq -e '[.findings[] | select(.id == "esp.filesystem.integrity" and .severity == "warning")] | length == 1' >/dev/null
    printf '%s' "$output" | jq -e '[.findings[] | select(.id == "esp.filesystem.integrity") | .remediation.command] | .[0] | test("lamboot-esp repair")' >/dev/null
    ! printf '%s' "$output" | jq -r '.findings[].remediation.command' | grep -q 'umount'
}

@test "check on a clean read-only ESP says clean" {
    rh_mount_esp "ro,relatime"
    export STUB_FSCK_N_RC=0
    esp check --esp "$RH_ESP" --json
    printf '%s' "$output" | jq -e '[.findings[] | select(.id == "esp.filesystem.integrity" and .status == "pass")] | length == 1' >/dev/null
}

@test "a device the user can't read is a skip that says it needs root, not a false warning" {
    rh_mount_esp "ro,relatime"
    chmod 000 "$RH_ESP_DEV"
    export STUB_FSCK_N_RC=1
    esp check --esp "$RH_ESP" --json
    chmod 600 "$RH_ESP_DEV"
    [ -z "$(rh_calls '^fsck.fat')" ]
    printf '%s' "$output" | jq -e '[.findings[] | select(.id == "esp.filesystem.integrity") | .title] | .[0] | test("requires root")' >/dev/null
}

@test "an --esp path with a quote in it keeps the envelope valid" {
    d="$BATS_TEST_TMPDIR/we\"ird esp"
    mkdir -p "$d"
    esp check --esp "$d" --json
    printf '%s' "$output" | jq -e '.schema_version' >/dev/null
}

@test "deploy writes the version from .version, then lamboot-version, then unknown" {
    rh_dist "$BATS_TEST_TMPDIR/dist"
    printf '0.17.1\n' > "$BATS_TEST_TMPDIR/dist/EFI/LamBoot/.version"
    printf 'old-name\n' > "$BATS_TEST_TMPDIR/dist/EFI/LamBoot/lamboot-version"
    esp deploy --esp "$RH_ESP" --src "$BATS_TEST_TMPDIR/dist" --yes
    [ "$status" -eq 0 ]
    grep -q '^# Version: 0.17.1$' "$RH_ESP/EFI/LamBoot/.install-manifest"
    rm "$BATS_TEST_TMPDIR/dist/EFI/LamBoot/.version"
    esp deploy --esp "$RH_ESP" --src "$BATS_TEST_TMPDIR/dist" --yes
    grep -q '^# Version: old-name$' "$RH_ESP/EFI/LamBoot/.install-manifest"
    rm "$BATS_TEST_TMPDIR/dist/EFI/LamBoot/lamboot-version"
    esp deploy --esp "$RH_ESP" --src "$BATS_TEST_TMPDIR/dist" --yes
    grep -q '^# Version: unknown$' "$RH_ESP/EFI/LamBoot/.install-manifest"
}
