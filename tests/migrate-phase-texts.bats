#!/usr/bin/env bats
# What to-uefi says it will change, against what it changes.

load fixtures/small/migrate-harness/helpers
load fixtures/small/migrate-method-c/helpers
load fixtures/small/migrate-legacy/helpers

setup() { lg_setup; }

@test "the help doesn't promise that the first six phases change nothing on disk" {
    run bash "$MIG_TOOL" help to-uefi
    [ "$status" -eq 0 ]
    [[ "$output" != *"first 6 phases"* ]] || { echo "$output" >&2; return 1; }
    [[ "$output" == *"Phase 3b"*"shrinks"* ]] || { echo "$output" >&2; return 1; }
}

@test "the plan doesn't call everything before phase 4 reversible without backup when it shrinks" {
    run bash -c 'source "$1"; MIGRATE_BIOS_PLAN=gap; LAMBOOT_NEEDS_SHRINK=1; point_of_no_return_text' _ "$MIG_TOOL"
    [[ "$output" != *"without backup"* ]] || { echo "$output" >&2; return 1; }
    [[ "$output" == *"shrinks"* && "$output" == *"grows the filesystem back"* ]] || { echo "$output" >&2; return 1; }
}

@test "a dry run on a GPT disk announces no MBR to GPT conversion" {
    export STUB_PTTYPE=gpt STUB_PTTYPE_vda=gpt
    lg_run --dry-run
    [[ "$output" == *"the disk is already GPT"* ]] || { echo "$output" >&2; return 1; }
    [[ "$output" != *"MBR→GPT"* ]] || { echo "$output" >&2; return 1; }
    [[ "$output" != *"UEFI/GPT"* ]] || { echo "$output" >&2; return 1; }
}

@test "a dry run reports nothing as done and says what a real run does" {
    lg_run --dry-run
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    ! grep -E '^ok: Phase ([3-9]|10)' <<<"$output" || { echo "$output" >&2; return 1; }
    [[ "$output" != *"Migration complete"* && "$output" != *"checks passed; UEFI"* && "$output" != *"Offline checks passed"* ]] || { echo "$output" >&2; return 1; }
    [[ "$output" != *"Backup retained"* && "$output" != *"which this run couldn't"* ]] || { echo "$output" >&2; return 1; }
    [[ "$output" == *"Dry run: nothing was changed."* && "$output" == *"A real run"* ]] || { echo "$output" >&2; return 1; }
}
