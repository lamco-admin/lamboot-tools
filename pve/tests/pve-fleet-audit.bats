#!/usr/bin/env bats
# lamboot-pve-fleet audit (P5): every VM on the node or the cluster, BIOS ones
# included, with the fields the website's examples read, and --jobs (P15).
# The configs are captured files from a real Proxmox VE 9.3.1 node or built from
# them; pvesh and qm are the stubs, so nothing here changes a VM.

load support/pve-harness

setup() {
    pve_setup_env
    lbt_need jq
    export PVE_TEST_NODE=pve-a
    cat > "$PVE_FAKE/storages.txt" <<'TXT'
Name             Type     Status           Total            Used       Available        %
local             dir     active        98497780        13457192        80091492   13.66%
local-lvm     lvmthin     active        98497780        13457192        80091492   13.66%
small         lvmthin     active         1000000          500000          500000   50.00%
TXT
    pve_vm_fixture 9001 9001
    pve_vm_bios 100 legacy-web "prod;web"
    pve_vm_bios 101 legacy-db "db" "local-lvm:vm-101-disk-0,size=64G"
    pve_vm_bios 102 legacy-small "" "small:vm-102-disk-0,size=64G"
}

vm() { printf '%s' "$output" | jq -r --arg id "$1" ".vms[] | select(.vmid == (\$id | tonumber)) | $2"; }

@test "the website's jq filter over audit --json returns the BIOS VMs" {
    as_root "$PVE_FLEET" audit --json
    [ "$status" -eq 0 ]
    ids="$(printf '%s' "$output" | jq -r '.vms[] | select(.boot_mode == "bios") | .vmid' | sort -n | tr '\n' ' ')"
    [ "$ids" = "100 101 102 " ]
}

@test "the UEFI guest from the real node is uefi, and its efidisk and type are read" {
    as_root "$PVE_FLEET" audit --json
    [ "$(vm 9001 .boot_mode)" = uefi ]
    [ "$(vm 9001 .machine)" = q35 ]
    [ "$(vm 9001 .efidisk)" = "consoletest-nfs:9001/vm-9001-disk-0.raw" ]
    [ "$(vm 9001 .efitype)" = 4m ]
    [ "$(vm 9001 .name)" = lbt-nested-1 ]
    [ "$(vm 9001 .migration_ready)" = false ]
    [ "$(vm 9001 .reason)" = "already UEFI" ]
}

@test "every VM has every field the page's examples read" {
    as_root "$PVE_FLEET" audit --json
    n="$(printf '%s' "$output" | jq '[.vms[] | select(has("vmid") and has("name") and has("node") and has("status") and has("boot_mode") and has("machine") and has("efidisk") and has("efitype") and has("ovmf") and has("integration") and has("migration_ready") and has("reason") and has("tags"))] | length')"
    [ "$n" -eq 4 ]
    [ "$(vm 100 .node)" = pve-a ]
    [ "$(vm 100 .status)" = stopped ]
    [ "$(vm 100 '.tags | join(",")')" = "prod,web" ]
    [ "$(vm 100 .integration)" = not_applicable ]
}

@test "the OVMF field is the installed firmware package version, for UEFI guests only" {
    printf '#!/bin/bash\nprintf 4.2025.05-2\n' > "$PVE_FAKE/bin/dpkg-query"; chmod +x "$PVE_FAKE/bin/dpkg-query"
    as_root "$PVE_FLEET" audit --json
    [ "$(vm 9001 .ovmf)" = 4.2025.05-2 ]
    [ "$(vm 100 .ovmf)" = null ]
}

@test "a BIOS guest with no agent says preflight is needed, and why" {
    as_root "$PVE_FLEET" audit --json
    [ "$(vm 100 .migration_ready)" = false ]
    [[ "$(vm 100 .reason)" == "preflight needed"* ]]
}

@test "a BIOS guest whose agent isn't enabled says so" {
    as_root "$PVE_FLEET" audit --json
    [[ "$(vm 100 .reason)" == *"agent isn't enabled"* ]]
}

