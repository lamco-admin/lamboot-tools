#!/usr/bin/env bats
# The finding-id catalog (docs/findings/catalog.json) is read from the code, and
# these tests prove it both ways: every id a tool emits against the fixture trees
# is in the catalog, and every catalog entry points at code that can emit it.
# Nothing here touches the machine the tests run on.

bats_require_minimum_version 1.5.0
load fixtures/small/diagnose-common/harness
load fixtures/small/repair-harness/helpers
load fixtures/small/migrate-harness/helpers
load fixtures/small/backup-harness/helpers

REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
CATALOG="$REPO_ROOT/docs/findings/catalog.json"

load support/dev-only

setup() {
    lbt_need jq
    lbt_need python3
}

# in_catalog ID: 0 when ID is a fixed id of the catalog or matches a family.
in_catalog() {
    local id="$1" re
    jq -e --arg id "$id" 'any(.ids[]; .id == $id)' "$CATALOG" >/dev/null && return 0
    while IFS= read -r re; do
        [[ "$id" =~ ^${re}$ ]] && return 0
    done < <(jq -r '.families[] | .id | gsub("\\."; "\\.") | gsub("[A-Z]+"; "[^ ]+")' "$CATALOG")
    return 1
}

# assert_output_ids_in_catalog: every finding id in $output (an envelope) is known.
assert_output_ids_in_catalog() {
    local id missing=""
    printf '%s' "$output" | jq -e '.findings | length > 0' >/dev/null || { echo "no findings in: ${output:0:300}" >&2; return 1; }
    while IFS= read -r id; do
        in_catalog "$id" || missing+=" $id"
    done < <(printf '%s' "$output" | jq -r '.findings[].id' | sort -u)
    [ -z "$missing" ] || { echo "ids missing from the catalog:$missing" >&2; return 1; }
}

@test "the catalog file equals a fresh run of the scan" {
    lbt_dev_only docs/findings/_source
    run python3 "$REPO_ROOT/scripts/gen-id-catalog.py" --root "$REPO_ROOT" --check "$CATALOG"
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
}

@test "the catalog lists ids and families for every tool that emits findings" {
    local t
    for t in lamboot-diagnose lamboot-doctor lamboot-migrate lamboot-repair lamboot-esp lamboot-backup \
             lamboot-signing-keys lamboot-uki-build lamboot-nvram lamboot-toolkit lamboot-inspect \
             lamboot-pve-setup lamboot-pve-fleet lamboot-pve-migrate; do
        jq -e --arg t "$t" 'any(.ids[]; .tool == $t)' "$CATALOG" >/dev/null || { echo "no id for $t" >&2; return 1; }
    done
    [ "$(jq '.ids | length' "$CATALOG")" -ge 250 ]
}

@test "no id is listed twice" {
    [ -z "$(jq -r '[.ids[].id, .families[].id] | group_by(.) | map(select(length > 1) | .[0]) | .[]' "$CATALOG")" ]
}

