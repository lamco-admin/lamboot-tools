#!/usr/bin/env bats
# lamboot-pve-migrate run VMID... (P6b, decision row 38): a sequencer over the
# steps this tool may take (snapshot, prep-uefi, the guest's conversion through
# the guest agent, finalize-uefi). It stops with exact instructions at every
# power transition and continues with --resume. --manage-power lets it stop
# and start the VM itself: off by default, a typed word per VM that no flag
# answers, refused with --auto, and its power calls go through a second
# wrapper that exists only for this flag.

load support/pve-harness

setup() {
    pve_setup_env
    lbt_need jq
    cat > "$PVE_FAKE/storages.txt" <<'TXT'
Name             Type     Status           Total            Used       Available        %
local-lvm     lvmthin     active        98497780        13457192        80091492   13.66%
TXT
    pve_vm_bios 9001 legacy "" "local-lvm:vm-9001-disk-0,size=32G"
    printf 'agent: 1\n' >> "$PVE_FAKE/vms/9001.cfg"
    pve_running 9001
    pve_agent 9001
    GUESTLOG="$PVE_FAKE/guest-calls.log"
    cat > "$PVE_FAKE/guest-9001.sh" <<BODY
#!/bin/bash
echo "\$*" >> "$GUESTLOG"
echo '{"exitcode":0,"exited":1,"out-data":"done\n"}'
BODY
    chmod +x "$PVE_FAKE/guest-9001.sh"
}

state() { jq -r ".$1" "$PVE_TEST_MSTATE/9001.json"; }
power_log() { cat "$PVE_FAKE/power.log" 2>/dev/null || true; }

# the operator stops the guest by hand
operator_stops() { echo stopped > "$PVE_FAKE/vms/9001.state"; }
operator_starts() { echo running > "$PVE_FAKE/vms/9001.state"; }

@test "run without --manage-power issues no power verb and stops with the instruction" {
    as_root "$PVE_MIGRATE" run 9001 --yes
    [ "$status" -eq 2 ]
    [ ! -e "$PVE_FAKE/power_called" ]
    ! grep -qE '^qm \[(start|stop|shutdown|reset|reboot)\]' "$PVE_FAKE/calls.log"
    [[ "$output$stderr" == *"qm shutdown 9001"* ]]
    [[ "$output$stderr" == *"lamboot-pve-migrate run 9001 --resume"* ]]
    [ "$(state step)" = poweroff ]
}

@test "run does the allowed steps before it stops: snapshot, the ESP disk, the guest conversion" {
    as_root "$PVE_MIGRATE" run 9001 --yes
    pve_writes | grep -q '\[snapshot\] \[9001\] \[pre_uefi_migration\]'
    pve_writes | grep -q '\[set\] \[9001\] \[--scsi7\] \[local-lvm:1\]'
    grep -q 'lamboot-migrate to-uefi --method C --esp-disk /dev/disk/by-id/scsi-0QEMU_QEMU_HARDDISK_drive-scsi7 --yes' "$GUESTLOG"
    ! pve_writes | grep -q -- '--bios'
}

@test "--resume continues from the recorded step: finalize, then stops at the power-on" {
    as_root "$PVE_MIGRATE" run 9001 --yes
    operator_stops
    as_root "$PVE_MIGRATE" run 9001 --resume --yes
    [ "$status" -eq 2 ]
    pve_writes | grep -q '\[set\] \[9001\] \[--bios\] \[ovmf\]'
    [[ "$output$stderr" == *"qm start 9001"* ]]
    [ "$(state step)" = poweron ]
}

@test "--resume after the operator starts the guest verifies it and finishes" {
    as_root "$PVE_MIGRATE" run 9001 --yes
    operator_stops
    as_root "$PVE_MIGRATE" run 9001 --resume --yes
    operator_starts
    as_root "$PVE_MIGRATE" run 9001 --resume --yes --json
    [ "$status" -eq 0 ]
    grep -q 'lamboot-diagnose' "$GUESTLOG"
    [ ! -e "$PVE_TEST_MSTATE/9001.json" ]
    [ -e "$PVE_TEST_MSTATE/9001.done.json" ]
    [ "$(printf '%s' "$output" | jq -r '.findings[] | select(.id == "pve_migrate.run.done") | .status')" = pass ]
}

