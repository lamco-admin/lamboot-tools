# Harness for the pve bash tools (lamboot-pve-setup, -fleet, -migrate).
#
# Nothing here touches a real Proxmox host: `qm` and `pvesm` are stubs on
# PATH that keep VM configs as text files and record every call, `pvesh` is
# a recording stub too, the state directory and the backup root are in the
# test's scratch directory, and "root" is the as-root.sh wrapper.

bats_require_minimum_version 1.5.0

PVE_REPO="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
PVE_SETUP="$PVE_REPO/pve/tools/lamboot-pve-setup"
PVE_FLEET="$PVE_REPO/pve/tools/lamboot-pve-fleet"
PVE_MIGRATE="$PVE_REPO/pve/tools/lamboot-pve-migrate"
PVE_AS_ROOT="$BATS_TEST_DIRNAME/support/as-root.sh"

pve_setup_env() {
    PVE_FAKE="$BATS_TEST_TMPDIR/fake"
    export PVE_FAKE
    mkdir -p "$PVE_FAKE"/{vms,volumes,bin} "$BATS_TEST_TMPDIR"/{state,conf,xdg,tmp,backups}
    : > "$PVE_FAKE/calls.log"
    # The hookscript refuses a state directory group or others can write.
    chmod 0755 "$BATS_TEST_TMPDIR/state" "$BATS_TEST_TMPDIR/conf"
    chmod 0700 "$BATS_TEST_TMPDIR/xdg"
    cp "$BATS_TEST_DIRNAME/support/fake-qm" "$PVE_FAKE/bin/qm"
    cp "$BATS_TEST_DIRNAME/support/fake-pvesm" "$PVE_FAKE/bin/pvesm"
    cp "$BATS_TEST_DIRNAME/support/fake-pvecm" "$PVE_FAKE/bin/pvecm"
    cp "$BATS_TEST_DIRNAME/support/fake-blockdev" "$PVE_FAKE/bin/blockdev"
    cp "$BATS_TEST_DIRNAME/support/fake-pvesh" "$PVE_FAKE/bin/pvesh"
    mkdir -p "$PVE_FAKE/pvesh"
    chmod +x "$PVE_FAKE"/bin/*
    export PATH="$PVE_FAKE/bin:$PATH"
    export LAMBOOT_LIB_DIR="$PVE_REPO/lib"
    export LAMBOOT_STRICT_JSON=1
    export PVE_TEST_STATE="$BATS_TEST_TMPDIR/state"
    export PVE_TEST_MSTATE="$BATS_TEST_TMPDIR/mstate"
    mkdir -p "$PVE_TEST_MSTATE"
    chmod 0700 "$PVE_TEST_MSTATE"
    export LAMBOOT_PVE_POLL_INTERVAL=0
    export PVE_TEST_CONF="$BATS_TEST_TMPDIR/conf"
    export PVE_TEST_LAMCO="$BATS_TEST_TMPDIR/lamco"
    mkdir -p "$PVE_TEST_LAMCO"
    printf '#!/bin/bash\nexec bash %q %q "$@"\n' "$BATS_TEST_DIRNAME/support/as-root.sh" "$PVE_SETUP" > "$BATS_TEST_TMPDIR/setup-wrapper"
    chmod +x "$BATS_TEST_TMPDIR/setup-wrapper"
    export PVE_TEST_SETUP_WRAPPER="$BATS_TEST_TMPDIR/setup-wrapper"
    export LAMBOOT_BACKUP_ROOT="$BATS_TEST_TMPDIR/backups"
    export LAMBOOT_LOCK_FILE="$BATS_TEST_TMPDIR/lock"
    export XDG_RUNTIME_DIR="$BATS_TEST_TMPDIR/xdg"
    export TMPDIR="$BATS_TEST_TMPDIR/tmp"
    # A hookscript at the version the tools require, on a snippets storage.
    SNIPPETS="$BATS_TEST_TMPDIR/snippets"
    mkdir -p "$SNIPPETS"
    printf '#!/usr/bin/perl\n# version: 0.8.5\n' > "$SNIPPETS/lamboot-hookscript.pl"
    printf '%s\n' "$SNIPPETS/lamboot-hookscript.pl" > "$PVE_FAKE/volumes/local_snippets_lamboot-hookscript.pl"
    cat > "$PVE_FAKE/storages.txt" <<'TXT'
Name             Type     Status           Total            Used       Available        %
local             dir     active        98497780        13457192        80091492   13.66%
TXT
}

# pve_vm ID LINE...: a stopped VM whose `qm config` prints the lines.
pve_vm() {
    local id="$1"
    shift
    printf '%s\n' "$@" > "$PVE_FAKE/vms/$id.cfg"
    # Mirrors what the tools back up and the monitor reads.
    cp "$PVE_FAKE/vms/$id.cfg" "$PVE_TEST_CONF/$id.conf"
}

pve_running() { echo running > "$PVE_FAKE/vms/$1.state"; }

# pve_no_quorum_node [stopped]: the node has no quorum: pvecm says so and `qm set`
# fails, as on a real node whose /etc/pve is read-only.
pve_no_quorum_node() { printf '%s\n' "${1:-}" > "$PVE_FAKE/no_quorum"; }

# pve_agent ID: the guest agent of VM ID answers a ping.
pve_agent() { : > "$PVE_FAKE/agent-$1"; }

pve_calls() { cat "$PVE_FAKE/calls.log"; }

# pve_writes: the qm calls that change something.
pve_writes() { grep -E '^qm \[(set|snapshot|rollback)\]' "$PVE_FAKE/calls.log" || true; }

# as_root TOOL ARGS...: run as root, stdout in $output, stderr in $stderr.
as_root() {
    run --separate-stderr timeout 60 bash "$PVE_AS_ROOT" "$@" < /dev/null
}

# as_root_in TEXT TOOL ARGS...: the same with TEXT on stdin.
as_root_in() {
    local text="$1"
    shift
    run --separate-stderr bash -c 'printf "%s\n" "$1" | timeout 60 bash "$2" "${@:3}"' _ "$text" "$PVE_AS_ROOT" "$@"
}

# the envelope's findings, by id
finding_ids() { printf '%s' "$1" | jq -r '.findings[].id'; }

# pve_vm_fixture ID FIXTURE: a guest whose config is a captured file from a real
# Proxmox node (fixtures/lab/), under the id ID. The name inside keeps the
# fixture's own.
pve_vm_fixture() {
    local id="$1" src="$BATS_TEST_DIRNAME/fixtures/lab/$2.conf"
    cp "$src" "$PVE_FAKE/vms/$id.cfg"
    cp "$src" "$PVE_TEST_CONF/$id.conf"
}

# pve_vm_bios ID NAME TAGS [DISK]: a SeaBIOS guest built from a real config by
# dropping bios, efidisk0, machine and hookscript, which is how Proxmox stores
# a SeaBIOS guest. DISK is the scsi0 value (default: a 32G qcow2 file on dir storage).
pve_vm_bios() {
    local id="$1" name="$2" tags="$3" disk="${4:-local:$1/vm-$1-disk-0.qcow2,size=32G}"
    pve_vm "$id" "boot: order=scsi0" "cores: 1" "memory: 128" \
        "meta: creation-qemu=11.1.3,ctime=1798170298,rtime=1798170298507,uid=sbklmyyadipjr27kcbgr" \
        "name: $name" "onboot: 0" "ostype: l26" "scsi0: $disk" "scsihw: virtio-scsi-single" \
        "serial0: socket" "smbios1: uuid=8bc75fad-90ae-4fc1-bf8d-6779886851e5" \
        ${tags:+"tags: $tags"} "vga: std" "vmgenid: 6dcf7710-c8dc-40f2-a034-05f982748f9c"
}
