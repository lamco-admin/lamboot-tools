#!/usr/bin/env bats
# lamboot-pve-migrate's write paths against a stateful stub qm (T3-23, T3-24
# of the lamboot-tools audit, and the snapshot-name case from the nested lab).
# The efidisk is a real OVMF variable store in a scratch file.

load support/pve-harness

setup() {
    pve_setup_env
    lbt_need jq
    printf 'Name Type Status\n' > "$PVE_FAKE/storages.txt"
}

# A stopped BIOS guest with a root disk, a data disk, and a live ISO.
bios_vm() {
    pve_vm 9001 "scsihw: virtio-scsi-single" "bios: seabios" "boot: order=ide2;scsi0;net0" "ide2: local:iso/live.iso,media=cdrom,size=1G" \
        "name: legacy" "net0: virtio=BC:24:11:AA:BB:CC,bridge=vmbr0" \
        "scsi0: nfs:9001/vm-9001-disk-1.raw,size=32G" "scsi1: nfs:9001/vm-9001-disk-2.raw,size=100G"
}

# A guest with an efidisk0 that is a real variable store.
efi_vm() {
    local template=/usr/share/OVMF/OVMF_VARS_4M.fd
    [ -r "$template" ] && command -v virt-fw-vars >/dev/null 2>&1 || skip "needs virt-fw-vars and the OVMF_VARS_4M template"
    EFIDISK="$BATS_TEST_TMPDIR/vm-9001-disk-0.raw"
    cp "$template" "$EFIDISK"
    chmod 0644 "$EFIDISK"
    printf '%s\n' "$EFIDISK" > "$PVE_FAKE/volumes/nfs_9001_vm-9001-disk-0.raw"
    pve_vm 9001 "scsihw: virtio-scsi-single" "bios: ovmf" "boot: order=ide2;scsi0;net0" "efidisk0: nfs:9001/vm-9001-disk-0.raw,efitype=4m,size=528K" \
        "ide2: local:iso/live.iso,media=cdrom,size=1G" "name: converted" "scsi0: nfs:9001/vm-9001-disk-1.raw,size=32G" \
        "scsi1: nfs:9001/vm-9001-disk-2.raw,size=100G"
}

@test "a snapshot whose description holds the default name doesn't count as that snapshot (T3-23)" {
    bios_vm
    printf '`-> s2                          2026-12-25 03:53:14     taken after pre_uefi_migration was considered\n' > "$PVE_FAKE/vms/9001.snaps"
    as_root "$PVE_MIGRATE" snapshot 9001 --json
    [ "$status" -eq 0 ]
    pve_writes | grep -qF -- "qm [snapshot] [9001] [pre_uefi_migration]"
}

@test "a snapshot with exactly the name --name says is found, and nothing is taken" {
    bios_vm
    printf '`-> pre_uefi_migration           2026-12-25 03:53:14     earlier\n' > "$PVE_FAKE/vms/9001.snaps"
    as_root "$PVE_MIGRATE" snapshot 9001 --name pre_uefi_migration --json
    [ "$status" -eq 3 ]
    [ -z "$(pve_writes)" ]
}

@test "a name that is a prefix or contains regex characters isn't matched as a pattern" {
    bios_vm
    printf '`-> pre_uefi_migration_old       2026-12-25 03:53:14     x\n' > "$PVE_FAKE/vms/9001.snaps"
    as_root "$PVE_MIGRATE" snapshot 9001 --name pre_uefi_migration --json
    [ "$status" -eq 0 ]
    as_root "$PVE_MIGRATE" snapshot 9001 --name 'a.*' --json
    [ "$status" -eq 1 ]
}

@test "snapshot names that aren't Proxmox snapshot names are refused" {
    bios_vm
    local bad
    for bad in '1abc' 'a b' 'a;b' '$(touch X)' '' "$(printf 'a%.0s' $(seq 41))"; do
        as_root "$PVE_MIGRATE" snapshot 9001 --name "$bad"
        [ "$status" -eq 1 ]
    done
    [ ! -e X ]
    [ -z "$(pve_writes)" ]
}