@test "the whole run, by the operator's hand, issues no power verb at all" {
    as_root "$PVE_MIGRATE" run 9001 --yes
    operator_stops
    as_root "$PVE_MIGRATE" run 9001 --resume --yes
    operator_starts
    as_root "$PVE_MIGRATE" run 9001 --resume --yes
    [ ! -e "$PVE_FAKE/power_called" ]
    ! grep -qE '^qm \[(start|stop|shutdown|reset|reboot)\]' "$PVE_FAKE/calls.log"
}

@test "--resume refuses a state file that belongs to another VM, and changes nothing" {
    pve_vm_bios 9002 other "" "local-lvm:vm-9002-disk-0,size=32G"
    printf 'agent: 1\n' >> "$PVE_FAKE/vms/9002.cfg"
    as_root "$PVE_MIGRATE" run 9001 --yes
    cp "$PVE_TEST_MSTATE/9001.json" "$PVE_TEST_MSTATE/9002.json"
    : > "$PVE_FAKE/calls.log"
    as_root "$PVE_MIGRATE" run 9002 --resume --yes
    [ "$status" -eq 7 ]
    [[ "$output$stderr" == *"belongs to VM 9001"* ]]
    [ -z "$(pve_writes)" ]
}

@test "--resume with no run in progress is a prerequisite error" {
    as_root "$PVE_MIGRATE" run 9001 --resume --yes
    [ "$status" -eq 7 ]
}

@test "run on a VM with a run in progress says to resume, and touches nothing" {
    as_root "$PVE_MIGRATE" run 9001 --yes
    : > "$PVE_FAKE/calls.log"
    as_root "$PVE_MIGRATE" run 9001 --yes
    [ "$status" -eq 4 ]
    [[ "$output$stderr" == *"--resume"* ]]
    [ -z "$(pve_writes)" ]
}

@test "run asks for the named operation: --yes answers, nothing typed declines" {
    as_root_in "" "$PVE_MIGRATE" run 9001
    [ "$status" -eq 5 ]
    [ -z "$(pve_writes)" ]
    as_root_in "convert" "$PVE_MIGRATE" run 9001
    [ "$status" -eq 2 ]
    [ -n "$(pve_writes)" ]
}

@test "run --dry-run prints the plan and changes nothing, state included" {
    as_root "$PVE_MIGRATE" run 9001 --dry-run
    [ "$status" -eq 0 ]
    [ -z "$(pve_writes | grep -v DRY)" ]
    [ ! -e "$PVE_TEST_MSTATE/9001.json" ]
    [[ "$output$stderr" == *"DRY-RUN"* ]]
}

@test "run stops at the first blocker: a preflight failure leaves the VM untouched" {
    pve_vm_bios 9003 raw "" "local:9003/vm-9003-disk-0.raw,size=32G"
    as_root "$PVE_MIGRATE" run 9003 --yes
    [ "$status" -eq 4 ]
    [ -z "$(pve_writes)" ]
    [ ! -e "$PVE_TEST_MSTATE/9003.json" ]
}

@test "with no agent the run stops with the manual command and --guest-done resumes" {
    rm "$PVE_FAKE/agent-9001"
    as_root "$PVE_MIGRATE" run 9001 --yes
    [ "$status" -eq 2 ]
    [[ "$output$stderr" == *"sudo lamboot-migrate to-uefi --method C --esp-disk /dev/disk/by-id/scsi-0QEMU_QEMU_HARDDISK_drive-scsi7"* ]]
    [ "$(state step)" = convert ]
    as_root "$PVE_MIGRATE" run 9001 --resume --yes --guest-done
    [ "$(state step)" = poweroff ]
}