@test "every catalog site is a real line that calls an emitter" {
    local f line file n
    while IFS=$'\t' read -r file line; do
        case "$file" in tools/lamboot_inspect/*) continue ;; esac
        f="$REPO_ROOT/$file"
        [ -f "$f" ] || { echo "$file: no such file" >&2; return 1; }
        n=$(wc -l < "$f")
        (( line >= 1 && line <= n )) || { echo "$file:$line: past the end ($n lines)" >&2; return 1; }
        awk -v l="$line" 'NR >= l && NR <= l + 1' "$f" | grep -Eq 'emit_finding|scan_finding|_grub_reader_blscfg_skip|_offline_skip|_requires_root_skip|verify_cannot|migrate_remove_grub_state_finding|_verify_esp_gate|_fallback_refused|_die_with|_emit_bl_if_present|_osb_refuse|_osb_finding|Finding\(|_err\(|_unavailable_findings|_order_failure|btrfs_refused|_candidate_finding|remediation|capcheck\.' \
            || { echo "$file:$line: no emitter call on this line: $(awk -v l="$line" 'NR == l' "$f")" >&2; return 1; }
    done < <(jq -r '[.ids[], .families[]] | .[] | .sites[] | [.file, .line] | @tsv' "$CATALOG" | sort -u)
}

@test "every catalog id's text is in the file its site names (the catalog has no id the code can't emit)" {
    local id file text f
    while IFS=$'\t' read -r id file; do
        case "$file" in tools/lamboot_inspect/*) continue ;; esac
        f="$REPO_ROOT/$file"
        # An id built at run time is checked by its fixed part.
        text="${id%%[A-Z]*}"
        [[ -n "$text" ]] || text="$id"
        if [[ "$id" == *[A-Z]* ]]; then
            text="${id%%[A-Z]*}"
            text="${text%.}"
        fi
        grep -qF -- "$text" "$f" || { echo "$id: '$text' isn't in $file" >&2; return 1; }
    done < <(jq -r '[.ids[], .families[]] | .[] | . as $e | $e.sites[] | [$e.id, .file] | @tsv' "$CATALOG" | sort -u)
}

@test "the scan stops, naming the line, when an emit site has an id it can't resolve" {
    local copy="$BATS_TEST_TMPDIR/tree"
    mkdir -p "$copy/tools" "$copy/lib" "$copy/docs/findings"
    cp "$REPO_ROOT/tools/lamboot-esp" "$copy/tools/"
    cp "$REPO_ROOT/lib/lamboot-capcheck-bridge.sh" "$copy/lib/"
    cp "$REPO_ROOT/lib/lamboot-toolkit-lib.sh" "$copy/lib/"
    mkdir -p "$copy/tools/lamboot_nvram"
    cp "$REPO_ROOT/tools/lamboot_nvram/"*.py "$copy/tools/lamboot_nvram/"
    printf '%s\n' 'emit_finding "$MYSTERY" "x" "info" "pass" "t" "m"' >> "$copy/tools/lamboot-esp"
    run python3 "$REPO_ROOT/scripts/gen-id-catalog.py" --root "$copy"
    [ "$status" -eq 1 ]
    [[ "$output" == *"tools/lamboot-esp:"*"can't resolve"* ]]
}

@test "diagnose: every id from every diagnose fixture is in the catalog" {
    local name
    dc_isolate
    for name in diagnose-arch-101-grub diagnose-arch-392-lamboot-entries diagnose-arch-392-uki \
                diagnose-debian-370-shim-grub diagnose-fedora-140-setupmode diagnose-fedora-201 \
                diagnose-fedora-391-sdboot diagnose-opensuse-130-btrfs diagnose-ubuntu-120; do
        rm -rf "$BATS_TEST_TMPDIR/fx"
        dc_materialize "$name" "$BATS_TEST_TMPDIR/fx"
        dc_host_stubs "$name" "$BATS_TEST_TMPDIR/fx"
        dc_scan_overrides "$BATS_TEST_TMPDIR/fx"
        dc_driver lamboot-diagnose "$DC_OVERRIDES"
        run --separate-stderr lamboot-diagnose-driver --json --esp "$BATS_TEST_TMPDIR/fx/esp"
        [ "$status" -eq 0 ] || [ "$status" -eq 2 ]
        assert_output_ids_in_catalog || { echo "fixture $name" >&2; return 1; }
    done
}

@test "esp: check and inventory ids are in the catalog" {
    local sub
    rh_setup
    rh_esp_installed
    export RH_ESP_DEV="$BATS_TEST_TMPDIR/dev-esp1"
    : > "$RH_ESP_DEV"
    rh_mount_esp "ro,relatime"
    export STUB_FSCK_N_RC=1
    for sub in check inventory clean; do
        run --separate-stderr timeout 20 bash "$RH_ASROOT" "$RH_ESPTOOL" "$sub" --esp "$RH_ESP" --json
        assert_output_ids_in_catalog || { echo "esp $sub" >&2; return 1; }
    done
}

@test "repair: the plan's ids are in the catalog" {
    rh_repair_setup
    cd "$BATS_TEST_TMPDIR"
    rh_repair --plan-only --json
    assert_output_ids_in_catalog
}

@test "migrate: verify and status ids are in the catalog" {
    local sub
    migrate_setup
    export MIG_ESP="$BATS_TEST_TMPDIR/esp" MIG_FIRMWARE=uefi
    migrate_healthy_esp "$MIG_ESP"
    mkdir -p "$LAMBOOT_ETC_ROOT/boot"
    : > "$LAMBOOT_ETC_ROOT/boot/vmlinuz-6.12"
    export STUB_LSBLK_OUT=sda STUB_PTTYPE=gpt STUB_ROOT_FSTYPE=vfat STUB_ROOT_SOURCE=/dev/sda2
    export STUB_EFIBOOTMGR='BootCurrent: 0001\nBoot0001* fedora\tHD(1,GPT,x)/File(\\EFI\\fedora\\shimx64.efi)'
    export STUB_LSBLK_P="$BATS_TEST_DIRNAME/fixtures/small/migrate-lab02/fedora45.lsblk-P"
    for sub in verify status; do
        run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$sub" --json </dev/null
        assert_output_ids_in_catalog || { echo "migrate $sub" >&2; return 1; }
    done
}

@test "backup: list ids are in the catalog" {
    backup_setup
    backup_run list --json
    assert_output_ids_in_catalog
}
