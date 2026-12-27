#!/usr/bin/env bats
# lamboot-doctor's use of sudo, its run id, and its --offline target (T2-24, T2-01).

bats_require_minimum_version 1.5.0
load fixtures/small/diagnose-common/harness

setup() {
    lbt_need jq
    lbt_need python3
    [ "$(id -u)" -ne 0 ] || skip "the escalation path only runs for a normal user"
    dc_isolate
    cd "$BATS_TEST_TMPDIR"
    dc_recording_stub lamboot-repair
    dc_recording_stub lamboot-esp
    # A sudo that behaves like stock sudoers, which has no SETENV: it refuses --preserve-env.
    dc_stub sudo "case \"\$*\" in *--preserve-env*) echo 'sudo: sorry, you are not allowed to preserve the environment' >&2; exit 1 ;; esac
{ printf '[%s]' \"\$@\"; printf '\\n'; } >> '$BATS_TEST_TMPDIR/sudo.log'; exit 0"
    # No overrides: the real escalation path runs.
    : > "$BATS_TEST_TMPDIR/none.sh"
    dc_driver lamboot-doctor "$BATS_TEST_TMPDIR/none.sh"
}

@test "the sudo re-exec doesn't use --preserve-env, which stock sudoers refuses (T2-24)" {
    local f
    f=$(dc_finding fstab.esp_entry error fail '["lamboot-repair","--fix-fstab"]' moderate)
    dc_canned_diagnose "[$f]"
    run --separate-stderr lamboot-doctor-driver --auto --json
    [ "$status" -eq 0 ]
    [ -e "$BATS_TEST_TMPDIR/sudo.log" ]
    ! grep -q 'preserve-env' "$BATS_TEST_TMPDIR/sudo.log"
    grep -q '^\[env\]\[LAMBOOT_LIB_DIR=' "$BATS_TEST_TMPDIR/sudo.log"
    grep -q '\[--doctor-resume\]\[20' "$BATS_TEST_TMPDIR/sudo.log"
}

@test "a dry run doesn't ask for root" {
    local f
    f=$(dc_finding fstab.esp_entry error fail '["lamboot-repair","--fix-fstab"]' moderate)
    dc_canned_diagnose "[$f]"
    run --separate-stderr lamboot-doctor-driver --auto --dry-run --json
    [ ! -e "$BATS_TEST_TMPDIR/sudo.log" ]
}

@test "without sudo, a plan that needs root exits 7 and says so" {
    local f
    f=$(dc_finding fstab.esp_entry error fail '["lamboot-repair","--fix-fstab"]' moderate)
    dc_canned_diagnose "[$f]"
    # Make "command -v sudo" fail without touching the real PATH.
    printf 'command() { if [[ "$1" == -v && "$2" == sudo ]]; then return 1; fi; builtin command "$@"; }\n' > "$BATS_TEST_TMPDIR/none.sh"
    run --separate-stderr lamboot-doctor-driver --auto
    [ "$status" -eq 7 ]
    [[ "$stderr" == *"root"* ]]
}

@test "a resumed run that still isn't root refuses to apply anything" {
    local f
    f=$(dc_finding fstab.esp_entry error fail '["lamboot-repair","--fix-fstab"]' moderate)
    dc_canned_diagnose "[$f]"
    run --separate-stderr lamboot-doctor-driver --auto --doctor-resume 2026-01-01T00-00-00-abcdef
    [ "$status" -eq 7 ]
    [ ! -e "$BATS_TEST_TMPDIR/lamboot-repair.log" ]
}

@test "a --doctor-resume id that isn't a run id is refused before any path is built (T2-24)" {
    dc_canned_diagnose '[]'
    local bad
    for bad in '../../etc/passwd' '../x' 'a/b' '' '2026-01-01T00-00-00-abcdef/../x' $'2026-01-01T00-00-00-abcdef\n'; do
        run --separate-stderr lamboot-doctor-driver --no-repair --doctor-resume "$bad"
        [ "$status" -eq 1 ] || { echo "accepted '$bad'" >&2; return 1; }
        [[ "$stderr" == *"run id"* ]]
    done
}

@test "--offline with a path that doesn't exist exits 4 before diagnose runs (T2-01)" {
    dc_canned_diagnose '[]'
    run --separate-stderr lamboot-doctor-driver --no-repair --offline /var/tmp/lbtools-w5-no-such-disk
    [ "$status" -eq 4 ]
    [ ! -e "$BATS_TEST_TMPDIR/diagnose-args.log" ]
}

@test "--offline skips the capcheck audit instead of auditing the host" {
    : > "$BATS_TEST_TMPDIR/disk.img"
    printf '#!/bin/bash\necho called >> "%s/capcheck.calls"\necho "{}"\n' "$BATS_TEST_TMPDIR" > "$BATS_TEST_TMPDIR/cc"
    chmod 700 "$BATS_TEST_TMPDIR/cc"
    dc_canned_diagnose '[]'
    run --separate-stderr env CAPCHECK_BIN_OVERRIDE="$BATS_TEST_TMPDIR/cc" lamboot-doctor-driver --no-repair --json --offline "$BATS_TEST_TMPDIR/disk.img"
    [ ! -e "$BATS_TEST_TMPDIR/capcheck.calls" ]
    echo "$output" | jq -e '.findings[] | select(.id == "doctor.capcheck.skipped") | .status == "skip" and (.message | startswith("no offline form"))' >/dev/null
    grep -qxF -- "--offline $BATS_TEST_TMPDIR/disk.img --json" "$BATS_TEST_TMPDIR/diagnose-args.log"
}

@test "clean and restore refuse --offline with exit 6" {
    run --separate-stderr lamboot-doctor-driver clean --offline /var/tmp/lbtools-w5-no-such-disk
    [ "$status" -eq 6 ]
    run --separate-stderr lamboot-doctor-driver restore --offline /var/tmp/lbtools-w5-no-such-disk
    [ "$status" -eq 6 ]
}