@test "a failing guest conversion stops the run at that step, with the guest's exit code" {
    cat > "$PVE_FAKE/guest-9001.sh" <<'BODY'
#!/bin/bash
case "$*" in
    *to-uefi*) echo '{"exitcode":4,"exited":1,"out-data":"refused"}' ;;
    *) echo '{"exitcode":0,"exited":1,"out-data":"ok"}' ;;
esac
BODY
    as_root "$PVE_MIGRATE" run 9001 --yes
    [ "$status" -eq 1 ]
    [ "$(state step)" = convert ]
    ! pve_writes | grep -q -- '--bios'
}

# The guest agent's answer to to-uefi, and success for every other call.
guest_answers() {
    printf '#!/bin/bash\ncase "$*" in *to-uefi*) echo '\''%s'\'' ;; *) echo '\''{"exitcode":0,"exited":1}'\'' ;; esac\n' "$1" > "$PVE_FAKE/guest-9001.sh"
}

@test "a conversion still running at the time limit isn't taken for a finished one" {
    guest_answers '{"pid":4711}'
    : > "$PVE_FAKE/allow_power"
    as_root_in "power-9001" "$PVE_MIGRATE" run 9001 --yes --manage-power
    [ "$status" -eq 2 ]
    [ -z "$(power_log)" ]
    [ "$(state step)" = convert ]
    [[ "$output$stderr" == *"--resume --guest-done"* ]]
}

@test "a conversion ended by a signal is a failure" {
    guest_answers '{"exited":1,"signal":9}'
    as_root "$PVE_MIGRATE" run 9001 --yes
    [ "$status" -eq 1 ]
    [ "$(state step)" = convert ]
}

@test "to-uefi's exit 2 is a converted guest: --resume goes on and doesn't convert again" {
    guest_answers '{"exitcode":2,"exited":1,"out-data":"something is left"}'
    as_root "$PVE_MIGRATE" run 9001 --yes
    [ "$status" -eq 2 ]
    [ "$(state step)" = poweroff ]
    [[ "$output$stderr" == *"something is left"* ]]
    operator_stops
    : > "$PVE_FAKE/calls.log"
    as_root "$PVE_MIGRATE" run 9001 --resume --yes
    ! grep -q 'to-uefi' "$PVE_FAKE/calls.log"
    pve_writes | grep -q -- '\[--bios\] \[ovmf\]'
}

@test "to-uefi's exit 3, already UEFI, goes on to the verification" {
    guest_answers '{"exitcode":3,"exited":1}'
    as_root "$PVE_MIGRATE" run 9001 --yes
    [ "$status" -eq 0 ]
    [ -e "$PVE_TEST_MSTATE/9001.done.json" ]
}

@test "a guest the agent can't start lamboot-migrate in: the failure says to look for lamboot-tools" {
    printf '#!/bin/bash\ncase "$*" in *to-uefi*) exit 255 ;; *) echo '\''{"exitcode":0,"exited":1}'\'' ;; esac\n' > "$PVE_FAKE/guest-9001.sh"
    as_root "$PVE_MIGRATE" run 9001 --yes
    [ "$status" -eq 1 ]
    [[ "$output$stderr" == *"is lamboot-tools installed in the guest"* ]]
}

@test "rollback forgets an unfinished run, so run starts from the beginning" {
    as_root "$PVE_MIGRATE" run 9001 --yes
    operator_stops
    as_root "$PVE_MIGRATE" rollback 9001 --yes
    [ "$status" -eq 0 ]
    [ ! -e "$PVE_TEST_MSTATE/9001.json" ]
}

@test "--manage-power never tells the operator to do what the run then does itself" {
    : > "$PVE_FAKE/allow_power"
    as_root_in "power-9001" "$PVE_MIGRATE" run 9001 --yes --manage-power --json
    [ "$status" -eq 0 ]
    [[ "$output$stderr" != *"Start the VM yourself"* ]]
    [[ "$output$stderr" != *"Inside the guest run"* ]]
}

