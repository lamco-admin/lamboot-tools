#!/usr/bin/env bats
# lib/lamboot-grub-removal.sh: which lamboot-inspect proof P4 runs. It is the
# toolkit's own copy by its installed path, never whatever PATH has first, and
# arming refuses a copy that can't run the proof's command.

load fixtures/small/grub-removal-harness/helpers

setup() { grt_setup; }

# A lamboot-inspect as LamBoot 0.17.0 and 0.17.1 ship it: no --esp on diagnose.
old_inspect() {
    printf '#!/bin/sh\ncase "$*" in --version) echo "lamboot-inspect 0.17.1"; exit 0 ;; *--esp*) echo "usage: lamboot-inspect [-h] <subcommand> ..." >&2; echo "lamboot-inspect: error: unrecognized arguments: --esp" >&2; exit 2 ;; esac\nexit 0\n' > "$1"
    chmod +x "$1"
}

# A tree laid out like an installation: the libraries and lamboot-inspect in one
# directory.
installed_tree() {
    mkdir -p "$T/libdir"
    cp "$GRT_REPO"/lib/*.sh "$T/libdir/"
    printf '#!/bin/sh\nif [ "$1" = --version ]; then echo "lamboot-inspect 9.9.9"; exit 0; fi\necho "own-inspect $*" >> "$STUB_LOG"\necho "lamboot-inspect: verdict=ok events=1 verified_via=shim_mok kernel_sha256=63bd303c089e boot=0123456789ab"\n' > "$T/libdir/lamboot-inspect"
    chmod +x "$T/libdir/lamboot-inspect"
    export LAMBOOT_LIB_DIR="$T/libdir"
    unset LAMBOOT_GRUB_INSPECT
}

@test "the proof runs the inspect beside the engine, not the older one first on PATH" {
    grt_require_jq
    installed_tree
    old_inspect "$T/stubs/.old"; rm "$T/stubs/lamboot-inspect"; mv "$T/stubs/.old" "$T/stubs/lamboot-inspect"
    grt_arm
    [ "$status" -eq 0 ] || { echo "$stderr"; false; }
    grt_boot_ok
    grt_call grub_removal_boot_step
    f=$(grt_removal_file)
    [ "$(jq -r .proofs.P4.result "$f")" == yes ]
    grep -q "^own-inspect diagnose --strict --quiet --esp $ESP" "$STUB_LOG"
}

@test "the proof records which inspect it ran, with its version" {
    grt_require_jq
    installed_tree
    grt_arm
    grt_boot_ok
    grt_call grub_removal_boot_step
    [[ "$(jq -r .proofs.P4.detail "$(grt_removal_file)")" == *"$T/libdir/lamboot-inspect, lamboot-inspect 9.9.9"* ]]
}

@test "arming refuses an inspect that has no diagnose --esp, and says which and what to do" {
    old_inspect "$T/bin/old-inspect"
    export LAMBOOT_GRUB_INSPECT="$T/bin/old-inspect"
    grt_arm
    [ "$status" -eq 7 ]
    [[ "$stderr" == *"$T/bin/old-inspect"* ]]
    [[ "$stderr" == *"unrecognized arguments: --esp"* ]]
    [[ "$stderr" == *"lamboot-tools"* ]]
    [ ! -e "$(grt_armed_file)" ]
}

@test "the preflight refuses it before anything is installed" {
    old_inspect "$T/bin/old-inspect"
    export LAMBOOT_GRUB_INSPECT="$T/bin/old-inspect"
    grt_call grub_removal_preflight "$ESP"
    [ "$status" -eq 7 ]
}

@test "an inspect that can't be run at all is refused" {
    printf '#!/no/such/interpreter\n' > "$T/bin/broken"; chmod +x "$T/bin/broken"
    export LAMBOOT_GRUB_INSPECT="$T/bin/broken"
    grt_arm
    [ "$status" -eq 7 ]
}

@test "an inspect that exits nonzero because it has no trust log to read still arms" {
    STUB_INSPECT_RC=3 grt_arm
    [ "$status" -eq 0 ] || { echo "$stderr"; false; }
}
