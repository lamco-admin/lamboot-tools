#!/usr/bin/env bats
# Method C, the host half (decision row 18; item 4.1 (d) and (e) of the intent
# pass). prep-uefi hot-adds the carrier disk in the first free slot and leaves
# firmware alone, so a guest whose root disk is MBR-only still boots under
# BIOS until the guest tool has run. finalize-uefi, on a stopped VM, sets
# bios=ovmf, an efidisk0 (4m, no pre-enrolled keys) and a boot order that
# starts with the carrier, and leaves the machine type alone unless asked.
# The operator starts the VM: nothing here issues a power verb.

load support/pve-harness

setup() {
    pve_setup_env
    lbt_need jq
    pve_vm_bios 9001 legacy "" "local-lvm:vm-9001-disk-0,size=32G"
    printf 'Name Type Status Total Used Available %%\nlocal-lvm lvmthin active 100000000 1000 99999000 1.0%%\nlocal dir active 100000000 1000 99999000 1.0%%\n' > "$PVE_FAKE/storages.txt"
}

state_file() { printf '%s/9001.json' "$PVE_TEST_MSTATE"; }

@test "prep-uefi --method C doesn't set bios, the machine type or an efidisk" {
    as_root "$PVE_MIGRATE" prep-uefi 9001 --method C --storage local-lvm --json
    [ "$status" -eq 0 ]
    pve_writes | grep -q 'qm \[set\] \[9001\] \[--scsi7\] \[local-lvm:1\]'
    ! pve_writes | grep -qE -- '--bios|--machine|--efidisk0|--boot'
    ! grep -q '^bios:' "$PVE_FAKE/vms/9001.cfg"
    ! grep -q '^machine:' "$PVE_FAKE/vms/9001.cfg"
    [ "$(grep '^scsi7:' "$PVE_FAKE/vms/9001.cfg" | cut -d: -f1)" = scsi7 ]
}

@test "prep-uefi --method C takes a snapshot first, then one qm set" {
    as_root "$PVE_MIGRATE" prep-uefi 9001 --method C --storage local-lvm
    [ "$status" -eq 0 ]
    [ "$(pve_writes | head -1)" = "qm [snapshot] [9001] [pre_uefi_migration] [--description] [Before BIOS->UEFI lamboot-migrate]" ]
    [ "$(pve_writes | grep -c '\[set\]')" -eq 1 ]
}

@test "prep-uefi --method C works on a running guest: hot-add, no refusal, no power verb" {
    pve_running 9001
    as_root "$PVE_MIGRATE" prep-uefi 9001 --method C --storage local-lvm
    [ "$status" -eq 0 ]
    grep -q '^scsi7:' "$PVE_FAKE/vms/9001.cfg"
    [ ! -e "$PVE_FAKE/power_called" ]
}

@test "prep-uefi --method B still needs a stopped VM" {
    pve_running 9001
    as_root "$PVE_MIGRATE" prep-uefi 9001 --method B --iso local:iso/live.iso --storage local-lvm
    [ "$status" -eq 4 ]
    [ -z "$(pve_writes)" ]
}

@test "the carrier takes the highest free slot the firmware reads, scsi7 down" {
    printf 'scsi7: local-lvm:vm-9001-disk-5,size=1G\nscsi6: local-lvm:vm-9001-disk-6,size=1G\n' >> "$PVE_FAKE/vms/9001.cfg"
    as_root "$PVE_MIGRATE" prep-uefi 9001 --method C --storage local-lvm --no-snapshot
    pve_writes | grep -q '\[--scsi5\]'
    [ "$(grep -c '^scsi7:' "$PVE_FAKE/vms/9001.cfg")" -eq 1 ]
}

@test "prep-uefi --method C records the carrier, the root disk and the storage in a state file only root can write" {
    as_root "$PVE_MIGRATE" prep-uefi 9001 --method C --storage local-lvm --esp-size 600
    [ "$(jq -r .vmid "$(state_file)")" = 9001 ]
    [ "$(jq -r .method "$(state_file)")" = C ]
    [ "$(jq -r .carrier "$(state_file)")" = scsi7 ]
    [ "$(jq -r .root "$(state_file)")" = scsi0 ]
    [ "$(jq -r .storage "$(state_file)")" = local-lvm ]
    [ "$(stat -c %a "$(state_file)")" = 600 ]
}

@test "prep-uefi --method C --dry-run changes nothing and writes no state" {
    as_root "$PVE_MIGRATE" prep-uefi 9001 --method C --storage local-lvm --dry-run
    [ "$status" -eq 0 ]
    [ ! -e "$(state_file)" ]
    [ "$(cat "$PVE_FAKE/vms/9001.cfg" | md5sum)" = "$(cat "$PVE_TEST_CONF/9001.conf" | md5sum)" ]
}

@test "the instructions name the guest tool's flag for the carrier" {
    as_root "$PVE_MIGRATE" prep-uefi 9001 --method C --storage local-lvm
    [[ "$output$stderr" == *"lamboot-migrate to-uefi --method C --esp-disk /dev/disk/by-id/scsi-0QEMU_QEMU_HARDDISK_drive-scsi7"* ]]
}

