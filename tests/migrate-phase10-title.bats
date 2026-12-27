#!/usr/bin/env bats
# The Phase 10 line of a conversion that ran under BIOS must be true for Method A
# as well as Method B.

load fixtures/small/migrate-harness/helpers
load fixtures/small/migrate-method-c/helpers
load fixtures/small/migrate-legacy/helpers

setup() { lg_setup; }

@test "a Method A conversion doesn't say its offline checks were Method B's" {
    lg_run --yes
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    [[ "$output" == *"Offline checks passed"* ]] || { echo "$output" >&2; return 1; }
    [[ "$output" != *"Method B"* ]] || { echo "$output" >&2; return 1; }
}