@test "--esp-size is a whole number, and never reaches arithmetic as code (T3-24)" {
    bios_vm
    local bad
    for bad in 'x' '1;2' '$(touch Y)' '-5' '0' '1e3' ''; do
        as_root "$PVE_MIGRATE" prep-uefi 9001 --method C --esp-size "$bad"
        [ "$status" -eq 1 ]
    done
    [ ! -e Y ]
    [ -z "$(pve_writes)" ]
}

@test "prep-uefi on storage without snapshots gives qm's reason and the way on, and sets nothing" {
    pve_vm 9001 "scsihw: virtio-scsi-single" "scsi0: local-lvm:vm-9001-disk-0,size=1G" "boot: order=scsi0"
    touch "$PVE_FAKE/fail_snapshot"
    as_root "$PVE_MIGRATE" prep-uefi 9001 --method C --storage local-lvm
    [ "$status" -eq 1 ] || { echo "$status $output$stderr" >&2; return 1; }
    [[ "$output$stderr" == *"nothing was changed; qm said: snapshot feature is not available"*"--no-snapshot"* ]] || { echo "$output$stderr" >&2; return 1; }
    ! grep -q '^qm \[set\]' "$PVE_FAKE/calls.log"
}

@test "prep-uefi Method B: a snapshot, then firmware, efidisk and ISO, then the boot order" {
    bios_vm
    as_root "$PVE_MIGRATE" prep-uefi 9001 --method B --iso local:iso/live.iso --storage nfs
    [ "$status" -eq 0 ]
    [ "$(pve_writes | wc -l)" -eq 3 ]
    pve_writes | grep -qF -- "qm [snapshot] [9001] [pre_uefi_migration]"
    pve_writes | grep -qF -- "qm [set] [9001] [--bios] [ovmf] [--efidisk0] [nfs:1,efitype=4m,pre-enrolled-keys=0] [--ide0] [local:iso/live.iso,media=cdrom]"
    pve_writes | grep -qF -- "qm [set] [9001] [--boot] [order=ide0]"
    grep -qx 'boot: order=ide0' "$PVE_FAKE/vms/9001.cfg"
    [ -n "$(find "$LAMBOOT_BACKUP_ROOT" -name 9001.conf)" ]
}

@test "prep-uefi Method C takes the highest free scsi slot the firmware reads and never replaces a disk (T3-23)" {
    bios_vm
    as_root "$PVE_MIGRATE" prep-uefi 9001 --method C --no-snapshot --storage nfs
    [ "$status" -eq 0 ]
    pve_writes | grep -qF -- "[--scsi7] [nfs:1]"
    printf 'scsi7: nfs:9001/vm-9001-disk-9.raw,size=1G\n' >> "$PVE_FAKE/vms/9001.cfg"
    : > "$PVE_FAKE/calls.log"
    as_root "$PVE_MIGRATE" prep-uefi 9001 --method C --no-snapshot --storage nfs
    pve_writes | grep -qF -- "[--scsi6] [nfs:1]"
    ! pve_writes | grep -q -- '--scsi7'
}

@test "prep-uefi dry-run prints the exact commands and changes nothing" {
    bios_vm
    as_root "$PVE_MIGRATE" prep-uefi 9001 --method B --iso local:iso/live.iso --storage nfs --dry-run
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"DRY-RUN: would run: qm snapshot 9001 pre_uefi_migration"* ]]
    [[ "$stderr" == *"DRY-RUN: would run: qm set 9001 --bios ovmf --efidisk0 nfs:1,efitype=4m,pre-enrolled-keys=0"* ]]
    [[ "$stderr" == *"DRY-RUN: would run: qm set 9001 --boot order=ide0"* ]]
    [ -z "$(pve_writes)" ]
}

# A BIOS guest as the Proxmox wizard and cloud-init leave it.
cloud_vm() {
    pve_vm 9001 "scsihw: virtio-scsi-single" "boot: order=scsi0;ide2;net0" "ide2: nfs:9001/vm-9001-cloudinit.qcow2,media=cdrom" \
        "scsi0: nfs:9001/vm-9001-disk-1.raw,size=32G"
}

