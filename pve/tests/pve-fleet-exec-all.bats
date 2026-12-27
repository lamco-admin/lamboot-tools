#!/usr/bin/env bats
# lamboot-pve-fleet exec --all and --jobs (O4, P15): the documented fleet-wide
# doctor run, `exec --all -- lamboot-doctor --dry-run --json`, and N guests at
# once for the read-only operations. exec still takes only a bare lamboot-<name>.

load support/pve-harness

setup() {
    pve_setup_env
    lbt_need jq
    for id in 100 101 102; do
        pve_vm "$id" "bios: ovmf" "name: vm$id" "agent: 1" \
            "hookscript: local:snippets/lamboot-hookscript.pl" \
            "args: -fw_cfg name=opt/lamboot/config,file=$PVE_TEST_STATE/$id.json" "efidisk0: local:$id/vm-$id-disk-0.raw,size=528K"
        echo '{}' > "$PVE_TEST_STATE/$id.json"
    done
    # 100 and 101 run with an agent; 102 is stopped.
    for id in 100 101; do
        pve_running "$id"
        pve_agent "$id"
        cat > "$PVE_FAKE/guest-$id.sh" <<BODY
#!/bin/bash
echo "\$*" >> "$PVE_FAKE/guest-args-$id.log"
echo '{"exitcode":0,"exited":1,"out-data":"ran on $id\n"}'
BODY
        chmod +x "$PVE_FAKE/guest-$id.sh"
    done
}

@test "exec --all runs the tool on every running guest whose agent answers, and skips the others" {
    as_root "$PVE_FLEET" exec --all -- lamboot-doctor --dry-run --json
    [ "$status" -eq 0 ]
    [[ "$output" == *"ran on 100"* && "$output" == *"ran on 101"* ]]
    [ -f "$PVE_FAKE/guest-args-100.log" ] && [ -f "$PVE_FAKE/guest-args-101.log" ]
    [ ! -e "$PVE_FAKE/guest-args-102.log" ]
}

@test "exec --all passes the arguments through as they are" {
    as_root "$PVE_FLEET" exec --all -- lamboot-doctor --dry-run --json
    grep -qF -- 'lamboot-doctor --dry-run --json' "$PVE_FAKE/guest-args-100.log"
}

@test "exec --all labels each guest's output" {
    as_root "$PVE_FLEET" exec --all -- lamboot-doctor --dry-run --json
    [[ "$output" == *"VM 100 (vm100)"* && "$output" == *"VM 101 (vm101)"* ]]
}

@test "exec --all still takes only a bare lamboot tool, so it rejects sh -c" {
    as_root "$PVE_FLEET" exec --all -- sh -c 'id'
    [ "$status" -ne 0 ]
    [[ "$output$stderr" == *"restricted to lamboot-"* ]]
    [ ! -e "$PVE_FAKE/guest-args-100.log" ]
}

@test "exec --all exits 2 when a guest's tool fails, and still runs the others" {
    cat > "$PVE_FAKE/guest-100.sh" <<'BODY'
#!/bin/bash
echo '{"exitcode":2,"exited":1,"out-data":"a critical finding\n"}'
BODY
    as_root "$PVE_FLEET" exec --all -- lamboot-doctor --dry-run --json
    [ "$status" -eq 2 ]
    [[ "$output" == *"ran on 101"* ]]
}

@test "exec --all with nothing to run on is exit 3" {
    rm "$PVE_FAKE/agent-100" "$PVE_FAKE/agent-101"
    as_root "$PVE_FLEET" exec --all -- lamboot-doctor --dry-run
    [ "$status" -eq 3 ]
}

@test "exec --all needs a tool after --, and can't take a VMID as well" {
    as_root "$PVE_FLEET" exec --all
    [ "$status" -eq 1 ]
    as_root "$PVE_FLEET" exec 100 --all -- lamboot-doctor
    [ "$status" -eq 1 ]
}

@test "exec --all writes nothing and never touches power" {
    as_root "$PVE_FLEET" exec --all -- lamboot-doctor --dry-run
    [ -z "$(pve_writes)" ]
    [ ! -e "$PVE_FAKE/power_called" ]
}

