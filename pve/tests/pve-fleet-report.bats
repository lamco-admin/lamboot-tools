#!/usr/bin/env bats
# lamboot-pve-fleet report --format prom|csv|json (P10): the output modes the
# fleet spec and the man page promise. The tool writes text; it sends nothing.
# prom_parse.py is a strict parser of the Prometheus text format, so these
# tests fail on anything a scraper or node_exporter's textfile collector
# would reject.

load support/pve-harness

setup() {
    pve_setup_env
    lbt_need jq
    PROM="$BATS_TEST_DIRNAME/support/prom_parse.py"
    pve_vm_fixture 9001 9001
    pve_vm_bios 100 legacy-web "prod;web"
    pve_vm_bios 101 'a,"b"' ""
    pve_vm 102 "bios: ovmf" "name: =HYPERLINK(1)" "efidisk0: local:102/vm-102-disk-0.raw,size=528K"
}

@test "report --format prom parses as the text exposition format" {
    as_root "$PVE_FLEET" report --format prom
    [ "$status" -eq 0 ]
    printf '%s\n' "$output" > "$BATS_TEST_TMPDIR/r.prom"
    run python3 -I "$PROM" "$BATS_TEST_TMPDIR/r.prom"
    [ "$status" -eq 0 ]
}

@test "report --format prom counts VMs by state, zero included, and one series per VM" {
    as_root "$PVE_FLEET" report --format prom
    printf '%s\n' "$output" > "$BATS_TEST_TMPDIR/r.prom"
    run python3 -I "$PROM" "$BATS_TEST_TMPDIR/r.prom"
    [[ "$output" == *'lamboot_fleet_vms{state=full} 0'* ]]
    [[ "$output" == *'lamboot_fleet_vms{state=not_applicable} 2'* ]]
    [[ "$output" == *'lamboot_fleet_vms{state=not_set_up} 1'* ]]
    [[ "$output" == *'lamboot_fleet_vms{state=partial} 1'* ]]
    [[ "$output" == *'lamboot_fleet_vm_integration{name=legacy-web,state=not_applicable,vmid=100} 1'* ]]
    [[ "$output" == *lamboot_fleet_report_timestamp_seconds* ]]
}

@test "report --format prom: no _total on a gauge, and nothing on stdout but the metrics" {
    as_root "$PVE_FLEET" report --format prom
    ! printf '%s' "$output" | grep -E '_total'
    ! printf '%s' "$output" | grep -vE '^(#|lamboot_)'
}

@test "report --format csv has a header, one row per VM, and quotes what needs it" {
    as_root "$PVE_FLEET" report --format csv
    [ "$status" -eq 0 ]
    [ "$(printf '%s\n' "$output" | head -1)" = "vmid,name,state,bios,tags,role" ]
    [ "$(printf '%s\n' "$output" | wc -l)" -eq 5 ]
    printf '%s\n' "$output" | grep -qF '101,"a,""b""",'
}

@test "report --format csv doesn't hand a spreadsheet a formula" {
    as_root "$PVE_FLEET" report --format csv
    ! printf '%s\n' "$output" | grep -E '^102,=' 
    printf '%s\n' "$output" | grep -qF "102,'=HYPERLINK(1),"
}

@test "report --format json is the envelope, as --json is" {
    as_root "$PVE_FLEET" report --format json
    [ "$(printf '%s' "$output" | jq -r .tool)" = lamboot-pve-fleet ]
}

@test "report --format with an unknown name is a usage error, and so is --json with --format prom" {
    as_root "$PVE_FLEET" report --format xml
    [ "$status" -eq 1 ]
    as_root "$PVE_FLEET" report --json --format prom
    [ "$status" -eq 1 ]
}

@test "report --format prom --output writes the file whole, mode 0644, in one rename" {
    mkdir "$BATS_TEST_TMPDIR/o"; chmod 755 "$BATS_TEST_TMPDIR/o"
    echo old > "$BATS_TEST_TMPDIR/o/out.prom"
    ino="$(stat -c %i "$BATS_TEST_TMPDIR/o/out.prom")"
    as_root "$PVE_FLEET" report --format prom --output "$BATS_TEST_TMPDIR/o/out.prom"
    [ "$status" -eq 0 ]
    [ -z "$output" ]
    [ "$(stat -c %a "$BATS_TEST_TMPDIR/o/out.prom")" = 644 ]
    [ "$(stat -c %i "$BATS_TEST_TMPDIR/o/out.prom")" != "$ino" ]
    python3 -I "$PROM" "$BATS_TEST_TMPDIR/o/out.prom" > /dev/null
    [ "$(ls -A "$BATS_TEST_TMPDIR/o" | wc -l)" -eq 1 ]
}

@test "report --format prom --output into a directory anyone can write to is refused" {
    mkdir "$BATS_TEST_TMPDIR/w"; chmod 777 "$BATS_TEST_TMPDIR/w"
    as_root "$PVE_FLEET" report --format prom --output "$BATS_TEST_TMPDIR/w/x.prom"
    [ "$status" -eq 4 ]
    [ ! -e "$BATS_TEST_TMPDIR/w/x.prom" ]
}

@test "--output without --format is a usage error" {
    as_root "$PVE_FLEET" report --output "$BATS_TEST_TMPDIR/x"
    [ "$status" -eq 1 ]
}

@test "report writes nothing to a VM, and a guest name can't put an escape in the CSV" {
    pve_vm_bios 103 $'x\e[31my' ""
    as_root "$PVE_FLEET" report --format csv
    ! printf '%s' "$output" | grep -q $'\e'
    [ -z "$(pve_writes)" ]
}