@test "a running guest with an answering agent and a passing guest preflight is ready" {
    pve_vm 100 "boot: order=scsi0" "scsihw: virtio-scsi-single" "agent: 1" "name: legacy-web" "scsi0: local-lvm:vm-100-disk-0,size=32G" "tags: prod;web"
    pve_running 100
    pve_agent 100
    printf '#!/bin/bash\necho "{\\"exitcode\\":0,\\"exited\\":1,\\"out-data\\":\\"{}\\"}"\n' > "$PVE_FAKE/guest-100.sh"; chmod +x "$PVE_FAKE/guest-100.sh"
    as_root "$PVE_FLEET" audit --json --vmid 100
    [ "$(vm 100 .migration_ready)" = true ]
    [ "$(vm 100 .reason)" = "guest preflight passed" ]
    grep -q 'guest.*100.*lamboot-migrate.*preflight' "$PVE_FAKE/calls.log"
}

@test "a failing guest preflight is not ready, with the guest's exit code" {
    pve_vm 100 "boot: order=scsi0" "scsihw: virtio-scsi-single" "agent: 1" "name: legacy-web" "scsi0: local-lvm:vm-100-disk-0,size=32G"
    pve_running 100
    pve_agent 100
    printf '#!/bin/bash\necho "{\\"exitcode\\":4,\\"exited\\":1,\\"out-data\\":\\"no room for an ESP\\"}"\n' > "$PVE_FAKE/guest-100.sh"; chmod +x "$PVE_FAKE/guest-100.sh"
    as_root "$PVE_FLEET" audit --json --vmid 100
    [ "$(vm 100 .migration_ready)" = false ]
    [[ "$(vm 100 .reason)" == *"preflight failed"*"4"* ]]
}

@test "a guest whose lamboot-tools is older than run needs is preflight needed too" {
    pve_vm 100 "boot: order=scsi0" "scsihw: virtio-scsi-single" "agent: 1" "name: legacy-web" "scsi0: local-lvm:vm-100-disk-0,size=32G"
    pve_running 100
    pve_agent 100
    printf '#!/bin/bash\necho "{\\"exitcode\\":1,\\"exited\\":1,\\"out-data\\":\\"unknown subcommand\\"}"\n' > "$PVE_FAKE/guest-100.sh"; chmod +x "$PVE_FAKE/guest-100.sh"
    echo 0.9.2 > "$PVE_FAKE/tools-100"
    as_root "$PVE_FLEET" audit --json --vmid 100
    [[ "$(vm 100 .reason)" == "preflight needed"* ]]
}

@test "a guest without the guest tool is preflight needed, not a failure" {
    pve_vm 100 "boot: order=scsi0" "scsihw: virtio-scsi-single" "agent: 1" "name: legacy-web" "scsi0: local-lvm:vm-100-disk-0,size=32G"
    pve_running 100
    pve_agent 100
    printf '#!/bin/bash\necho "{\\"exitcode\\":255,\\"exited\\":1,\\"err-data\\":\\"exec failed: No such file\\"}"\n' > "$PVE_FAKE/guest-100.sh"; chmod +x "$PVE_FAKE/guest-100.sh"
    echo "" > "$PVE_FAKE/tools-100"
    as_root "$PVE_FLEET" audit --json --vmid 100
    [[ "$(vm 100 .reason)" == "preflight needed"*"lamboot-migrate"* ]]
}

@test "a root disk on storage that can't snapshot is named in the reason" {
    pve_vm_bios 103 raw-on-dir "" "local:103/vm-103-disk-0.raw,size=32G"
    as_root "$PVE_FLEET" audit --json --vmid 103
    [[ "$(vm 103 .reason)" == *"can't snapshot"* ]]
    pve_vm_bios 104 qcow-on-dir "" "local:104/vm-104-disk-0.qcow2,size=32G"
    as_root "$PVE_FLEET" audit --json --vmid 104
    [[ "$(vm 104 .reason)" != *"can't snapshot"* ]]
}

@test "a storage with no room for an ESP disk is named in the reason" {
    as_root "$PVE_FLEET" audit --json --vmid 102
    [[ "$(vm 102 .reason)" == *"free for the ESP disk"* ]]
}