@test "Method B leaves a cloud-init drive alone and puts the slot and boot order back as they were" {
    cloud_vm
    as_root "$PVE_MIGRATE" prep-uefi 9001 --method B --iso local:iso/live.iso --storage nfs
    [ "$status" -eq 0 ]
    # A second prep-uefi still knows what was there before the first.
    as_root "$PVE_MIGRATE" prep-uefi 9001 --method B --iso local:iso/live.iso --storage nfs
    grep -qx 'ide2: nfs:9001/vm-9001-cloudinit.qcow2,media=cdrom' "$PVE_FAKE/vms/9001.cfg"
    ! grep -q '^machine:' "$PVE_FAKE/vms/9001.cfg"
    as_root "$PVE_MIGRATE" finalize-uefi 9001 --seed-fallback never
    [ "$status" -eq 0 ] || { echo "$output$stderr" >&2; return 1; }
    grep -qx 'boot: order=scsi0;ide2;net0' "$PVE_FAKE/vms/9001.cfg"
    grep -qx 'ide2: nfs:9001/vm-9001-cloudinit.qcow2,media=cdrom' "$PVE_FAKE/vms/9001.cfg"
    ! grep -q '^ide0:' "$PVE_FAKE/vms/9001.cfg"
    # Run again, it still has no business with the cloud-init drive.
    as_root "$PVE_MIGRATE" finalize-uefi 9001 --seed-fallback never
    grep -qx 'ide2: nfs:9001/vm-9001-cloudinit.qcow2,media=cdrom' "$PVE_FAKE/vms/9001.cfg"
}

@test "Method B refuses a controller the firmware can't read, and an ISO that isn't there, before any change" {
    pve_vm 9001 "boot: order=scsi0" "scsi0: nfs:9001/vm-9001-disk-1.raw,size=32G"
    as_root "$PVE_MIGRATE" prep-uefi 9001 --method B --iso local:iso/live.iso --storage nfs
    [ "$status" -eq 4 ] || { echo "$status $output$stderr" >&2; return 1; }
    cloud_vm
    as_root "$PVE_MIGRATE" prep-uefi 9001 --method B --iso local:iso/gone.iso --storage nfs --dry-run
    [ "$status" -ne 0 ]
    [ -z "$(pve_writes)" ]
}

@test "a running VM is refused by every state-changing step, with nothing changed" {
    bios_vm
    pve_running 9001
    local sub
    for sub in prep-uefi finalize-uefi rollback; do
        as_root "$PVE_MIGRATE" "$sub" 9001 --iso x
        [ "$status" -eq 4 ]
    done
    [ -z "$(pve_writes)" ]
}

@test "finalize-uefi detects the root disk, keeps the other boot entries, and detaches the ISO (T3-23)" {
    efi_vm
    as_root "$PVE_MIGRATE" finalize-uefi 9001 --seed-fallback never --json
    [ "$status" -eq 0 ]
    pve_writes | grep -qF -- "[--ide2] [none,media=cdrom] [--boot] [order=scsi0;net0]"
    [ "$(printf '%s' "$output" | jq -r '.findings[] | select(.id=="pve_migrate.finalize.done") | .context.boot_disk')" = scsi0 ]
}

@test "--boot-disk names the disk, and a disk that isn't there is an error" {
    efi_vm
    as_root "$PVE_MIGRATE" finalize-uefi 9001 --seed-fallback never --boot-disk scsi1
    [ "$status" -eq 0 ]
    pve_writes | grep -qF -- "[--boot] [order=scsi1;scsi0;net0]"
    as_root "$PVE_MIGRATE" finalize-uefi 9001 --seed-fallback never --boot-disk scsi7
    [ "$status" -eq 1 ]
    as_root "$PVE_MIGRATE" finalize-uefi 9001 --seed-fallback never --boot-disk 'scsi0;x'
    [ "$status" -eq 1 ]
}

@test "finalize-uefi seeds an empty efidisk in place, keeps the size and the file, and saves the original first" {
    efi_vm
    before="$(sha256sum < "$EFIDISK")"
    size="$(stat -c %s "$EFIDISK")"
    inode="$(stat -c %i "$EFIDISK")"
    as_root "$PVE_MIGRATE" finalize-uefi 9001 --json
    [ "$status" -eq 0 ]
    [ "$(printf '%s' "$output" | jq -r '.findings[] | select(.id=="pve_migrate.finalize.done") | .context.fallback')" = seeded ]
    [ "$(stat -c %s "$EFIDISK")" -eq "$size" ]
    [ "$before" != "$(sha256sum < "$EFIDISK")" ]
    virt-fw-vars -i "$EFIDISK" -p 2>/dev/null | grep -q 'BOOTX64.EFI'
    [ "$(stat -c %i "$EFIDISK")" = "$inode" ]
    saved="$(find "$LAMBOOT_BACKUP_ROOT" -name "$(basename "$EFIDISK")" -path '*files*' | head -1)"
    [ -n "$saved" ]
    [ "$before" = "$(sha256sum < "$saved")" ]
}

