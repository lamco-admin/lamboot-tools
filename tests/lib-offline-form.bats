#!/usr/bin/env bats
# Which subcommands have an offline form: one answer from the help registry,
# and exit 6 (EXIT_NOT_APPLICABLE) with the reason where there is none.

load support/helpers

HELP="$BATS_TEST_DIRNAME/../lib/lamboot-toolkit-help.sh"

setup() {
    lbt_isolate_env
    lbt_load_lib
    source "$HELP"
    LAMBOOT_HELP_REGISTRY=""
    LAMBOOT_TOOL_NAME=demo-tool
    register_subcommand --name scan --alias s --summary x --syntax 'demo scan' --offline-capable true
    register_subcommand --name apply --summary x --syntax 'demo apply' --offline-capable false
    register_subcommand --name bare --summary x --syntax 'demo bare'
}

@test "offline_form_exists: 0 for true, 1 for false, 2 for a name that isn't registered" {
    offline_form_exists scan
    run offline_form_exists apply
    [ "$status" -eq 1 ]
    run offline_form_exists nothing
    [ "$status" -eq 2 ]
}

@test "offline_form_exists answers for an alias" {
    offline_form_exists s
}

@test "a subcommand registered without --offline-capable has no offline form (fail closed)" {
    run offline_form_exists bare
    [ "$status" -eq 1 ]
}

@test "offline_form_exists calls _register_subcommands when nothing is registered yet" {
    LAMBOOT_HELP_REGISTRY=""
    _register_subcommands() { register_subcommand --name lazy --summary x --syntax 'demo lazy' --offline-capable true; }
    offline_form_exists lazy
}

@test "die_not_applicable exits 6 with a toolkit.not_applicable finding in --json mode" {
    lbt_require_jq
    run --separate-stderr bash -c 'source "$1"; LAMBOOT_TOOL_NAME=t; LAMBOOT_JSON=1; die_not_applicable "no offline form"' _ "$LBT_LIB"
    [ "$status" -eq 6 ]
    echo "$output" | jq -e '.exit_code == 6 and .findings[0].id == "toolkit.not_applicable"' >/dev/null
}

@test "require_offline_form does nothing when --offline was not given" {
    LAMBOOT_OFFLINE_DISK=""
    require_offline_form apply
}

@test "require_offline_form passes for a subcommand that has an offline form" {
    LAMBOOT_OFFLINE_DISK="/x/disk.img"
    require_offline_form scan
}

@test "require_offline_form refuses --offline with exit 6 naming the tool and subcommand" {
    run --separate-stderr bash -c '
        lib="$1"; help="$2"; source "$lib"; source "$help"
        LAMBOOT_TOOL_NAME=demo-tool
        register_subcommand --name apply --summary x --syntax "demo apply" --offline-capable false
        LAMBOOT_OFFLINE_DISK=/x/disk.img
        require_offline_form apply
        echo not-reached' _ "$LBT_LIB" "$HELP"
    [ "$status" -eq 6 ]
    [[ "$stderr" == *"demo-tool apply"* && "$stderr" == *"--offline"* ]]
    [[ "$output" != *not-reached* ]]
}

@test "require_offline_form puts the caller's reason in the message" {
    run --separate-stderr bash -c '
        lib="$1"; help="$2"; source "$lib"; source "$help"
        register_subcommand --name apply --summary x --syntax "demo apply" --offline-capable false
        LAMBOOT_OFFLINE_DISK=/x/disk.img
        require_offline_form apply "it changes the running system"' _ "$LBT_LIB" "$HELP"
    [ "$status" -eq 6 ]
    [[ "$stderr" == *"it changes the running system"* ]]
}

@test "require_offline_form refuses a name the registry doesn't know (exit 6, fail closed)" {
    run --separate-stderr bash -c '
        lib="$1"; help="$2"; source "$lib"; source "$help"
        LAMBOOT_OFFLINE_DISK=/x/disk.img
        require_offline_form unknown-sub' _ "$LBT_LIB" "$HELP"
    [ "$status" -eq 6 ]
}

@test "the Python registry module answers the same question" {
    run python3 -c '
import sys
sys.path.insert(0, sys.argv[1])
from lamboot_toolkit import registry as r
subs = [r.Subcommand(name="a", category="c", summary="s", syntax="t a", offline_capable=True, aliases=("x",)),
        r.Subcommand(name="b", category="c", summary="s", syntax="t b", offline_capable=False)]
print(r.offline_form_exists(subs, "a"), r.offline_form_exists(subs, "x"), r.offline_form_exists(subs, "b"), r.offline_form_exists(subs, "zz"))' "$LBT_REPO/tools"
    [ "$output" = "True True False None" ]
}