@test "--jobs 2 runs two guests at once, --jobs 1 doesn't, and the output order is the same" {
    for id in 100 101; do
        other=$((201 - id))
        cat > "$PVE_FAKE/guest-$id.sh" <<BODY
#!/bin/bash
: > "$PVE_FAKE/g-in-$id"
for _ in \$(seq 20); do [ -e "$PVE_FAKE/g-in-$other" ] && { : > "$PVE_FAKE/g-overlap-$id"; break; }; sleep 0.1; done
echo '{"exitcode":0,"exited":1,"out-data":"ran on $id\n"}'
BODY
    done
    as_root "$PVE_FLEET" exec --all --jobs 1 -- lamboot-doctor
    serial="$output"
    [ ! -e "$PVE_FAKE/g-overlap-100" ]
    rm -f "$PVE_FAKE"/g-in-* "$PVE_FAKE"/g-overlap-*
    as_root "$PVE_FLEET" exec --all --jobs 2 -- lamboot-doctor
    [ -e "$PVE_FAKE/g-overlap-100" ] || [ -e "$PVE_FAKE/g-overlap-101" ]
    [ "$serial" = "$output" ]
}

@test "verify --all --jobs 2 reports the same findings as --jobs 1" {
    for id in 100 101; do
        cat > "$PVE_FAKE/guest-$id.sh" <<BODY
#!/bin/bash
echo '{"exitcode":0,"exited":1,"out-data":"all checks passed\n"}'
BODY
    done
    as_root "$PVE_FLEET" verify --all --json --jobs 1
    one="$(printf '%s' "$output" | jq -c '[.findings[] | {id, status}]')"
    as_root "$PVE_FLEET" verify --all --json --jobs 2
    [ "$one" = "$(printf '%s' "$output" | jq -c '[.findings[] | {id, status}]')" ]
    [ "$(printf '%s' "$one" | jq 'length')" -eq 2 ]
}

@test "the sample doctor timer runs the documented fleet form, report-only" {
    f="$PVE_REPO/pve/samples/lamboot-doctor-fleet.service"
    grep -q '^ExecStart=.*lamboot-pve-fleet exec --all -- lamboot-doctor --dry-run --json' "$f"
    [ -f "$PVE_REPO/pve/samples/lamboot-doctor-fleet.timer" ]
    grep -q '^Unit=lamboot-doctor-fleet.service' "$PVE_REPO/pve/samples/lamboot-doctor-fleet.timer"
    ! grep -qE -- '--auto|--yes' "$f"
}

# answers ID BODY: what `qm guest exec` does for one guest.
answers() { printf '#!/bin/bash\n%s\n' "$2" > "$PVE_FAKE/guest-$1.sh"; chmod +x "$PVE_FAKE/guest-$1.sh"; }

@test "exec passes on the guest's stderr beside its stdout, and keeps stdout clean" {
    answers 100 'echo "{\"exitcode\":3,\"exited\":1,\"out-data\":\"out\\n\",\"err-data\":\"why it failed\\n\"}"'
    as_root "$PVE_FLEET" exec 100 -- lamboot-inspect summary
    [ "$status" -eq 3 ]
    [ "$output" = out ]
    [[ "$stderr" == *"why it failed"* ]]
    as_root "$PVE_FLEET" exec --all -- lamboot-inspect summary
    [[ "$stderr" == *"why it failed"* ]]
}

# The real qm exits 0 with the pid alone for a command still running.
@test "exec and verify say why there is no result: still running, and no agent" {
    answers 100 'echo "{\"pid\":42}"'
    as_root "$PVE_FLEET" exec 100 -- lamboot-inspect summary
    [ "$status" -eq 124 ]
    [[ "$stderr" == *"still running in the guest after 60 seconds"* ]]
    as_root "$PVE_FLEET" verify 100
    [ "$status" -eq 2 ]
    [[ "$output$stderr" == *"still running in the guest after 60 seconds, so there is no result"* ]]
    answers 100 'echo "QEMU guest agent is not running" >&2; exit 255'
    as_root "$PVE_FLEET" exec 100 -- lamboot-inspect summary
    [ "$status" -eq 70 ]
    [[ "$stderr" == *"QEMU guest agent is not running"* ]]
}