@test "a write to the efidisk file that doesn't verify puts the saved original back" {
    efi_vm
    before="$(sha256sum < "$EFIDISK")"
    mkdir -p "$BATS_TEST_TMPDIR/bad-dd"
    cat > "$BATS_TEST_TMPDIR/bad-dd/dd" <<STUB
#!/bin/bash
if [[ " \$* " == *" of=$EFIDISK "* && ! -e "$BATS_TEST_TMPDIR/dd-failed" ]]; then
    : > "$BATS_TEST_TMPDIR/dd-failed"
    printf 'HALF-WRITTEN' | /usr/bin/dd of="$EFIDISK" conv=notrunc status=none
    exit 1
fi
exec /usr/bin/dd "\$@"
STUB
    chmod +x "$BATS_TEST_TMPDIR/bad-dd/dd"
    PATH="$BATS_TEST_TMPDIR/bad-dd:$PATH" as_root "$PVE_MIGRATE" finalize-uefi 9001 --seed-fallback always --json
    [ -e "$BATS_TEST_TMPDIR/dd-failed" ]
    [ "$status" -eq 0 ]
    [[ "$(printf '%s' "$output" | jq -r '.findings[] | select(.id=="pve_migrate.finalize.done") | .context.fallback')" == *"put back"* ]]
    [ "$before" = "$(sha256sum < "$EFIDISK")" ]
}

@test "with a boot entry already there, auto leaves the efidisk byte for byte alone" {
    efi_vm
    as_root "$PVE_MIGRATE" finalize-uefi 9001 --seed-fallback always
    [ "$status" -eq 0 ]
    after_first="$(sha256sum < "$EFIDISK")"
    as_root "$PVE_MIGRATE" finalize-uefi 9001 --json
    [ "$(printf '%s' "$output" | jq -r '.findings[] | select(.id=="pve_migrate.finalize.done") | .context.fallback')" = "not-needed (efidisk already has boot entries)" ]
    [ "$after_first" = "$(sha256sum < "$EFIDISK")" ]
}

@test "finalize-uefi --dry-run changes neither the config nor the efidisk" {
    efi_vm
    before="$(sha256sum < "$EFIDISK")"
    as_root "$PVE_MIGRATE" finalize-uefi 9001 --dry-run
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"DRY-RUN: would run: qm set 9001"* ]]
    [[ "$stderr" == *"DRY-RUN: would save"* ]]
    [ "$before" = "$(sha256sum < "$EFIDISK")" ]
    [ -z "$(pve_writes)" ]
}

@test "a failed seeding is recorded as failed or skipped, never as done (T3-23)" {
    efi_vm
    head -c 528384 /dev/urandom > "$EFIDISK"
    as_root "$PVE_MIGRATE" finalize-uefi 9001 --seed-fallback always --json
    [ "$status" -eq 0 ]
    fb="$(printf '%s' "$output" | jq -r '.findings[] | select(.id=="pve_migrate.finalize.done") | .context.fallback')"
    [[ "$fb" == skipped* ]]
    ! printf '%s' "$output" | jq -r '.actions_taken[]?.action' | grep -q seed_fallback
}

@test "a volume that doesn't exist (an inactive LVM-thin volume) is skipped, not activated or created" {
    efi_vm
    rm "$EFIDISK"
    as_root "$PVE_MIGRATE" finalize-uefi 9001 --seed-fallback always --json
    [ "$status" -eq 0 ]
    fb="$(printf '%s' "$output" | jq -r '.findings[] | select(.id=="pve_migrate.finalize.done") | .context.fallback')"
    [[ "$fb" == *"isn't there"* ]]
    [ ! -e "$EFIDISK" ]
    ! grep -E '^(lvchange|vgchange|lvs)' "$PVE_FAKE/calls.log"
}

