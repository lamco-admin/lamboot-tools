#!/usr/bin/env bats
# A run killed between making the ESP and formatting it: --stage esp formats the
# partition when it is the one that run made and nothing is on it, else refuses.

load fixtures/small/migrate-harness/helpers
load fixtures/small/migrate-method-c/helpers

SG_ESP_TABLE='Disk identifier (GUID): 5B1C2D3E-1111-2222-3333-444455556666\nNumber  Start (sector)    End (sector)  Size       Code  Name\n   1            2048         1128447   550.0 MiB   EF00  EFI System'
MINE=0f0e0d0c-1111-4222-8333-444455556666

setup() {
    mc_setup
    export STUB_SGDISK_OUT="$SG_ESP_TABLE" STUB_PARTS="$ROOTDISK\n${ROOTDISK}1 1"
    export STUB_SIZE_vda=3145728 PARTUUID_OF_ESP="$MINE" ESP_TYPE=""
    mv "$BATS_TEST_TMPDIR/stubs/blkid" "$BATS_TEST_TMPDIR/blkid.real"
    cat > "$BATS_TEST_TMPDIR/stubs/blkid" <<'STUB'
#!/bin/bash
[[ " $* " != *" PARTUUID "* ]] || { printf '%s\n' "$PARTUUID_OF_ESP"; exit 0; }
[[ " $* " != *" TYPE "* || "${!#}" != *vda1 ]] || { printf '%s\n' "$ESP_TYPE"; exit 0; }
exec "$BATS_TEST_TMPDIR/blkid.real" "$@"
STUB
    printf '#!/bin/bash\nprintf "%%s\\n" "wipefs $*" >> "$STUB_LOG"\nprintf "%%s" "${STUB_SIGNATURES:-}"\n' > "$BATS_TEST_TMPDIR/stubs/wipefs"
    chmod +x "$BATS_TEST_TMPDIR/stubs/blkid" "$BATS_TEST_TMPDIR/stubs/wipefs"
    export BATS_TEST_TMPDIR
}
teardown() { chmod -R u+rwx "$BATS_TEST_TMPDIR" 2>/dev/null || true; }

killed_at_phase_5() {
    dir=$(migrate_to_uefi_backup "$ROOTDISK")
    printf 'format 1\nmethod A\nbootloader lamboot\nesp_size_mb 64\ndisk %s\nroot_disk %s\n' "$ROOTDISK" "$ROOTDISK" > "$dir/run-state.txt"
    printf 'done x\n' > "$dir/phase-3.done"; printf 'done x\n' > "$dir/phase-4.done"
    printf 'format 1\npartuuid %s\n' "${1:-$MINE}" > "$dir/esp-created.txt"
}
resume_esp() { export STUB_PTTYPE_vda=gpt; run bash -c 'bash "$1" "$2" to-uefi --stage esp --backup-dir "$3" --yes <&-' _ "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$dir"; }
formatted() { grep -q '^mkfs.vfat .*vda1$' "$STUB_LOG"; }

@test "the ESP this run made and never formatted is formatted" {
    killed_at_phase_5
    resume_esp
    formatted || { echo "$output" >&2; cat "$STUB_LOG" >&2; return 1; }
    [[ "$output" == *"Phase 5: ESP at"* ]]
}

@test "an unformatted ESP that isn't the recorded one is left alone" {
    killed_at_phase_5 99999999-1111-4222-8333-444455556666
    resume_esp
    [ "$status" -ne 0 ]
    ! formatted
    [[ "$output" == *"doesn't record that this conversion made it"* ]] || { echo "$output" >&2; return 1; }
}

@test "without a record an unformatted ESP is left alone" {
    killed_at_phase_5
    rm "$dir/esp-created.txt"
    resume_esp
    [ "$status" -ne 0 ]
    ! formatted
}

@test "a filesystem or a signature on the recorded partition stops the stage" {
    killed_at_phase_5
    export ESP_TYPE=ext4
    resume_esp
    [ "$status" -ne 0 ]
    ! formatted
    [[ "$output" == *"holds ext4, not vfat"* ]] || { echo "$output" >&2; return 1; }
    export ESP_TYPE="" STUB_SIGNATURES="vda1 0x438 ext4"
    resume_esp
    [ "$status" -ne 0 ]
    ! formatted
    [[ "$output" == *"holds signatures"* ]] || { echo "$output" >&2; return 1; }
}

@test "the run records the GUID it gives the partition before sgdisk makes it" {
    export STUB_SGDISK_OUT="" STUB_SGDISK_OUT2="$SG_ESP_TABLE" ESP_TYPE=vfat
    dir="$BATS_TEST_TMPDIR/rec"; mkdir "$dir"
    run bash -c 'source "$1"; OPT_DISK="$2" OPT_BACKUP_DIR="$3" OPT_ESP_SIZE_MB=64 LAMBOOT_DRY_RUN=0; to_uefi_phase_5_create_esp' _ "$MIG_TOOL" "$ROOTDISK" "$dir" </dev/null
    guid=$(awk '$1 == "partuuid" { print $2 }' "$dir/esp-created.txt")
    [[ "$guid" =~ ^[0-9a-f-]{36}$ ]]
    grep -q -- "^sgdisk --new=0:0:+64M .*--partition-guid=0:$guid " "$STUB_LOG" || { echo "$output" >&2; cat "$STUB_LOG" >&2; return 1; }
}

@test "the real sgdisk gives the new partition that GUID" {
    img="$BATS_TEST_TMPDIR/img"; truncate -s 100M "$img"
    real=$(PATH=/usr/sbin:/sbin command -v sgdisk) || skip "no sgdisk"
    "$real" --new=1:0:+8M "$img" >/dev/null
    "$real" --new=0:0:+16M --typecode=0:ef00 --change-name="0:EFI System" --partition-guid=0:$MINE "$img" >/dev/null
    "$real" -i 2 "$img" | grep -qi "unique GUID: $MINE"
}