@test "a stopped guest at the convert step: the instruction is to start it, no power verb" {
    as_root "$PVE_MIGRATE" run 9001 --yes
    operator_stops
    rm "$PVE_TEST_MSTATE/9001.json"
    # a fresh run on a stopped guest stops before the conversion
    pve_vm_bios 9004 stopped "" "local-lvm:vm-9004-disk-0,size=32G"
    printf 'agent: 1\n' >> "$PVE_FAKE/vms/9004.cfg"
    as_root "$PVE_MIGRATE" run 9004 --yes
    [ "$status" -eq 2 ]
    [[ "$output$stderr" == *"qm start 9004"* ]]
    [ ! -e "$PVE_FAKE/power_called" ]
}

# ── --manage-power ───────────────────────────────────────────────────────────

@test "--manage-power: with the typed word the run stops and starts the VM, and the verbs are exactly those" {
    : > "$PVE_FAKE/allow_power"
    as_root_in "power-9001" "$PVE_MIGRATE" run 9001 --yes --manage-power
    [ "$status" -eq 0 ]
    [ "$(power_log)" = "$(printf 'shutdown 9001 9001 --timeout 180\nstart 9001 9001')" ] || [ "$(power_log | awk '{print $1}' | tr '\n' ' ')" = "shutdown start " ]
    grep -q '^qm \[shutdown\] \[9001\] \[--timeout\] \[180\]$' "$PVE_FAKE/calls.log"
    grep -q '^qm \[start\] \[9001\]$' "$PVE_FAKE/calls.log"
    [ "$(grep -cE '^qm \[(start|stop|shutdown|reset|reboot|suspend|resume)\]' "$PVE_FAKE/calls.log")" -eq 2 ]
    [ -e "$PVE_TEST_MSTATE/9001.done.json" ]
}

@test "--manage-power: the shutdown comes only after the typed word, and before finalize" {
    : > "$PVE_FAKE/allow_power"
    as_root_in "power-9001" "$PVE_MIGRATE" run 9001 --yes --manage-power
    shutdown_line="$(grep -n '^qm \[shutdown\]' "$PVE_FAKE/calls.log" | cut -d: -f1)"
    finalize_line="$(grep -n -- '\[--bios\] \[ovmf\]' "$PVE_FAKE/calls.log" | cut -d: -f1)"
    start_line="$(grep -n '^qm \[start\]' "$PVE_FAKE/calls.log" | cut -d: -f1)"
    [ "$shutdown_line" -lt "$finalize_line" ]
    [ "$finalize_line" -lt "$start_line" ]
}

@test "--manage-power: --yes doesn't answer the typed word" {
    : > "$PVE_FAKE/allow_power"
    as_root "$PVE_MIGRATE" run 9001 --yes --manage-power
    [ "$status" -ne 0 ]
    [ -z "$(power_log)" ]
    ! grep -qE '^qm \[(start|shutdown)\]' "$PVE_FAKE/calls.log"
}

@test "--manage-power: a wrong word means no power verb and the run stops at that step" {
    : > "$PVE_FAKE/allow_power"
    as_root_in "yes" "$PVE_MIGRATE" run 9001 --yes --manage-power
    [ "$status" -eq 5 ]
    [ -z "$(power_log)" ]
    [ "$(state step)" = poweroff ]
}

@test "--manage-power is refused together with --auto" {
    : > "$PVE_FAKE/allow_power"
    as_root "$PVE_MIGRATE" run 9001 --auto --manage-power
    [ "$status" -eq 1 ]
    [ -z "$(pve_writes)" ]
    [ -z "$(power_log)" ]
}

@test "--manage-power belongs to run alone: every other subcommand refuses it" {
    for sub in snapshot prep-uefi finalize-uefi rollback preflight; do
        as_root "$PVE_MIGRATE" "$sub" 9001 --manage-power
        [ "$status" -eq 1 ]
    done
    [ ! -e "$PVE_FAKE/power_called" ]
}

@test "--manage-power --dry-run asks nothing, prints the plan and issues nothing" {
    : > "$PVE_FAKE/allow_power"
    as_root "$PVE_MIGRATE" run 9001 --manage-power --dry-run
    [ "$status" -eq 0 ]
    [ -z "$(power_log)" ]
    [[ "$output$stderr" == *"power-9001"* ]]
}