@test "a qcow2 efidisk is skipped with the reason" {
    lbt_need qemu-img
    efi_vm
    qemu-img convert -f raw -O qcow2 "$EFIDISK" "$EFIDISK.q" && mv "$EFIDISK.q" "$EFIDISK"
    before="$(sha256sum < "$EFIDISK")"
    as_root "$PVE_MIGRATE" finalize-uefi 9001 --seed-fallback always --json
    [[ "$output" == *"qcow2"* ]]
    [ "$before" = "$(sha256sum < "$EFIDISK")" ]
}

@test "an efidisk0 that names another VM's volume is never opened" {
    efi_vm
    pve_vm 9001 "scsihw: virtio-scsi-single" "bios: ovmf" "efidisk0: nfs:9002/vm-9002-disk-0.raw,size=528K" "scsi0: nfs:9001/d.raw,size=1G"
    printf '%s\n' "$EFIDISK" > "$PVE_FAKE/volumes/nfs_9002_vm-9002-disk-0.raw"
    before="$(sha256sum < "$EFIDISK")"
    as_root "$PVE_MIGRATE" finalize-uefi 9001 --seed-fallback always --json
    [[ "$output" == *"belongs to another VM"* ]]
    [ "$before" = "$(sha256sum < "$EFIDISK")" ]
}

# 0.9.2 answered the rollback confirmation with --yes (confirm), a documented
# unattended form; the command the operator named is answered by --yes, and
# nothing else but the typed word answers it.
@test "rollback --yes answers the confirmation of the rollback the operator named" {
    bios_vm
    printf '`-> pre_uefi_migration           2026-12-25 03:53:14     earlier\n' > "$PVE_FAKE/vms/9001.snaps"
    as_root "$PVE_MIGRATE" rollback 9001 --yes </dev/null
    [ "$status" -eq 0 ]
    pve_writes | grep -qF -- "qm [rollback] [9001] [pre_uefi_migration]"
    [[ "$stderr" == *"--yes"* ]]
}

@test "rollback with --auto or --force alone doesn't answer it, and the typed word does" {
    bios_vm
    printf '`-> pre_uefi_migration           2026-12-25 03:53:14     earlier\n' > "$PVE_FAKE/vms/9001.snaps"
    as_root "$PVE_MIGRATE" rollback 9001 --auto </dev/null
    [ "$status" -eq 5 ]
    as_root "$PVE_MIGRATE" rollback 9001 --force </dev/null
    [ "$status" -eq 5 ]
    [ -z "$(pve_writes)" ]
    as_root_in "yes" "$PVE_MIGRATE" rollback 9001
    [ "$status" -eq 5 ]
    as_root_in "rollback" "$PVE_MIGRATE" rollback 9001
    [ "$status" -eq 0 ]
    pve_writes | grep -qF -- "qm [rollback] [9001] [pre_uefi_migration]"
}

@test "a refused rollback is reported as a refusal, not as a pass (LABT-01)" {
    bios_vm
    printf '`-> pre_uefi_migration           2026-12-25 03:53:14     earlier\n' > "$PVE_FAKE/vms/9001.snaps"
    as_root "$PVE_MIGRATE" rollback 9001 --auto </dev/null
    [ "$status" -eq 5 ]
    [[ "$stderr$output" == *"status: fail"* ]]
    [[ "$stderr$output" != *"status: pass"* ]]
    as_root "$PVE_MIGRATE" rollback 9001 --auto --json </dev/null
    [ "$status" -eq 5 ]
    [ "$(printf '%s' "$output" | jq -r .summary.status)" = abort ]
    printf '%s' "$output" | jq -e '.findings[] | select(.id == "pve_migrate.confirmation.declined") | .status == "fail"'
    [ -z "$(pve_writes)" ]
}

@test "a failing qm rollback keeps the tool's message, with the qm line behind it" {
    bios_vm
    printf '`-> pre_uefi_migration           2026-12-25 03:53:14     earlier\n' > "$PVE_FAKE/vms/9001.snaps"
    printf '#!/bin/bash\n[ "$1" = rollback ] && { echo "cluster not ready - no quorum?" >&2; exit 255; }\nexec "%s" "$@"\n' "$BATS_TEST_DIRNAME/support/fake-qm" > "$PVE_FAKE/bin/qm"
    as_root "$PVE_MIGRATE" rollback 9001 --yes </dev/null
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"qm rollback failed; qm said: cluster not ready - no quorum?"* ]]
    ! printf '%s\n' "$stderr" | grep -q '^cluster not ready'
}

