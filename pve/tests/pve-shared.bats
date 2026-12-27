#!/usr/bin/env bats
# The block the three bash tools share (pve_qm_write, the config readers, the
# hook kinds) is one text in three files.

load support/pve-harness

block() { awk '/^# BEGIN pve-shared$/,/^# END pve-shared$/' "$1"; }

@test "the shared block is the same text in all three tools" {
    [ -n "$(block "$PVE_SETUP")" ]
    [ "$(block "$PVE_SETUP" | sha256sum)" = "$(block "$PVE_FLEET" | sha256sum)" ]
    [ "$(block "$PVE_SETUP" | sha256sum)" = "$(block "$PVE_MIGRATE" | sha256sum)" ]
}

@test "the library loader text is the same in all three tools" {
    loader() { awk '/^# The toolkit.s own standard places/,/^declare -F die/' "$1"; }
    [ -n "$(loader "$PVE_SETUP")" ]
    [ "$(loader "$PVE_SETUP" | sha256sum)" = "$(loader "$PVE_FLEET" | sha256sum)" ]
    [ "$(loader "$PVE_SETUP" | sha256sum)" = "$(loader "$PVE_MIGRATE" | sha256sum)" ]
}

@test "pve_cfg_value reads the real format: sections, notes, pending, delete" {
    pve_setup_env
    cat > "$PVE_FAKE/vms/100.cfg" <<'CFG'
#line one
#bios%3A seabios
##hash line
args: -smbios type=1
bios: ovmf
description: a%0Aargs%3A -evil
memory: 192
tags: ing;pend
CFG
    printf '\n[PENDING]\nargs: -smbios type=2\ndelete: memory\n\n[s1]\nargs: -snap\ntags: web;prod\n' > "$PVE_FAKE/vms/100.extra"
    source "$PVE_SETUP"
    [ "$(pve_cfg_value 100 bios)" = ovmf ]
    [ "$(pve_cfg_value 100 args)" = "-smbios type=2" ]
    [ "$(pve_cfg_value 100 args current)" = "-smbios type=1" ]
    [ -z "$(pve_cfg_value 100 memory)" ]
    [ "$(pve_cfg_value 100 memory current)" = 192 ]
    [ "$(pve_tags_of 100 | paste -sd,)" = "ing,pend" ]
    [ -z "$(pve_cfg_value 100 nokey)" ]
    [ -z "$(pve_cfg_value '100;x' bios)" ]
}

@test "pve_hook_kind: lamboot, chained, dispatcher, other, none" {
    pve_setup_env
    source "$PVE_SETUP"
    PVE_LAMCO_STATE_DIR="$BATS_TEST_TMPDIR/lamco"
    mkdir -p "$PVE_LAMCO_STATE_DIR"
    [ "$(pve_hook_kind 100 '')" = none ]
    [ "$(pve_hook_kind 100 local:snippets/lamboot-hookscript.pl)" = lamboot ]
    [ "$(pve_hook_kind 100 local:snippets/x-lamboot-hookscript.pl)" = other ]
    [ "$(pve_hook_kind 100 local:snippets/other.pl)" = other ]
    [ "$(pve_hook_kind 100 local:snippets/lamco-hook-dispatcher.pl)" = dispatcher ]
    printf 'prior_hookscript: local:snippets/lamboot-hookscript.pl\n' > "$PVE_LAMCO_STATE_DIR/100.cfg"
    [ "$(pve_hook_kind 100 local:snippets/lamco-hook-dispatcher.pl)" = chained ]
    printf 'prior_hookscript: local:snippets/other.pl\n' > "$PVE_LAMCO_STATE_DIR/100.cfg"
    [ "$(pve_hook_kind 100 local:snippets/lamco-hook-dispatcher.pl)" = dispatcher ]
}

@test "pve_toml: comments, schema, wrong types and control characters" {
    source "$PVE_SETUP"
    cat > "$BATS_TEST_TMPDIR/f.toml" <<'T'
schema_version = 1
[fleet]
id = "prod"   # note
[roles]
"100" = "db"  # primary
"101" = 5
[tags]
web = ["a", "b c", "d;e", "f"]
bad = "x"
T
    [ "$(pve_toml fleet-id "$BATS_TEST_TMPDIR/f.toml")" = prod ]
    [ "$(pve_toml role "$BATS_TEST_TMPDIR/f.toml" 100)" = db ]
    [ -z "$(pve_toml role "$BATS_TEST_TMPDIR/f.toml" 101)" ]
    [ "$(pve_toml tag-roles "$BATS_TEST_TMPDIR/f.toml")" = "$(printf 'web\ta f')" ]
    printf 'schema_version = 2\n' > "$BATS_TEST_TMPDIR/g.toml"
    run pve_toml check "$BATS_TEST_TMPDIR/g.toml"; [ "$status" -eq 3 ]
    printf 'x = [\n' > "$BATS_TEST_TMPDIR/h.toml"
    run pve_toml check "$BATS_TEST_TMPDIR/h.toml"; [ "$status" -eq 4 ]
    printf '[fleet]\nid = "a\\nb"\n' > "$BATS_TEST_TMPDIR/i.toml"
    [ -z "$(pve_toml fleet-id "$BATS_TEST_TMPDIR/i.toml")" ]
}

@test "the library-not-found message names each directory once, in search order (LABQ-11)" {
    local t loader
    for t in "$PVE_SETUP" "$PVE_FLEET" "$PVE_MIGRATE"; do
        # The block from the lookup to the exit, with the list the installer
        # leaves when the prefix is /usr/local: its own directory comes first
        # and the standard list ends with it again.
        loader="$BATS_TEST_TMPDIR/loader.sh"
        awk '/^if \[\[ -n "\$\{LAMBOOT_LIB_DIR:-\}" \]\]; then$/,/^lamboot_require_trusted_lib_dir/' "$t" \
            | grep -v '^lamboot_require_trusted_lib_dir' \
            | sed 's|_lamboot_lib_dirs=(/usr/lib/lamboot-tools /usr/local/lib/lamboot-tools)|_lamboot_lib_dirs=(/nonexistent/a /nonexistent/b /nonexistent/a /nonexistent/b)|' > "$loader"
        run --separate-stderr env -u LAMBOOT_LIB_DIR bash "$loader"
        [ "$status" -eq 7 ]
        [[ "$stderr" == *"in /nonexistent/a /nonexistent/b. Install"* ]] || { echo "$t: $stderr" >&2; false; }
    done
}