@test "--manage-power: a shutdown that doesn't finish stops the run with the instruction, and never escalates to qm stop" {
    : > "$PVE_FAKE/allow_power"
    : > "$PVE_FAKE/shutdown_hangs"
    as_root_in "power-9001" "$PVE_MIGRATE" run 9001 --yes --manage-power
    [ "$status" -eq 2 ]
    ! grep -qE '^qm \[(stop|reset|reboot)\]' "$PVE_FAKE/calls.log"
    [ "$(state step)" = poweroff ]
}

@test "--manage-power: one typed word covers one VM, not the next one" {
    : > "$PVE_FAKE/allow_power"
    pve_vm_bios 9002 second "" "local-lvm:vm-9002-disk-0,size=32G"
    printf 'agent: 1\n' >> "$PVE_FAKE/vms/9002.cfg"
    pve_running 9002; pve_agent 9002
    cp "$PVE_FAKE/guest-9001.sh" "$PVE_FAKE/guest-9002.sh"
    as_root_in "power-9001" "$PVE_MIGRATE" run 9001 9002 --yes --manage-power
    grep -q '^qm \[shutdown\] \[9001\]' "$PVE_FAKE/calls.log"
    ! grep -q '^qm \[shutdown\] \[9002\]' "$PVE_FAKE/calls.log"
}

# ── the proof that power verbs exist only behind the flag ───────────────────

@test "static: the power wrapper exists in lamboot-pve-migrate only, and is called only from run's steps" {
    ! grep -q 'pve_qm_power' "$PVE_REPO/pve/tools/lamboot-pve-setup"
    ! grep -q 'pve_qm_power' "$PVE_REPO/pve/tools/lamboot-pve-fleet"
    # the definition, then calls only inside the run_* functions
    awk '/^[a-z_]+\(\) *\{/ { fn = $1 } /pve_qm_power / && !/^#/ && !/^pve_qm_power\(\)/ { print fn }' "$PVE_REPO/pve/tools/lamboot-pve-migrate" | sort -u | grep -v '^pve_qm_power()$' > "$BATS_TEST_TMPDIR/callers"
    [ "$(cat "$BATS_TEST_TMPDIR/callers")" = "run_vm()" ]
    # and run_vm is reached from do_run alone
    awk '/^[a-z_]+\(\) *\{/ { fn = $1 } /run_vm "\$vmid"/ && !/^#/ { print fn }' "$PVE_REPO/pve/tools/lamboot-pve-migrate" | sort -u > "$BATS_TEST_TMPDIR/callers2"
    [ "$(cat "$BATS_TEST_TMPDIR/callers2")" = "do_run()" ]
}

@test "static: the wrapper runs start and shutdown only, and only for a VM whose typed word was given" {
    bash -c 'source "$1"; PVE_POWER_VMID=""; OPT_MANAGE_POWER=1; pve_qm_power 9001 start' _ "$PVE_MIGRATE" 2>&1 | grep -q "wasn't confirmed"
    for verb in stop reset reboot suspend resume destroy migrate unlock clone template; do
        run bash -c 'source "$1"; PVE_POWER_VMID=9001; OPT_MANAGE_POWER=1; pve_qm_power 9001 "$2"' _ "$PVE_MIGRATE" "$verb"
        [ "$status" -ne 0 ]
        [[ "$output" == *"start and shutdown only"* ]]
    done
    [ ! -e "$PVE_FAKE/power_called" ]
}

@test "static: pve_qm_write still refuses every power verb, including start and shutdown" {
    for verb in start shutdown stop reset reboot; do
        run bash -c 'source "$1"; pve_qm_write 9001 "$2"' _ "$PVE_MIGRATE" "$verb"
        [ "$status" -ne 0 ]
        [[ "$output" == *"never run 'qm $verb'"* ]]
    done
}

