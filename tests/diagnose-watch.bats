#!/usr/bin/env bats
# lamboot-diagnose --watch scans again and again and prints only what changed
# (D9). A test drives two scans over a fixture that changes between them
# through the hooks the loop calls instead of sleeping, so nothing here waits.

bats_require_minimum_version 1.5.0
load fixtures/small/diagnose-common/harness

setup() {
    lbt_need jq
    lbt_need python3
    dc_isolate
}

# watch_hooks MUTATION_CMD [SCANS]: after each scan the loop calls _watch_sleep,
# which here changes the fixture; it stops after SCANS scans (default 2).
watch_hooks() {
    dc_prepare diagnose-fedora-201
    FX="$BATS_TEST_TMPDIR/fx"
    local mutation="${1//\$FX/$FX}"
    cat >> "$DC_OVERRIDES" <<OVR
WATCH_N=0
_watch_sleep() { WATCH_N=\$((WATCH_N + 1)); $mutation; }
_watch_continue() { [[ \$WATCH_N -lt $((${2:-2} - 1)) ]]; }
_watch_is_terminal() { ${3:-true}; }
OVR
    dc_driver lamboot-diagnose "$DC_OVERRIDES"
}

watch_run() {
    run --separate-stderr lamboot-diagnose-driver --esp "$FX/esp" --category secure_boot --category bootloader --category esp "$@"
}

DB="d719b2cb-3d3a-4596-a3bc-dad00e67656f"

@test "the first scan prints a baseline and a later scan prints only what changed" {
    watch_hooks 'rm -f "$FX"/efivars/db-*; true'
    watch_run --watch=1
    [[ "$output" == *"baseline"* ]]
    [[ "$output" == *"changed"*"secure_boot.db"* ]]
    # the db finding went from pass to error: one line, not the whole list again
    [ "$(printf '%s\n' "$output" | grep -c 'secure_boot.pk')" -eq 0 ]
}

@test "a finding that appears is printed as new, and one that clears as resolved" {
    watch_hooks 'printf "timeout soon\n" > "$FX/esp/loader/loader.conf"; true'
    mkdir -p "$FX/esp/loader"
    watch_run --watch=1
    [[ "$output" == *"new"*"bootloader.loader_conf"* ]]
    watch_hooks 'cp "$FX/db.saved" "$FX/efivars/db-'"$DB"'"; true'
    cp "$FX/efivars/db-$DB" "$FX/db.saved"; rm -f "$FX/efivars/db-$DB"
    watch_run --watch=1
    [[ "$output" == *"resolved"*"secure_boot.db"* ]]
}

@test "a scan where nothing changed prints nothing after the baseline" {
    watch_hooks 'true'
    watch_run --watch=1
    [ "$(printf '%s\n' "$output" | grep -vc 'baseline\|^$')" -eq 0 ]
}

@test "the exit code is that of the last scan" {
    watch_hooks 'rm -f "$FX"/efivars/db-*; true'
    watch_run --watch=1
    [ "$status" -eq 2 ]
    watch_hooks 'true'
    watch_run --watch=1
    [ "$status" -eq 0 ]
}

@test "--json prints one JSON object per change, and a baseline object first" {
    watch_hooks 'rm -f "$FX"/efivars/db-*; true'
    watch_run --watch=1 --json
    printf '%s\n' "$output" | while IFS= read -r l; do printf '%s' "$l" | python3 -I -m json.tool >/dev/null; done
    [ "$(printf '%s\n' "$output" | head -n 1 | jq -r .event)" = "baseline" ]
    printf '%s\n' "$output" | jq -e -s 'any(.[]; .event == "changed" and .id == "secure_boot.db" and .severity == "error" and .previous.status == "pass")' >/dev/null
}

@test "without a terminal and without --json it is a usage error, and a bad interval is too" {
    watch_hooks 'true' 2 false
    run --separate-stderr lamboot-diagnose-driver --watch=1
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"terminal"* ]]
    run --separate-stderr lamboot-diagnose-driver --watch=soon --json
    [ "$status" -eq 1 ]
    run --separate-stderr lamboot-diagnose-driver --watch=0 --json
    [ "$status" -eq 1 ]
}

@test "--watch is in the registry" {
    run "$DC_REPO/tools/lamboot-diagnose" --dump-registry
    echo "$output" | jq -e '[.subcommands[] | select(.name == "scan") | .args[].name] | any(startswith("--watch"))' >/dev/null
}