# ── finalize-uefi, Method C ─────────────────────────────────────────────────

prepped() {
    as_root "$PVE_MIGRATE" prep-uefi 9001 --method C --storage local-lvm --json
    [ "$status" -eq 0 ]
}

@test "finalize-uefi (Method C) sets bios, an efidisk and the boot order, and nothing else" {
    prepped
    : > "$PVE_FAKE/calls.log"
    as_root "$PVE_MIGRATE" finalize-uefi 9001 --seed-fallback never --json
    [ "$status" -eq 0 ]
    [ "$(pve_writes | wc -l)" -eq 1 ]
    pve_writes | grep -q 'qm \[set\] \[9001\] \[--bios\] \[ovmf\] \[--efidisk0\] \[local-lvm:1,efitype=4m,pre-enrolled-keys=0\] \[--boot\] \[order=scsi7;scsi0\]'
    ! pve_writes | grep -q -- '--machine'
    [ "$(printf '%s' "$output" | jq -r '.findings[] | select(.id == "pve_migrate.finalize.done") | .context.boot_order')" = "scsi7;scsi0" ]
}

@test "the machine type changes only when --machine q35 is given" {
    prepped
    as_root "$PVE_MIGRATE" finalize-uefi 9001 --seed-fallback never --machine q35
    [ "$status" -eq 0 ]
    pve_writes | grep -q -- '\[--machine\] \[q35\]'
}

@test "--machine takes q35 or i440fx and nothing else" {
    prepped
    as_root "$PVE_MIGRATE" finalize-uefi 9001 --machine pc-i440fx-9.0'; rm' 
    [ "$status" -eq 1 ]
}

@test "finalize-uefi (Method C) refuses a running VM, which the tool never stops" {
    prepped
    pve_running 9001
    as_root "$PVE_MIGRATE" finalize-uefi 9001 --seed-fallback never
    [ "$status" -eq 4 ]
    [ -z "$(pve_writes | grep -v snapshot | grep '\[set\]' | grep -- '--bios')" ]
    [ ! -e "$PVE_FAKE/power_called" ]
}

@test "an existing efidisk0 is kept, not replaced" {
    prepped
    printf 'efidisk0: local-lvm:9001/vm-9001-disk-3.raw,efitype=4m,size=528K\n' >> "$PVE_FAKE/vms/9001.cfg"
    as_root "$PVE_MIGRATE" finalize-uefi 9001 --seed-fallback never
    ! pve_writes | grep -q -- '--efidisk0'
}

@test "finalize-uefi (Method C) says the operator starts the VM, and names the command" {
    prepped
    as_root "$PVE_MIGRATE" finalize-uefi 9001 --seed-fallback never
    [[ "$output$stderr" == *"qm start 9001"* ]]
    [ ! -e "$PVE_FAKE/power_called" ]
}

@test "finalize-uefi with --method C and no state file needs --carrier" {
    as_root "$PVE_MIGRATE" finalize-uefi 9001 --method C --seed-fallback never
    [ "$status" -ne 0 ]
    [ -z "$(pve_writes)" ]
    as_root "$PVE_MIGRATE" finalize-uefi 9001 --method C --carrier scsi7 --seed-fallback never
    [ "$status" -ne 0 ] # scsi7 isn't on the VM
    printf 'scsi7: local-lvm:9001/vm-9001-disk-5.raw,size=1G\n' >> "$PVE_FAKE/vms/9001.cfg"
    as_root "$PVE_MIGRATE" finalize-uefi 9001 --method C --carrier scsi7 --seed-fallback never
    [ "$status" -eq 0 ]
}

@test "a state file that belongs to another VM is refused" {
    pve_vm_bios 9002 other "" "local-lvm:vm-9002-disk-0,size=32G"
    as_root "$PVE_MIGRATE" prep-uefi 9002 --method C --storage local-lvm
    cp "$PVE_TEST_MSTATE/9002.json" "$PVE_TEST_MSTATE/9001.json"
    as_root "$PVE_MIGRATE" finalize-uefi 9001 --seed-fallback never
    [ "$status" -eq 7 ]
    [[ "$output$stderr" == *"belongs to VM 9002"* ]]
    ! pve_writes | grep -q -- '--bios'
}

@test "a state file other users can write is refused" {
    prepped
    chmod 666 "$(state_file)"
    as_root "$PVE_MIGRATE" finalize-uefi 9001 --seed-fallback never
    [ "$status" -eq 7 ]
}

@test "finalize-uefi on a Method B VM is what it was: no state, no firmware flip" {
    pve_vm 9003 "scsihw: virtio-scsi-single" "bios: ovmf" "boot: order=ide2;scsi0" "ide2: local:iso/live.iso,media=cdrom,size=1G" "name: b" "scsi0: local-lvm:vm-9003-disk-0,size=32G" "efidisk0: local-lvm:9003/vm-9003-disk-1.raw,efitype=4m,size=528K"
    as_root "$PVE_MIGRATE" finalize-uefi 9003 --seed-fallback never
    [ "$status" -eq 0 ]
    ! pve_writes | grep -q -- '--bios'
    pve_writes | grep -q -- '--ide2'
}