@test "--tag and --vmid narrow the list, and tags split on semicolons" {
    as_root "$PVE_FLEET" audit --json --tag prod
    [ "$(printf '%s' "$output" | jq '.vms | length')" -eq 2 ]
    as_root "$PVE_FLEET" audit --json --tag web
    [ "$(printf '%s' "$output" | jq -r '.vms[0].vmid')" = 100 ]
    as_root "$PVE_FLEET" audit --json --vmid 101 --vmid 102
    [ "$(printf '%s' "$output" | jq '.vms | length')" -eq 2 ]
}

@test "the table has the columns of the page's sample" {
    as_root "$PVE_FLEET" audit
    [ "$status" -eq 0 ]
    [[ "$output" == *"Boot Mode"* && "$output" == *OVMF* && "$output" == *"Migration Ready"* ]]
    [[ "$output" == *legacy-web* ]]
}

@test "the OVMF column shows the firmware package version, and the efidisk type has its own" {
    printf '#!/bin/bash\nprintf 4.2025.05-2\n' > "$PVE_FAKE/bin/dpkg-query"; chmod +x "$PVE_FAKE/bin/dpkg-query"
    as_root "$PVE_FLEET" audit
    [[ "$output" == *"OVMF           EFI Type Integration"* ]]
    [[ "$(grep '^9001 ' <<< "$output")" == *" uefi       4.2025.05-2    4m "* ]]
    [[ "$(grep '^100 ' <<< "$output")" == *" bios       -              - "* ]]
}

@test "the envelope carries one finding per VM and a summary" {
    as_root "$PVE_FLEET" audit --json
    [ "$(printf '%s' "$output" | jq '[.findings[] | select(.id | test("^fleet.audit.[0-9]+.migration$"))] | length')" -eq 4 ]
    [ "$(printf '%s' "$output" | jq -r '.findings[] | select(.id == "fleet.audit.summary") | .context.bios')" = 3 ]
    [ "$(printf '%s' "$output" | jq -r '.tool')" = lamboot-pve-fleet ]
}

