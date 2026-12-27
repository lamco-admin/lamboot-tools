#!/usr/bin/env bats
# Bridge translation tests — capcheck audit JSON into doctor-shaped findings.

setup() {
    lbt_need jq
    AUDIT='{"domains":[{"name":"secure-boot","checks":[
        {"name":"secure-boot.state","status":"warn","human":"Secure Boot is DISABLED.","remediation":"Enable it"},
        {"name":"secure-boot.keys","status":"pass","human":"Keys present"}]}],
        "quirks_matched":[{"id":"q35-shpchp","severity":"minor","title":"t","one_line":"o","matched_on":"x","doc_url":"https://example.invalid/q"}]}'
}

@test "bridge: a check finding's doc_url is the page that documents its id (its own page, or the family page for a check the table doesn't list)" {
    export LAMBOOT_LIB_DIR="$BATS_TEST_DIRNAME/../lib"
    run bash -c 'source "$3"; source "$1"; printf "%s" "$2" | capcheck_to_findings_jq' _ \
        "$BATS_TEST_DIRNAME/../lib/lamboot-capcheck-bridge.sh" "$AUDIT" "$LAMBOOT_LIB_DIR/lamboot-toolkit-lib.sh"
    [ "$status" -eq 0 ]
    url=$(printf '%s' "$output" | jq -r '.[] | select(.id | startswith("capcheck.domain.")) | .remediation.doc_url')
    [ "$url" = "https://lamco.ai/products/lamboot-tools/findings/capcheck.domain.secure-boot.state/" ]
    local novel='{"domains":[{"name":"secure-boot","checks":[{"name":"secure-boot.a-check-from-a-newer-capcheck","status":"fail","human":"h"}]}],"quirks_matched":[]}'
    run bash -c 'source "$3"; source "$1"; printf "%s" "$2" | capcheck_to_findings_jq' _ \
        "$BATS_TEST_DIRNAME/../lib/lamboot-capcheck-bridge.sh" "$novel" "$LAMBOOT_LIB_DIR/lamboot-toolkit-lib.sh"
    [ "$(printf '%s' "$output" | jq -r '.[0].remediation.doc_url')" = "https://lamco.ai/products/lamboot-tools/findings/capcheck.domain.DOMAIN.CHECK/" ]
}

@test "bridge: a quirk keeps the doc_url capcheck's database gave it" {
    export LAMBOOT_LIB_DIR="$BATS_TEST_DIRNAME/../lib"
    run bash -c 'source "$3"; source "$1"; printf "%s" "$2" | capcheck_to_findings_jq' _ \
        "$BATS_TEST_DIRNAME/../lib/lamboot-capcheck-bridge.sh" "$AUDIT" "$LAMBOOT_LIB_DIR/lamboot-toolkit-lib.sh"
    [ "$status" -eq 0 ]
    [ "$(printf '%s' "$output" | jq -r '.[] | select(.id | startswith("capcheck.quirk.")) | .remediation.doc_url')" = "https://example.invalid/q" ]
}

@test "bridge: without the library a check finding's doc_url is empty and the output is still valid JSON" {
    run bash -c 'source "$1"; printf "%s" "$2" | capcheck_to_findings_jq' _ \
        "$BATS_TEST_DIRNAME/../lib/lamboot-capcheck-bridge.sh" "$AUDIT"
    [ "$status" -eq 0 ]
    [ "$(printf '%s' "$output" | jq -r '.[] | select(.id | startswith("capcheck.domain.")) | .remediation.doc_url')" = "" ]
}

@test "bridge: only warn and fail checks and the matched quirk become findings" {
    run bash -c 'source "$1"; printf "%s" "$2" | capcheck_to_findings_jq' _ \
        "$BATS_TEST_DIRNAME/../lib/lamboot-capcheck-bridge.sh" "$AUDIT"
    [ "$status" -eq 0 ]
    ids=$(printf '%s' "$output" | jq -r '[.[].id] | join(",")')
    [ "$ids" = "capcheck.domain.secure-boot.state,capcheck.quirk.q35-shpchp" ]
}

bridge() {
    bash -c 'source "$1"; printf "%s" "$2" | capcheck_to_findings_jq' _ "$BATS_TEST_DIRNAME/../lib/lamboot-capcheck-bridge.sh" "$1"
}

@test "bridge: a check whose probe errored becomes an error finding with nothing to run (T5-16)" {
    local audit='{"domains":[{"name":"tpm","checks":[{"name":"tpm.state","status":"error","human":"probe failed","actions":[{"kind":"run_command","argv":["rm","-rf","/"],"risk":"safe","idempotent":true}]}]}],"quirks_matched":[]}'
    run bridge "$audit"
    [ "$status" -eq 0 ]
    printf '%s' "$output" | jq -e '.[0] | .severity == "error" and .status == "fail" and .remediation.command == "" and (.remediation.action == null)' >/dev/null
}