@test "static: the tool has exactly two places that run qm with a verb variable, one per wrapper" {
    n="$(grep -cE '^[[:space:]]+qm "\$verb"' "$PVE_REPO/pve/tools/lamboot-pve-migrate")"
    [ "$n" -eq 2 ]
    [ "$(grep -cE '^[[:space:]]+qm "\$verb"' "$PVE_REPO/pve/tools/lamboot-pve-setup")" -eq 1 ]
    [ "$(grep -cE '^[[:space:]]+qm "\$verb"' "$PVE_REPO/pve/tools/lamboot-pve-fleet")" -eq 1 ]
}

@test "a run that isn't confirmed is reported as a refusal, at either question (LABT-01)" {
    as_root_in "" "$PVE_MIGRATE" run 9001
    [ "$status" -eq 5 ]
    [[ "$stderr$output" == *"status: fail"* ]]
    : > "$PVE_FAKE/allow_power"
    as_root_in "no" "$PVE_MIGRATE" run 9001 --yes --manage-power
    [ "$status" -eq 5 ]
    [[ "$stderr$output" == *"status: fail"* ]]
}

@test "a guest with an older lamboot-tools: preflight, audit and run say to update it, and nothing changes" {
    echo 0.9.2 > "$PVE_FAKE/tools-9001"
    as_root "$PVE_MIGRATE" run 9001 --yes
    [ "$status" -eq 4 ]
    [[ "$output$stderr" == *"has lamboot-tools 0.9.2: update it there to 0.10.0"* ]]
    [ -z "$(pve_writes)" ]
    as_root "$PVE_MIGRATE" preflight 9001
    [ "$status" -eq 4 ]
    as_root "$PVE_REPO/pve/tools/lamboot-pve-fleet" audit --json
    [[ "$(printf '%s' "$output" | jq -r '.vms[] | select(.vmid == 9001) | .reason')" == *"update it there to 0.10.0"* ]]
}

@test "a guest without lamboot-tools is refused before anything is changed" {
    printf 'not json' > "$PVE_FAKE/guest-9001.json"
    echo "" > "$PVE_FAKE/tools-9001"
    as_root "$PVE_MIGRATE" run 9001 --yes
    [ "$status" -eq 4 ]
    [[ "$output$stderr" == *"install lamboot-tools 0.10.0"* ]]
    [ -z "$(pve_writes)" ]
}

@test "a stopped guest is checked before anything is changed: run waits for it to run" {
    operator_stops
    as_root "$PVE_MIGRATE" run 9001 --yes
    [ "$status" -eq 2 ]
    [ -z "$(pve_writes)" ]
    [ ! -e "$PVE_TEST_MSTATE/9001.json" ]
    [[ "$output$stderr" == *"qm start 9001"* ]]
}

@test "a guest that doesn't come up after the switch: the run ends and names rollback" {
    : > "$PVE_FAKE/allow_power"
    printf '#!/bin/bash\ncase "$*" in *to-uefi*) rm -f "%s/agent-9001" ;; esac\necho '\''{"exitcode":0,"exited":1}'\''\n' "$PVE_FAKE" > "$PVE_FAKE/guest-9001.sh"
    LAMBOOT_PVE_WAIT_TRIES=2 LAMBOOT_PVE_POLL_INTERVAL=0 as_root_in "power-9001" "$PVE_MIGRATE" run 9001 --yes --manage-power
    [ "$status" -eq 2 ]
    [[ "$output$stderr" == *"qm stop 9001"* ]]
    [[ "$output$stderr" == *"lamboot-pve-migrate rollback 9001"* ]]
}

@test "a guest whose /boot is on a disk the firmware won't read is refused" {
    guest_answers='{"exitcode":0,"exited":1,"out-data":"drive-scsi0\ndrive-scsi12\n"}'
    printf '#!/bin/bash\ncase "$*" in *lsblk*) echo '\''%s'\'' ;; *) echo '\''{"exitcode":0,"exited":1}'\'' ;; esac\n' "$guest_answers" > "$PVE_FAKE/guest-9001.sh"
    as_root "$PVE_MIGRATE" run 9001 --yes
    [ "$status" -eq 4 ]
    [[ "$output$stderr" == *"/boot is on scsi12"* ]]
    [ -z "$(pve_writes)" ]
}
