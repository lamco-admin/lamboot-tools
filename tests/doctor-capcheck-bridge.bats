#!/usr/bin/env bats
# The capcheck bridge writes the schema's form of a fix (action as an argv
# array, risk beside it) and offers a GRUB step only to a system that GRUB
# manages (T2-18, T5-16).

bats_require_minimum_version 1.5.0
load fixtures/small/diagnose-common/harness

setup() {
    lbt_need jq
    lbt_need python3
    dc_isolate
    BRIDGE="$DC_REPO/lib/lamboot-capcheck-bridge.sh"
}

bridge() {
    bash -c 'source "$1"; printf "%s" "$2" | capcheck_to_findings_jq' _ "$BRIDGE" "$1"
}

# audit ARGV_JSON [RISK]: a failing check whose one action runs ARGV.
audit() {
    jq -nc --argjson argv "$1" --arg risk "${2:-moderate}" \
        '{domains:[{name:"boot",checks:[{name:"boot.cmdline",status:"fail",human:"h",remediation:"r",actions:[{kind:"run_command",argv:$argv,risk:$risk,idempotent:false}]}]}],quirks_matched:[]}'
}

@test "a check's fix is an argv array with its risk beside it, as the schema says" {
    run bridge "$(audit '["update-grub"]')"
    printf '%s' "$output" | jq -e '.[0].remediation | (.action == ["update-grub"]) and .risk == "moderate"' >/dev/null
}

@test "every remediation the bridge writes validates against the envelope schema" {
    local audit='{"domains":[{"name":"boot","checks":[
        {"name":"boot.a","status":"fail","human":"h","remediation":"r","actions":[{"kind":"run_command","argv":["update-grub"],"risk":"safe","idempotent":true}]},
        {"name":"boot.b","status":"error","human":"probe failed"},
        {"name":"boot.c","status":"warn","human":"w","remediation":"r"}]}],
        "quirks_matched":[{"id":"q","severity":"minor","title":"t","one_line":"o","matched_on":"x","doc_url":"u"}]}'
    run bridge "$audit"
    printf '%s' "$output" | jq -e 'all(.[]; .remediation | (has("action") | not) or ((.action | type) == "array" and (.action | length) > 0))' >/dev/null
    printf '%s' "$output" | jq -e 'all(.[]; .remediation | (.risk // "safe") | IN("safe","moderate","destructive"))' >/dev/null
    printf '%s' "$output" | jq -c 'map(.message = (.description // "") | .context = (.evidence // {})) | {schema_version:"v1",tool:"lamboot-doctor",version:"0",toolkit_version:"0",timestamp:"2026-01-01T00:00:00Z",host:"h",run_id:"2026-01-01T00-00-00-abcdef",command:"x",dry_run:false,exit_code:0,summary:{status:"pass",findings_total:length,findings_by_severity:{critical:0,error:0,warning:0,info:0}},findings:.,actions_taken:[],backup_dir:null}' > "$BATS_TEST_TMPDIR/env.json"
    run python3 -I "$DC_REPO/tests/support/jsonschema_lite.py" "$DC_REPO/lib/lamboot-envelope.schema.json" "$BATS_TEST_TMPDIR/env.json"
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
}

@test "the doctor still runs the schema's form of a capcheck fix" {
    dc_recording_stub update-grub
    dc_stub lamboot-repair "exit 0"
    dc_stub lamboot-esp "exit 0"
    dc_doctor_overrides
    dc_driver lamboot-doctor "$DC_OVERRIDES"
    dc_stub lamboot-capcheck "echo '$(audit '["update-grub"]' safe)'"
    dc_canned_diagnose '[]'
    run --separate-stderr env CAPCHECK_BIN_OVERRIDE="$DC_BIN/lamboot-capcheck" lamboot-doctor-driver --auto --json </dev/null
    [ -e "$BATS_TEST_TMPDIR/update-grub.log" ]
}

@test "a GRUB regeneration step is dropped for a system whose bootloader isn't GRUB" {
    run env CAPCHECK_BOOTLOADERS="lamboot,systemd-boot" bash -c 'source "$1"; printf "%s" "$2" | capcheck_to_findings_jq' _ "$BRIDGE" "$(audit '["grub2-mkconfig","-o","/boot/grub2/grub.cfg"]')"
    printf '%s' "$output" | jq -e '.[0].remediation | (has("action") | not) and .command == "" and (.summary | test("GRUB"))' >/dev/null
}

@test "a GRUB regeneration step is kept when GRUB is one of the loaders, or when none is known" {
    run env CAPCHECK_BOOTLOADERS="grub" bash -c 'source "$1"; printf "%s" "$2" | capcheck_to_findings_jq' _ "$BRIDGE" "$(audit '["update-grub"]')"
    printf '%s' "$output" | jq -e '.[0].remediation.action == ["update-grub"]' >/dev/null
    run env CAPCHECK_BOOTLOADERS="" bash -c 'source "$1"; printf "%s" "$2" | capcheck_to_findings_jq' _ "$BRIDGE" "$(audit '["update-grub"]')"
    printf '%s' "$output" | jq -e '.[0].remediation.action == ["update-grub"]' >/dev/null
}

@test "a step that isn't about GRUB is kept whatever the loaders are" {
    run env CAPCHECK_BOOTLOADERS="systemd-boot" bash -c 'source "$1"; printf "%s" "$2" | capcheck_to_findings_jq' _ "$BRIDGE" "$(audit '["apt-get","install","-y","intel-microcode"]')"
    printf '%s' "$output" | jq -e '.[0].remediation.action[0] == "apt-get"' >/dev/null
}

@test "the doctor hands the bridge the loaders diagnose found" {
    dc_recording_stub update-grub
    dc_doctor_overrides
    dc_driver lamboot-doctor "$DC_OVERRIDES"
    dc_stub lamboot-capcheck "echo '$(audit '["update-grub"]' safe)'"
    local layout
    layout=$(jq -nc '{id:"bootloader.layout",category:"bootloader",severity:"info",status:"pass",title:"t",message:"m",context:{loaders:["systemd-boot"]},remediation:{}}')
    dc_canned_diagnose "[$layout]"
    run --separate-stderr env CAPCHECK_BIN_OVERRIDE="$DC_BIN/lamboot-capcheck" lamboot-doctor-driver --auto --json </dev/null
    [ ! -e "$BATS_TEST_TMPDIR/update-grub.log" ]
}
