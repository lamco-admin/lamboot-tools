#!/usr/bin/env bats
# Under --json nothing but the JSON document reaches standard output (LABQ-07).
# The real qm prints "update VM 9003: -boot order=scsi0" and "snapshotting ..."
# on stdout; the stub does the same, so a write path that lets it through makes
# the output more than one document.

load support/pve-harness

setup() {
    pve_setup_env
    command -v jq >/dev/null 2>&1 || skip "jq not installed"
    pve_vm 100 "bios: ovmf" "name: web" "efidisk0: local-lvm:vm-100-disk-0,efitype=4m,size=4M"
    pve_vm 9001 "scsihw: virtio-scsi-single" "bios: seabios" "boot: order=scsi0" "name: legacy" "scsi0: nfs:9001/vm-9001-disk-1.raw,size=32G"
}

one_document() { printf '%s' "$1" | jq -e . >/dev/null 2>&1 && [ "$(printf '%s' "$1" | jq -s 'length')" -eq 1 ]; }

@test "setup --json prints one document after the write" {
    as_root "$PVE_SETUP" setup 100 --json --hookscript "$SNIPPETS/lamboot-hookscript.pl"
    [ "$status" -eq 0 ] || { echo "$stderr" >&2; false; }
    pve_writes | grep -q '^qm \[set\] \[100\]'
    one_document "$output" || { echo "$output" >&2; false; }
}

@test "setup --json teardown prints one document after the write" {
    as_root "$PVE_SETUP" setup 100 --json --hookscript "$SNIPPETS/lamboot-hookscript.pl"
    as_root "$PVE_SETUP" teardown 100 --json
    [ "$status" -eq 0 ]
    one_document "$output" || { echo "$output" >&2; false; }
}

@test "fleet setup --json prints one document after the writes" {
    as_root "$PVE_FLEET" setup --vmid 100 --json --hookscript "$SNIPPETS/lamboot-hookscript.pl"
    [ "$status" -eq 0 ]
    one_document "$output" || { echo "$output" >&2; false; }
}

@test "migrate snapshot --json prints one document after the snapshot" {
    as_root "$PVE_MIGRATE" snapshot 9001 --json
    [ "$status" -eq 0 ]
    pve_writes | grep -q '^qm \[snapshot\] \[9001\]'
    one_document "$output" || { echo "$output" >&2; false; }
}

@test "migrate prep-uefi --json prints one document after the snapshot and the set" {
    printf 'Name Type Status\n' > "$PVE_FAKE/storages.txt"
    as_root "$PVE_MIGRATE" prep-uefi 9001 --method C --storage nfs --json
    [ "$status" -eq 0 ]
    pve_writes | grep -q '^qm \[set\] \[9001\]'
    one_document "$output" || { echo "$output" >&2; false; }
}

@test "every place that runs qm for a change sends its standard output to standard error" {
    local t
    for t in "$PVE_SETUP" "$PVE_FLEET" "$PVE_MIGRATE"; do
        [ "$(grep -cE '^    qm "\$verb" "\$vmid" "\$@" 1?>&(2|"\$to")( |$)' "$t")" -ge 1 ] || { echo "$t has a qm change that isn't redirected" >&2; false; }
        [ "$(grep -c '^    qm "$verb" "$vmid" "$@"$' "$t")" -eq 0 ]
    done
    # The power wrapper in migrate is the second place there.
    [ "$(grep -cE '^    qm "\$verb" "\$vmid" "\$@" 1?>&(2|"\$to")( |$)' "$PVE_MIGRATE")" -eq 2 ]
}