@test "Method C never issues a power verb in any of its steps" {
    as_root "$PVE_MIGRATE" prep-uefi 9001 --method C --storage local-lvm
    as_root "$PVE_MIGRATE" finalize-uefi 9001 --seed-fallback never
    [ ! -e "$PVE_FAKE/power_called" ]
    ! grep -qE '^qm \[(start|stop|shutdown|reset|reboot)\]' "$PVE_FAKE/calls.log"
}

# Booted on a Proxmox VE 9.3.1 node: the firmware reads scsi0 to scsi7 behind
# virtio-scsi and pvscsi, and nothing behind lsi or megasas.
@test "a VM the firmware couldn't boot is refused before anything changes: controller, boot disk, no free slot" {
    local why
    for why in lsi high full; do
        pve_vm_bios 9001 legacy "" "local-lvm:vm-9001-disk-0,size=32G"
        case "$why" in
            lsi) sed -i '/^scsihw:/d' "$PVE_FAKE/vms/9001.cfg"; want="controller lsi" ;;
            high) sed -i 's/^scsi0:/scsi8:/; s/order=scsi0/order=scsi8/' "$PVE_FAKE/vms/9001.cfg"; want="boot disk is scsi8" ;;
            full) for i in 1 2 3 4 5 6 7; do printf 'scsi%d: local-lvm:vm-9001-disk-%d,size=1G\n' "$i" "$i"; done >> "$PVE_FAKE/vms/9001.cfg"; want="all in use" ;;
        esac
        for args in "preflight 9001" "prep-uefi 9001 --method C" "run 9001 --yes" "run 9001 --dry-run"; do
            as_root "$PVE_MIGRATE" $args
            [ "$status" -eq 4 ] || { echo "$why $args: $status $output $stderr" >&2; return 1; }
            [[ "$output$stderr" == *"$want"* ]] || { echo "$why $args: $output $stderr" >&2; return 1; }
        done
        [ -z "$(pve_writes | grep -v DRY)" ]
        as_root "$PVE_REPO/pve/tools/lamboot-pve-fleet" audit --json --vmid 9001
        [[ "$(printf '%s' "$output" | jq -r '.vms[0].reason')" == *"$want"* ]]
    done
}

@test "finalize-uefi moves the ESP disk a run had put where the firmware doesn't look" {
    as_root "$PVE_MIGRATE" prep-uefi 9001 --method C --storage local-lvm
    sed -i 's/^scsi7:/scsi9:/' "$PVE_FAKE/vms/9001.cfg"
    sed -i 's/"carrier":"scsi7"/"carrier":"scsi9"/' "$(state_file)"
    as_root "$PVE_MIGRATE" finalize-uefi 9001
    [ "$status" -eq 0 ]
    grep -q '^scsi7: local-lvm:' "$PVE_FAKE/vms/9001.cfg"
    ! grep -q '^scsi9:' "$PVE_FAKE/vms/9001.cfg"
    pve_writes | grep -q '\[--boot\] \[order=scsi7;scsi0\]'
}

@test "finalize-uefi refuses a scsi9 disk it didn't add, and names the commands" {
    printf 'scsi9: local-lvm:vm-9001-disk-1,size=1G\n' >> "$PVE_FAKE/vms/9001.cfg"
    as_root "$PVE_MIGRATE" finalize-uefi 9001 --method C --carrier scsi9
    [ "$status" -eq 4 ]
    [[ "$output$stderr" == *"qm set 9001 --scsi7 local-lvm:vm-9001-disk-1"* ]]
    [ -z "$(pve_writes)" ]
}

@test "finalize keeps the other disks of the boot order in it" {
    printf 'scsi1: local-lvm:vm-9001-disk-2,size=1G\n' >> "$PVE_FAKE/vms/9001.cfg"
    sed -i 's/order=scsi0/order=scsi0;scsi1/' "$PVE_FAKE/vms/9001.cfg"
    as_root "$PVE_MIGRATE" prep-uefi 9001 --method C --storage local-lvm
    as_root "$PVE_MIGRATE" finalize-uefi 9001
    pve_writes | grep -q '\[--boot\] \[order=scsi7;scsi0;scsi1\]'
}

@test "finalize-uefi again after a finished run keeps the ESP disk first" {
    as_root "$PVE_MIGRATE" prep-uefi 9001 --method C --storage local-lvm
    as_root "$PVE_MIGRATE" finalize-uefi 9001
    mv "$(state_file)" "$PVE_TEST_MSTATE/9001.done.json"
    : > "$PVE_FAKE/calls.log"
    as_root "$PVE_MIGRATE" finalize-uefi 9001
    [ "$status" -eq 0 ]
    pve_writes | grep -q '\[--boot\] \[order=scsi7;scsi0\]'
    ! pve_writes | grep -q 'order=scsi0'
}
