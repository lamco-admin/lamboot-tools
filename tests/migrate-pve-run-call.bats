#!/usr/bin/env bats
# The one contract between lamboot-pve-migrate run and lamboot-migrate: the
# argument list run sends through the guest agent, given to the real tool with
# no stdin, as the agent gives none. The run tests stub the guest, so without
# this the two can drift apart unseen.

load fixtures/small/migrate-harness/helpers
load fixtures/small/migrate-method-c/helpers

teardown() { chmod -R u+rwx "$BATS_TEST_TMPDIR" 2>/dev/null || true; }

# The words run passed to `qm guest exec ... -- lamboot-migrate`, one per line.
# A subshell, so the pve harness's stubs and variables don't reach the test.
pve_run_guest_argv() (
    BATS_TEST_DIRNAME="$MIG_REPO/pve/tests"
    BATS_TEST_TMPDIR="$BATS_TEST_TMPDIR/pve"
    mkdir -p "$BATS_TEST_TMPDIR"
    # shellcheck source=/dev/null
    source "$MIG_REPO/pve/tests/support/pve-harness.bash"
    pve_setup_env
    printf 'Name Type Status Total Used Available %%\nlocal-lvm lvmthin active 100000000 1000 99999000 1.0%%\n' > "$PVE_FAKE/storages.txt"
    pve_vm_bios 9001 legacy "" "local-lvm:vm-9001-disk-0,size=32G"
    printf 'agent: 1\n' >> "$PVE_FAKE/vms/9001.cfg"
    pve_running 9001
    pve_agent 9001
    printf '#!/bin/bash\necho '\''{"exitcode":0,"exited":1,"out-data":"done"}'\''\n' > "$PVE_FAKE/guest-9001.sh"
    chmod +x "$PVE_FAKE/guest-9001.sh"
    as_root "$PVE_MIGRATE" run 9001 --yes >/dev/null
    grep -F '[lamboot-migrate] [to-uefi]' "$PVE_FAKE/calls.log" | sed 's/^.*\[--\] \[lamboot-migrate\] \[//; s/\]$//; s/\] \[/\n/g'
)

@test "what run sends to the guest converts it with no stdin" {
    local argv i
    mapfile -t argv < <(pve_run_guest_argv)
    [ "${argv[0]}" = to-uefi ]
    mc_setup
    # run names no --bootloader, so this is the GRUB path: the menu that
    # grub-mkconfig (a stub here) would have written.
    printf "menuentry 'Debian' --class debian {\n linux /boot/vmlinuz-6.12 root=UUID=1111-2222\n}\n" > "$LAMBOOT_ETC_ROOT/boot/grub/grub.cfg"
    # The only word that differs on the fixtures is the disk's name.
    for i in "${!argv[@]}"; do
        [[ "${argv[i]}" != /dev/disk/by-id/* ]] || argv[i]="$VDB"
    done
    mc_run "${argv[@]}"
    [ "$status" -eq 0 ] || { printf '%s\n' "${argv[*]}" "$output" >&2; return 1; }
    mc_assert_root_never_written
}

# What the host's preflight makes of the guest's real report, asked before the
# ESP disk exists: no disk in the guest can carry it yet.
pve_preflight_of_guest_report() (
    BATS_TEST_DIRNAME="$MIG_REPO/pve/tests"
    report="$1"
    BATS_TEST_TMPDIR="$BATS_TEST_TMPDIR/pve$2"
    mkdir -p "$BATS_TEST_TMPDIR"
    # shellcheck source=/dev/null
    source "$MIG_REPO/pve/tests/support/pve-harness.bash"
    pve_setup_env
    printf 'Name Type Status Total Used Available %%\nlocal-lvm lvmthin active 100000000 1000 99999000 1.0%%\n' > "$PVE_FAKE/storages.txt"
    pve_vm_bios 9001 legacy "" "local-lvm:vm-9001-disk-0,size=32G"
    printf 'agent: 1\n' >> "$PVE_FAKE/vms/9001.cfg"
    pve_running 9001
    pve_agent 9001
    python3 -c 'import json,sys; print(json.dumps({"exitcode":4,"exited":1,"out-data":open(sys.argv[1]).read()}))' "$report" > "$PVE_FAKE/guest-9001.json"
    as_root "$PVE_MIGRATE" preflight 9001
    echo "$status"
    grep -c 'preflight\] \[--method\] \[C\] \[--json\]' "$PVE_FAKE/calls.log"
)

@test "a guest with no second disk yet passes the host's preflight, and another refusal still blocks" {
    mc_setup
    export STUB_DISKS="$ROOTDISK disk"
    mc_run preflight --method C --json
    [ "$status" -eq 4 ]
    printf '%s\n' "$output" | grep '^{' > "$BATS_TEST_TMPDIR/report"
    [ "$(pve_preflight_of_guest_report "$BATS_TEST_TMPDIR/report" 1)" = "$(printf '0\n1')" ]
    # A root disk Method C can't work with, which only shows if the root's
    # checks still run without a carrier.
    export STUB_PTTYPE_vda=sun
    mc_run preflight --method C --json
    printf '%s\n' "$output" | grep '^{' > "$BATS_TEST_TMPDIR/report"
    [ "$(pve_preflight_of_guest_report "$BATS_TEST_TMPDIR/report" 2)" = "$(printf '4\n1')" ]
}