@test "rollback dry-run prints the command and runs nothing" {
    bios_vm
    printf '`-> pre_uefi_migration           2026-12-25 03:53:14     earlier\n' > "$PVE_FAKE/vms/9001.snaps"
    as_root "$PVE_MIGRATE" rollback 9001 --dry-run
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"DRY-RUN: would run: qm rollback 9001 pre_uefi_migration"* ]]
    [ -z "$(pve_writes)" ]
}

@test "rollback of a snapshot that isn't there says so" {
    bios_vm
    as_root "$PVE_MIGRATE" rollback 9001
    [ "$status" -eq 7 ]
}

@test "a trailing value flag and a bad VMID are usage errors" {
    run --separate-stderr timeout 5 "$PVE_MIGRATE" prep-uefi 9001 --iso
    [ "$status" -eq 1 ]
    run --separate-stderr "$PVE_MIGRATE" snapshot '9001;id'
    [ "$status" -eq 1 ]
}

# The library saves and rewrites a device itself (backup_before_mutation
# --device, varstore_modify on the device), so the tool keeps no copy of its own.
@test "a volume that is a block device is seeded through the library, with its saved original" {
    efi_vm
    export PVE_TEST_BLOCK="$EFIDISK"
    before="$(sha256sum < "$EFIDISK")"
    as_root "$PVE_MIGRATE" finalize-uefi 9001 --seed-fallback always --json
    [ "$status" -eq 0 ]
    [ "$(printf '%s' "$output" | jq -r '.findings[] | select(.id=="pve_migrate.finalize.done") | .context.fallback')" = seeded ]
    [ "$before" != "$(sha256sum < "$EFIDISK")" ]
    virt-fw-vars -i "$EFIDISK" -p 2>/dev/null | grep -q 'BOOTX64.EFI'
    [ "$(stat -c %s "$EFIDISK")" -eq 540672 ] || [ "$(stat -c %s "$EFIDISK")" -eq "$(stat -c %s /usr/share/OVMF/OVMF_VARS_4M.fd)" ]
    saved="$(find "$LAMBOOT_BACKUP_ROOT" -type f -path '*files*' -size +100k | head -1)"
    [ -n "$saved" ]
    [ "$before" = "$(sha256sum < "$saved")" ]
    # The pre-image is the device itself under its own name, not a temporary copy.
    [ "$(basename "$saved")" = "$(basename "$EFIDISK")" ]
    [ -z "$(find "$LAMBOOT_BACKUP_ROOT" -name 'efidisk-copy*')" ]
}

@test "an efidisk kept as a file is in the backup under its own name, so a restore reaches it" {
    efi_vm
    before="$(sha256sum < "$EFIDISK")"
    as_root "$PVE_MIGRATE" finalize-uefi 9001 --seed-fallback always --json
    [ "$status" -eq 0 ]
    saved="$(find "$LAMBOOT_BACKUP_ROOT" -type f -path "*files$(realpath "$EFIDISK")")"
    [ -n "$saved" ]
    [ "$before" = "$(sha256sum < "$saved")" ]
}

@test "a block device that holds no variable store is left alone and reported as skipped" {
    efi_vm
    export PVE_TEST_BLOCK="$EFIDISK"
    head -c 528384 /dev/urandom > "$EFIDISK"
    before="$(sha256sum < "$EFIDISK")"
    as_root "$PVE_MIGRATE" finalize-uefi 9001 --seed-fallback always --json
    [ "$status" -eq 0 ]
    [[ "$(printf '%s' "$output" | jq -r '.findings[] | select(.id=="pve_migrate.finalize.done") | .context.fallback')" == skipped* ]]
    [ "$before" = "$(sha256sum < "$EFIDISK")" ]
}

# A rollback loses everything written since its snapshot, so an old one that
# merely has the default name is never taken for this conversion's.
old_snapshot() { printf '`-> pre_uefi_migration           2025-01-02 03:04:05     an earlier attempt\n' > "$PVE_FAKE/vms/9001.snaps"; }
taken() { pve_writes | grep -c '^qm \[snapshot\]'; }