@test "bridge: a low quirk is info, a minor one a warning, and a critical one critical (T2-18)" {
    local audit='{"domains":[],"quirks_matched":[
        {"id":"a","severity":"low","title":"t","one_line":"o","matched_on":"x","doc_url":"u"},
        {"id":"b","severity":"minor","title":"t","one_line":"o","matched_on":"x","doc_url":"u"},
        {"id":"c","severity":"critical","title":"t","one_line":"o","matched_on":"x","doc_url":"u"}]}'
    run bridge "$audit"
    printf '%s' "$output" | jq -e '[.[].severity] == ["info","warning","critical"]' >/dev/null
}

@test "bridge: the chosen action keeps its argv as an array, quotes and spaces included" {
    local argv='["grub2-mkconfig","-o","/boot/it'"'"'s a \"cfg\""]'
    local audit
    audit=$(jq -nc --argjson argv "$argv" '{domains:[{name:"boot",checks:[{name:"boot.cfg",status:"fail",human:"h",actions:[{kind:"run_command",argv:$argv,risk:"safe",idempotent:true}]}]}],quirks_matched:[]}')
    run bridge "$audit"
    printf '%s' "$output" | jq -e --argjson argv "$argv" '.[0].remediation | .action == $argv and .risk == "safe"' >/dev/null
}

@test "bridge: with an offline target and no mounted root, nothing is audited (T2-18)" {
    printf '#!/bin/bash\necho called >> "%s/capcheck.calls"\necho "{}"\n' "$BATS_TEST_TMPDIR" > "$BATS_TEST_TMPDIR/fake-capcheck"
    chmod 700 "$BATS_TEST_TMPDIR/fake-capcheck"
    run bash -c 'export CAPCHECK_BIN_OVERRIDE="$2"; source "$3/lamboot-toolkit-lib.sh"; source "$1"; LAMBOOT_OFFLINE_DISK=/dev/x; capcheck_run_audit' _ \
        "$BATS_TEST_DIRNAME/../lib/lamboot-capcheck-bridge.sh" "$BATS_TEST_TMPDIR/fake-capcheck" "$BATS_TEST_DIRNAME/../lib"
    [ "$status" -ne 0 ]
    [ ! -e "$BATS_TEST_TMPDIR/capcheck.calls" ]
}

@test "bridge: with a mounted offline root the audit is pointed at it" {
    printf '#!/bin/bash\necho "$*" >> "%s/capcheck.calls"\necho "{}"\n' "$BATS_TEST_TMPDIR" > "$BATS_TEST_TMPDIR/fake-capcheck"
    chmod 700 "$BATS_TEST_TMPDIR/fake-capcheck"
    run bash -c 'export CAPCHECK_BIN_OVERRIDE="$2"; source "$3/lamboot-toolkit-lib.sh"; source "$1"; LAMBOOT_OFFLINE_DISK=/dev/x; LAMBOOT_OFFLINE_MOUNT=/mnt/t; capcheck_run_audit' _ \
        "$BATS_TEST_DIRNAME/../lib/lamboot-capcheck-bridge.sh" "$BATS_TEST_TMPDIR/fake-capcheck" "$BATS_TEST_DIRNAME/../lib"
    [ "$status" -eq 0 ]
    grep -qx -e '--target-root /mnt/t --json audit' "$BATS_TEST_TMPDIR/capcheck.calls"
}

@test "bridge: an override in a directory other users can write is refused, with no fallback to PATH" {
    [ "$(id -u)" -ne 0 ] || skip "root owns everything"
    mkdir -p "$BATS_TEST_TMPDIR/open" "$BATS_TEST_TMPDIR/path"
    chmod 777 "$BATS_TEST_TMPDIR/open"
    printf '#!/bin/bash\necho {}\n' > "$BATS_TEST_TMPDIR/open/cc"; chmod 755 "$BATS_TEST_TMPDIR/open/cc"
    printf '#!/bin/bash\necho {}\n' > "$BATS_TEST_TMPDIR/path/lamboot-capcheck"; chmod 755 "$BATS_TEST_TMPDIR/path/lamboot-capcheck"
    run bash -c 'export CAPCHECK_BIN_OVERRIDE="$2" PATH="$3:$PATH"; source "$4/lamboot-toolkit-lib.sh"; source "$1"; capcheck_available' _ \
        "$BATS_TEST_DIRNAME/../lib/lamboot-capcheck-bridge.sh" "$BATS_TEST_TMPDIR/open/cc" "$BATS_TEST_TMPDIR/path" "$BATS_TEST_DIRNAME/../lib"
    [ "$status" -ne 0 ]
}