@test "no VM at all is exit 3 with an empty list" {
    rm -f "$PVE_FAKE"/vms/*
    as_root "$PVE_FLEET" audit --json
    [ "$status" -eq 3 ]
    [ "$(printf '%s' "$output" | jq '.vms | length')" -eq 0 ]
}

@test "audit reads only: no qm write, no pvesh at all without --cluster, no power verb" {
    as_root "$PVE_FLEET" audit --json
    [ -z "$(pve_writes)" ]
    [ ! -e "$PVE_FAKE/power_called" ]
    ! grep -q '^pvesh' "$PVE_FAKE/calls.log"
}

@test "a guest name with escape sequences can't reach the terminal or break the JSON" {
    pve_vm_bios 105 $'evil\e[31mname' ""
    as_root "$PVE_FLEET" audit
    ! printf '%s' "$output" | grep -q $'\e'
    as_root "$PVE_FLEET" audit --json
    printf '%s' "$output" | jq -e . >/dev/null
}

# ── --cluster ───────────────────────────────────────────────────────────────

cluster_fixture() {
    cat > "$PVE_FAKE/pvesh/cluster_resources.json" <<'J'
[
 {"id":"qemu/100","type":"qemu","vmid":100,"name":"legacy-web","node":"pve-a","status":"stopped","template":0},
 {"id":"qemu/200","type":"qemu","vmid":200,"name":"far-db","node":"pve-b","status":"running","template":0},
 {"id":"qemu/9001","type":"qemu","vmid":9001,"name":"lbt-nested-1","node":"pve-a","status":"stopped","template":0},
 {"id":"storage/pve-a/local","type":"storage","storage":"local","node":"pve-a"},
 {"id":"node/pve-a","type":"node","node":"pve-a"}
]
J
    cat > "$PVE_FAKE/pvesh/config-pve-b-200.json" <<'J'
{"name":"far-db","bios":"ovmf","machine":"q35","efidisk0":"local:200/vm-200-disk-0.raw,efitype=4m,size=528K","tags":"db;prod","scsi0":"local:200/vm-200-disk-1.raw,size=32G","scsihw":"virtio-scsi-single","agent":"1"}
J
}

@test "--cluster lists the VMs of every node through pvesh, and the local ones through qm" {
    cluster_fixture
    as_root "$PVE_FLEET" audit --cluster --json
    [ "$status" -eq 0 ]
    [ "$(printf '%s' "$output" | jq '.vms | length')" -eq 3 ]
    [ "$(vm 200 .node)" = pve-b ]
    [ "$(vm 200 .boot_mode)" = uefi ]
    [ "$(vm 200 .efitype)" = 4m ]
    [ "$(vm 200 '.tags | join(",")')" = "db,prod" ]
    [ "$(vm 200 .status)" = running ]
    [ "$(vm 100 .node)" = pve-a ]
    # The VM on another node is read through the API, never through qm.
    ! grep -q '^qm \[config\] \[200\]' "$PVE_FAKE/calls.log"
    grep -q '^pvesh \[get\] \[/nodes/pve-b/qemu/200/config\]' "$PVE_FAKE/calls.log"
}

@test "--cluster asks pvesh only for reads, and never for a guest agent on another node" {
    cluster_fixture
    as_root "$PVE_FLEET" audit --cluster --json
    [ ! -e "$PVE_FAKE/pvesh_write" ]
    ! grep -E '^pvesh \[(create|set|delete)\]' "$PVE_FAKE/calls.log"
}

@test "--cluster: a BIOS guest on another node can't be preflighted from here, and says so" {
    cluster_fixture
    cat > "$PVE_FAKE/pvesh/config-pve-b-200.json" <<'J'
{"name":"far-db","scsi0":"local:200/vm-200-disk-1.qcow2,size=32G","scsihw":"virtio-scsi-single","agent":"1"}
J
    as_root "$PVE_FLEET" audit --cluster --json
    [ "$(vm 200 .boot_mode)" = bios ]
    [[ "$(vm 200 .reason)" == *"preflight needed"*"pve-b"* ]]
}

@test "--cluster with no quorum or no pvesh is exit 7 with a finding that says what to do" {
    : > "$PVE_FAKE/pvesh_fail"
    as_root "$PVE_FLEET" audit --cluster --json
    [ "$status" -eq 7 ]
    [ "$(printf '%s' "$output" | jq -r '.findings[] | select(.id == "fleet.audit.cluster_unavailable") | .severity')" = error ]
}

@test "--cluster: a VM whose config can't be read through the API is listed, not dropped" {
    cluster_fixture
    rm "$PVE_FAKE/pvesh/config-pve-b-200.json"
    as_root "$PVE_FLEET" audit --cluster --json
    [ "$(printf '%s' "$output" | jq '.vms | length')" -eq 3 ]
    [ "$(vm 200 .boot_mode)" = unknown ]
}

# ── --jobs ──────────────────────────────────────────────────────────────────

@test "--jobs 2 reads two VMs at the same time, --jobs 1 doesn't, and the output is the same" {
    echo "100 101" > "$PVE_FAKE/rendezvous"
    as_root "$PVE_FLEET" audit --json --jobs 1
    serial="$output"
    [ ! -e "$PVE_FAKE/overlap-100" ]
    rm -f "$PVE_FAKE"/seen-* "$PVE_FAKE"/inflight-* "$PVE_FAKE"/overlap-*
    as_root "$PVE_FLEET" audit --json --jobs 2
    [ -e "$PVE_FAKE/overlap-100" ] || [ -e "$PVE_FAKE/overlap-101" ]
    [ "$(printf '%s' "$serial" | jq -c '.vms')" = "$(printf '%s' "$output" | jq -c '.vms')" ]
}

@test "--jobs must be a whole number from 1 to 32" {
    as_root "$PVE_FLEET" audit --jobs 0
    [ "$status" -eq 1 ]
    as_root "$PVE_FLEET" audit --jobs x
    [ "$status" -eq 1 ]
    as_root "$PVE_FLEET" audit --jobs 33
    [ "$status" -eq 1 ]
}
