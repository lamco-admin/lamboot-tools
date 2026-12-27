#!/usr/bin/env bats
# One guest, one hookscript slot (LABP-05 of the nested Proxmox lab, batch one):
# the Lamco hook dispatcher shares it by chaining, and setup used to replace
# whatever was there. Also T3-28 (a volume id, not a path) and the hookscript
# a guest can't start without on another node.

load support/pve-harness

setup() {
    pve_setup_env
    lbt_need jq
    DISPATCHER="local:snippets/lamco-hook-dispatcher.pl"
    printf '%s\n' "$SNIPPETS/lamco-hook-dispatcher.pl" > "$PVE_FAKE/volumes/local_snippets_lamco-hook-dispatcher.pl"
    : > "$SNIPPETS/lamco-hook-dispatcher.pl"
}

# The raw state file as the evidence shows it: one prior_hookscript: line.
chain_lamboot() { printf 'prior_hookscript: local:snippets/lamboot-hookscript.pl\n' > "$PVE_TEST_LAMCO/$1.cfg"; }

@test "setup never replaces another hookscript by default: it says what is there and exits 4" {
    pve_vm 100 "bios: ovmf" "name: g" "hookscript: local:snippets/other.pl"
    as_root "$PVE_SETUP" setup 100 --hookscript "$SNIPPETS/lamboot-hookscript.pl" --json
    [ "$status" -eq 4 ]
    [[ "$stderr" == *"local:snippets/other.pl"* ]]
    [[ "$stderr" == *"--replace-hookscript"* ]]
    finding_ids "$output" | grep -q '^pve.setup.other_hookscript$'
    [ -z "$(pve_writes)" ]
    [ ! -e "$PVE_TEST_STATE/100.json" ]
}

@test "the dispatcher is named, and the way to register is the other product's own" {
    pve_vm 100 "bios: ovmf" "name: g" "hookscript: $DISPATCHER"
    as_root "$PVE_SETUP" setup 100 --hookscript "$SNIPPETS/lamboot-hookscript.pl"
    [ "$status" -eq 4 ]
    [[ "$stderr" == *"hook dispatcher"* ]]
    [[ "$stderr" == *"that product's own tool"* ]]
    [ -z "$(pve_writes)" ]
}

@test "--dry-run refuses the same way" {
    pve_vm 100 "bios: ovmf" "name: g" "hookscript: local:snippets/other.pl"
    as_root "$PVE_SETUP" setup 100 --dry-run --hookscript "$SNIPPETS/lamboot-hookscript.pl"
    [ "$status" -eq 4 ]
}

@test "--replace-hookscript replaces it, and the old line is in the backup" {
    pve_vm 100 "bios: ovmf" "name: g" "hookscript: local:snippets/other.pl"
    as_root "$PVE_SETUP" setup 100 --replace-hookscript --hookscript "$SNIPPETS/lamboot-hookscript.pl"
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"replacing the hookscript local:snippets/other.pl"* ]]
    pve_writes | grep -qF -- "[--hookscript] [local:snippets/lamboot-hookscript.pl]"
    grep -q 'hookscript: local:snippets/other.pl' "$(find "$LAMBOOT_BACKUP_ROOT" -name 100.conf | head -1)"
}

@test "a hookscript chained behind the dispatcher counts as attached: setup keeps it and only adds the args" {
    pve_vm 100 "bios: ovmf" "name: g" "hookscript: $DISPATCHER"
    chain_lamboot 100
    as_root "$PVE_SETUP" setup 100 --hookscript "$SNIPPETS/lamboot-hookscript.pl"
    [ "$status" -eq 0 ]
    [ "$(pve_writes | wc -l)" -eq 1 ]
    ! pve_writes | grep -q -- '--hookscript'
    grep -q "^hookscript: $DISPATCHER" "$PVE_FAKE/vms/100.cfg"
}

@test "check says attached when chained, and a different hookscript otherwise, never missing" {
    pve_vm 100 "bios: ovmf" "name: g" "hookscript: $DISPATCHER"
    chain_lamboot 100
    as_root "$PVE_SETUP" check 100 --json
    finding_ids "$output" | grep -q '^pve.integration.hookscript_chained$'
    ! finding_ids "$output" | grep -q 'hookscript_missing'
    rm "$PVE_TEST_LAMCO/100.cfg"
    as_root "$PVE_SETUP" check 100 --json
    finding_ids "$output" | grep -q '^pve.integration.hookscript_other$'
    ! finding_ids "$output" | grep -q 'hookscript_missing'
    [[ "$output" == *"A different hookscript is set"* ]]
}

@test "check recognizes LamBoot's hook set directly, and says missing only when there is none" {
    pve_vm 100 "bios: ovmf" "name: g" "hookscript: local:snippets/lamboot-hookscript.pl"
    as_root "$PVE_SETUP" check 100 --json
    finding_ids "$output" | grep -q '^pve.integration.hookscript_attached$'
    pve_vm 101 "bios: ovmf" "name: h"
    as_root "$PVE_SETUP" check 101 --json
    finding_ids "$output" | grep -q '^pve.integration.hookscript_missing$'
}