@test "an older snapshot with the default name: a dated one is taken, once, and rollback goes to it" {
    bios_vm
    old_snapshot
    as_root "$PVE_MIGRATE" prep-uefi 9001 --method C --storage nfs
    [ "$status" -eq 0 ]
    name="$(cat "$PVE_TEST_MSTATE/9001.snapshot")"
    [[ "$name" =~ ^pre_uefi_migration_[0-9]{8}_[0-9]{6}$ ]]
    pve_writes | grep -qF -- "qm [snapshot] [9001] [$name]"
    as_root "$PVE_MIGRATE" prep-uefi 9001 --method C --storage nfs
    [ "$(taken)" -eq 1 ]
    as_root "$PVE_MIGRATE" snapshot 9001
    [ "$status" -eq 3 ]
    : > "$PVE_FAKE/calls.log"
    as_root "$PVE_MIGRATE" rollback 9001 --dry-run
    [[ "$output$stderr" == *"$name, taken 2026-12-24 10:00:00. Everything written after"*"is lost"* ]]
    [[ "$output$stderr" == *"qm rollback 9001 $name"* ]]
    as_root "$PVE_MIGRATE" rollback 9001 --yes --json
    [ "$status" -eq 0 ]
    pve_writes | grep -qF -- "qm [rollback] [9001] [$name]"
    [ "$(printf '%s' "$output" | jq -r '.findings[] | select(.id == "pve_migrate.rollback.snapshot") | .context.taken')" = "2026-12-24 10:00:00" ]
    # The next conversion is a new one and gets its own; rollback again still knows the last.
    as_root "$PVE_MIGRATE" rollback 9001 --yes
    [ "$status" -eq 0 ]
}

@test "a finished conversion's snapshot isn't reused by the next one" {
    bios_vm
    as_root "$PVE_MIGRATE" prep-uefi 9001 --method C --storage nfs
    as_root "$PVE_MIGRATE" finalize-uefi 9001
    sed -i 's/^bios: ovmf/bios: seabios/' "$PVE_FAKE/vms/9001.cfg"
    as_root "$PVE_MIGRATE" prep-uefi 9001 --method C --storage nfs
    [ "$(taken)" -eq 2 ]
}

@test "with no record and several snapshots of a conversion, rollback asks which" {
    bios_vm
    old_snapshot
    printf '`-> pre_uefi_migration_20261226_120000 2026-12-26 12:00:00 x\n' >> "$PVE_FAKE/vms/9001.snaps"
    as_root "$PVE_MIGRATE" rollback 9001 --yes
    [ "$status" -eq 4 ]
    [[ "$output$stderr" == *"2025-01-02 03:04:05"*"2026-12-26 12:00:00"*"--name"* ]]
    [ -z "$(pve_writes)" ]
    as_root "$PVE_MIGRATE" rollback 9001 --yes --name pre_uefi_migration
    [ "$status" -eq 0 ]
}

@test "finalize keeps the boot order behind the ESP disk, each disk once, also the second and third time" {
    bios_vm
    printf 'scsi2: nfs:9001/vm-9001-disk-3.raw,size=1G\n' >> "$PVE_FAKE/vms/9001.cfg"
    as_root "$PVE_MIGRATE" prep-uefi 9001 --method C --storage nfs
    as_root "$PVE_MIGRATE" finalize-uefi 9001
    want='[--boot] [order=scsi7;scsi0]'
    pve_writes | grep -qF -- "$want"
    : > "$PVE_FAKE/calls.log"
    as_root "$PVE_MIGRATE" finalize-uefi 9001
    [ "$status" -eq 0 ]
    pve_writes | grep -qF -- "$want"
    : > "$PVE_FAKE/calls.log"
    rm -f "$PVE_TEST_MSTATE/9001.json"
    sed -i 's/^boot: .*/boot: order=scsi7;scsi0/' "$PVE_FAKE/vms/9001.cfg"
    as_root "$PVE_MIGRATE" finalize-uefi 9001 --method C --carrier scsi7 --storage nfs
    [ "$status" -eq 0 ]
    pve_writes | grep -qF -- "$want"
}
