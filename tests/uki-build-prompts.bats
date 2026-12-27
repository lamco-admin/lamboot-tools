#!/usr/bin/env bats
# The one confirmation lamboot-uki-build has: install-hook asks before it
# writes a kernel-update hook into /etc. --yes answers it (the unattended form
# of the command the user named), a typed word on standard input answers it
# when no flag does, and end of input declines. Every unattended form here runs
# with standard input /dev/null inside the quoted command, so a prompt that
# waited would end at once and could never hang the suite.

bats_require_minimum_version 1.5.0
load fixtures/small/uki-harness/helpers

HOOKS="$BATS_TEST_DIRNAME/../contrib/kernel-hooks"

setup() {
    uki_setup
    uki_root
}

written() { [ -x "$ROOT/etc/kernel/postinst.d/zz-lamboot-uki" ]; }
not_written() { if written; then echo "the hook was written"; return 1; fi; }

@test "install-hook --yes writes the hook with standard input /dev/null" {
    root_can_build
    run bash -c '"$0" install-hook --family debian --hook-dir "$1" --root "$2" --yes < /dev/null' "$DRV" "$HOOKS" "$ROOT"
    [ "$status" -eq 0 ]
    written
}

@test "install-hook with no flag and standard input /dev/null declines (exit 5) and writes nothing" {
    root_can_build
    run bash -c '"$0" install-hook --family debian --hook-dir "$1" --root "$2" < /dev/null' "$DRV" "$HOOKS" "$ROOT"
    [ "$status" -eq 5 ]
    not_written
}

@test "install-hook takes the typed word yes on standard input" {
    root_can_build
    run bash -c 'echo yes | "$0" install-hook --family debian --hook-dir "$1" --root "$2"' "$DRV" "$HOOKS" "$ROOT"
    [ "$status" -eq 0 ]
    written
}

@test "install-hook declines a wrong word" {
    root_can_build
    run bash -c 'echo no | "$0" install-hook --family debian --hook-dir "$1" --root "$2"' "$DRV" "$HOOKS" "$ROOT"
    [ "$status" -eq 5 ]
    not_written
}

@test "install-hook --dry-run asks nothing and writes nothing" {
    root_can_build
    run bash -c '"$0" install-hook --family debian --hook-dir "$1" --root "$2" --dry-run < /dev/null' "$DRV" "$HOOKS" "$ROOT"
    [ "$status" -eq 0 ]
    not_written
}

@test "build, inspect and measure ask no confirmation, and run with standard input /dev/null" {
    uki_add_kernel 6.8.12-amd64
    uki_running 6.8.12-amd64
    run bash -c '"$0" build "$1/u.efi" --kernel 6.8.12-amd64 --root "$2" --backend objcopy < /dev/null' "$DRV" "$BATS_TEST_TMPDIR" "$ROOT"
    [ "$status" -eq 0 ]
    run bash -c '"$0" inspect "$1/u.efi" < /dev/null' "$DRV" "$BATS_TEST_TMPDIR"
    [ "$status" -eq 0 ]
    run bash -c '"$0" measure "$1/u.efi" < /dev/null' "$DRV" "$BATS_TEST_TMPDIR"
    [ "$status" -eq 0 ]
}