@test "teardown removes the hookscript line only when it is LamBoot's own" {
    pve_vm 100 "bios: ovmf" "name: g" "args: -fw_cfg name=opt/lamboot/config,file=/var/lib/lamboot/100.json" "hookscript: local:snippets/other.pl"
    as_root "$PVE_SETUP" teardown 100
    [ "$status" -eq 0 ]
    pve_writes | grep -qF -- "[--delete] [args]"
    ! pve_writes | grep -q 'hookscript'
    grep -q 'hookscript: local:snippets/other.pl' "$PVE_FAKE/vms/100.cfg"
}

@test "teardown leaves the dispatcher alone when LamBoot is chained behind it, and says so" {
    pve_vm 100 "bios: ovmf" "name: g" "args: -fw_cfg name=opt/lamboot/config,file=/var/lib/lamboot/100.json" "hookscript: $DISPATCHER"
    chain_lamboot 100
    as_root "$PVE_SETUP" teardown 100
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"chained behind"* ]]
    ! pve_writes | grep -q 'hookscript'
    # and the other product's state file is never written
    [ "$(cat "$PVE_TEST_LAMCO/100.cfg")" = "prior_hookscript: local:snippets/lamboot-hookscript.pl" ]
}

@test "a hookscript volume missing on this node is flagged by check, and by fleet inventory (offline migration)" {
    pve_vm 100 "bios: ovmf" "name: g" "hookscript: local:snippets/lamboot-hookscript.pl" "args: -fw_cfg name=opt/lamboot/config,file=$PVE_TEST_STATE/100.json"
    printf '{}\n' > "$PVE_TEST_STATE/100.json"
    rm "$PVE_FAKE/volumes/local_snippets_lamboot-hookscript.pl"
    as_root "$PVE_SETUP" check 100 --json
    finding_ids "$output" | grep -q '^pve.integration.hookscript_unavailable$'
    [[ "$output" == *"does not exist"* ]]
    as_root "$PVE_FLEET" inventory --json
    finding_ids "$output" | grep -q '^fleet.vm.100.hookscript_unavailable$'
    [[ "$(printf '%s' "$output" | jq -r '.findings[] | select(.id=="fleet.vm.100.integration") | .context.state')" == partial ]]
}

@test "a hookscript whose file isn't there even though pvesm answers is flagged too" {
    pve_vm 100 "bios: ovmf" "name: g" "hookscript: local:snippets/lamboot-hookscript.pl"
    printf '%s\n' "$SNIPPETS/gone.pl" > "$PVE_FAKE/volumes/local_snippets_lamboot-hookscript.pl"
    as_root "$PVE_SETUP" check 100 --json
    finding_ids "$output" | grep -q '^pve.integration.hookscript_unavailable$'
}

@test "an absolute path with no snippets storage behind it is refused and the way out is printed (T3-28)" {
    pve_vm 100 "bios: ovmf" "name: g"
    mkdir "$BATS_TEST_TMPDIR/x"; cp "$SNIPPETS/lamboot-hookscript.pl" "$BATS_TEST_TMPDIR/x/"
    : > "$PVE_FAKE/storages.txt"
    as_root "$PVE_SETUP" setup 100 --hookscript "$BATS_TEST_TMPDIR/x/lamboot-hookscript.pl"
    [ "$status" -eq 7 ]
    [[ "$stderr" == *"pvesm status --content snippets"* ]]
    [[ "$stderr" == *"pvesm set"* ]]
}

@test "a missing library is a message and exit 7, not a bare 127" {
    for dir in "" "$BATS_TEST_TMPDIR/nolib"; do
        LAMBOOT_LIB_DIR="$dir" run --separate-stderr env -u LAMBOOT_LIB_DIR ${dir:+LAMBOOT_LIB_DIR="$dir"} "$PVE_SETUP" --version
        # With no variable the standard places are searched; none holds the library on a build host.
        if [ -z "$dir" ] && [ -r /usr/lib/lamboot-tools/lamboot-toolkit-lib.sh -o -r /usr/local/lib/lamboot-tools/lamboot-toolkit-lib.sh ]; then continue; fi
        [ "$status" -eq 7 ]
        [[ "$stderr" == *"can't find lamboot-toolkit-lib.sh"* ]]
        [[ "$stderr" == *"/usr/lib/lamboot-tools"* ]]
    done
    for tool in "$PVE_FLEET" "$PVE_MIGRATE"; do
        run --separate-stderr env LAMBOOT_LIB_DIR="$BATS_TEST_TMPDIR/nolib" "$tool" --version
        [ "$status" -eq 7 ]
    done
}
