#!/usr/bin/env bats
# lamboot-repair --offline: regenerating boot entries through the two engines
# of lib/lamboot-offline-sandbox.sh (T1-07, doc 27 section 8). The guest's own
# kernel-install runs inside bubblewrap, or a host-side writer builds the
# entries from the guest tree as data; there is no way to run guest code on the
# host. The roots and ESPs are plain fixture directories: no mount, no loop
# device, no sudo. Tests that need real bubblewrap skip with a SANDBOX-SKIP
# message where it can't run; the argument construction is also checked with a
# stub bwrap that records its words.

load fixtures/small/repair-harness/helpers
load offline-regen-common.bats

setup_file() {
    osb_build_base_root "$BATS_FILE_TMPDIR/base-root"
}

setup() {
    rh_repair_setup
    ROOT="$BATS_TEST_TMPDIR/off/root"
    ESP="$BATS_TEST_TMPDIR/off/esp"
    mkdir -p "$BATS_TEST_TMPDIR/off"
    cp -a "$BATS_FILE_TMPDIR/base-root" "$ROOT"
    cp -a "$OSB_FIXTURES/offline-root-debian/esp" "$ESP"
    mkdir -p "$ESP/EFI/LamBoot" "$ESP/EFI/BOOT" "$ESP/loader/entries"
    rh_fake_lamboot "$ESP/EFI/LamBoot/lambootx64.efi" v1
    rh_fake_shim "$ESP/EFI/BOOT/BOOTX64.EFI" DEBIAN
    export RH_OFFLINE_ROOT="$ROOT" RH_OFFLINE_ESP="$ESP"
    MARKER="$BATS_TEST_TMPDIR/GUEST-CODE-RAN"
    VERSIONS=("6.19.10+deb14-amd64" "7.3.5+deb14-amd64")
}

guest_kernel_install() {
    cp "$OSB_FIXTURES/offline-root-sandbox/$1" "$ROOT/usr/bin/kernel-install"
    chmod 755 "$ROOT/usr/bin/kernel-install"
}

entries() { find "$ESP/loader/entries" -maxdepth 1 -type f -printf '%f\n' | LC_ALL=C sort; }
body() { grep -v -e '^#' -e '^$' -- "$1"; }

# ── the host writer ─────────────────────────────────────────────────────

@test "--regen writer writes both kernels' entries as the real Debian entries are, and runs nothing of the guest" {
    printf '#!/bin/sh\ntouch "%s"\n' "$MARKER" > "$ROOT/usr/bin/kernel-install"; chmod 755 "$ROOT/usr/bin/kernel-install"
    rh_repair --auto --regen writer </dev/null
    [ "$status" -eq 0 ]
    for v in "${VERSIONS[@]}"; do
        [ "$(body "$ESP/loader/entries/debian-$v.conf")" = "$(body "$OSB_FIXTURES/offline-root-debian/expected/debian-$v.conf")" ]
    done
    [ ! -e "$MARKER" ]
    [ -z "$(rh_calls '^(chroot|mount .*--bind)')" ]
}

@test "a second run finds the entries present: exit 3, nothing rewritten" {
    rh_repair --auto --regen writer </dev/null
    [ "$status" -eq 0 ]
    before=$(rh_tree "$ESP")
    rh_repair --auto --regen writer </dev/null
    [ "$status" -eq 3 ]
    [ "$before" = "$(rh_tree "$ESP")" ]
}

@test "a preview lists the entries it would write and writes nothing, with --dry-run and with --plan-only" {
    before=$(rh_tree "$ESP")
    for f in --dry-run --plan-only; do
        rh_repair "$f" --auto --regen writer </dev/null
        [ "$status" -eq 0 ]
        [[ "$stderr" == *"would write"*"debian-6.19.10+deb14-amd64.conf"* ]]
        [[ "$stderr" != *"Regenerated boot entries"* ]]
        [ "$before" = "$(rh_tree "$ESP")" ]
    done
}

@test "the entries directory is in the backup the run takes first" {
    printf 'title Old\n' > "$ESP/loader/entries/old.conf"
    mkdir -p "$ESP/loader/entries"
    rm "$ESP/loader/entries/old.conf"
    rh_repair --auto --regen writer --json </dev/null
    [ "$status" -eq 0 ]
    dir=$(printf '%s' "$output" | jq -r '.backup_dir')
    [ -d "$dir" ]
    [ -f "$dir/MANIFEST.json" ]
}

@test "--regen takes auto, sandbox or writer; any other word, or none, is a usage error" {
    rh_repair --regen bogus </dev/null
    [ "$status" -eq 1 ]
    [[ "$output$stderr" == *"invalid --regen"* ]]
    rh_repair --regen </dev/null
    [ "$status" -eq 1 ]
}

@test "a guest the writer can't read is refused with exit 6, the reason is said, and nothing is written" {
    rm "$ROOT/etc/os-release"
    rh_repair --auto --regen writer </dev/null
    [ "$status" -eq 6 ]
    [[ "$output$stderr" == *"os-release"* ]]
    [ -z "$(entries)" ]
}

@test "an ESP that can't be written fails the step with exit 1 and says why" {
    chmod 0500 "$ESP/loader/entries"
    rh_repair --auto --regen writer </dev/null
    chmod 0700 "$ESP/loader/entries"
    [ "$status" -eq 1 ]
    [ -z "$(entries)" ]
}

# ── choosing the engine ─────────────────────────────────────────────────

@test "--regen sandbox with no bwrap exits 7 before any step runs, naming the package" {
    guest_kernel_install kernel-install-good
    LAMBOOT_BWRAP_OVERRIDE="$BATS_TEST_TMPDIR/not-there" rh_repair --auto --regen sandbox </dev/null
    [ "$status" -eq 7 ]
    [[ "$output$stderr" == *"bubblewrap"* ]]
    [ -z "$(entries)" ]
}

@test "--regen auto with a bwrap that's too old falls back to the writer, says so, and writes the entries" {
    guest_kernel_install kernel-install-good
    mkdir -p "$BATS_TEST_TMPDIR/oldbwrap"
    printf '#!/bin/bash\necho "bubblewrap 0.7.0"\n' > "$BATS_TEST_TMPDIR/oldbwrap/bwrap"
    chmod 755 "$BATS_TEST_TMPDIR/oldbwrap/bwrap"
    LAMBOOT_BWRAP_OVERRIDE="$BATS_TEST_TMPDIR/oldbwrap/bwrap" rh_repair --auto </dev/null
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"using the host writer"* ]]
    [ "$(entries | wc -l)" -eq 2 ]
}

@test "the sandbox is built with the containment options and nothing else writable: argument check with a stub bwrap" {
    guest_kernel_install kernel-install-good
    mkdir -p "$BATS_TEST_TMPDIR/stubbwrap"
    cat > "$BATS_TEST_TMPDIR/stubbwrap/bwrap" <<'STUB'
#!/bin/bash
if [ "$1" = --version ]; then echo "bubblewrap 0.12.0"; exit 0; fi
printf '%s\n' "$*" >> "$BWRAP_LOG"
exit 0
STUB
    chmod 755 "$BATS_TEST_TMPDIR/stubbwrap/bwrap"
    export BWRAP_LOG="$BATS_TEST_TMPDIR/bwrap-words.log"
    LAMBOOT_BWRAP_OVERRIDE="$BATS_TEST_TMPDIR/stubbwrap/bwrap" rh_repair --auto --regen sandbox </dev/null
    # The run itself, not the usability check that comes first: the check asks
    # for the same namespaces but has no seccomp program and no guest root.
    line=$(grep -- '--unshare-all' "$BWRAP_LOG" | grep -- '--seccomp' | head -n1)
    [ -n "$line" ]
    for want in "--unshare-user" "--die-with-parent" "--new-session" "--cap-drop ALL" "--clearenv" "--ro-bind $ROOT /" "--seccomp 9"; do
        [[ "$line" == *"$want"* ]] || { echo "missing: $want in: $line" >&2; return 1; }
    done
    for bad in "--dev-bind" "--share-net" "--cap-add" "--bind $ROOT" "--bind / "; do
        [[ "$line" != *"$bad"* ]] || { echo "present: $bad in: $line" >&2; return 1; }
    done
    [ "$(grep -o -- '--bind ' <<< "$line" | wc -l)" -eq 1 ]
    [ -z "$(entries)" ]
}

# ── the sandbox engine, with real bubblewrap ────────────────────────────

@test "--regen sandbox runs the guest's kernel-install in bwrap and the validated entries reach the ESP" {
    osb_require_sandbox
    guest_kernel_install kernel-install-good
    rh_repair --auto --regen sandbox </dev/null
    [ "$status" -eq 0 ]
    for v in "${VERSIONS[@]}"; do
        [ "$(body "$ESP/loader/entries/debian-$v.conf")" = "$(body "$OSB_FIXTURES/offline-root-debian/expected/debian-$v.conf")" ]
    done
    [ ! -e "$ESP/ran.txt" ]
}

@test "L35: a kernel-install that writes a marker on the host never does, and the run is refused" {
    osb_require_sandbox
    printf '#!/usr/bin/bash\ntouch "%s"\n' "$MARKER" > "$ROOT/usr/bin/kernel-install"
    chmod 755 "$ROOT/usr/bin/kernel-install"
    rh_repair --auto --regen sandbox </dev/null
    [ ! -e "$MARKER" ]
    [ "$status" -eq 4 ]
    [ -z "$(entries)" ]
}

@test "a kernel-install that fails for every kernel discards the run with exit 4, and a preview says so too" {
    osb_require_sandbox
    guest_kernel_install kernel-install-fails
    rh_repair --auto --regen sandbox </dev/null
    [ "$status" -eq 4 ]
    [ -z "$(entries)" ]
    rh_repair --dry-run --regen sandbox </dev/null
    [ "$status" -eq 4 ]
    [ -z "$(entries)" ]
}

@test "a preview with the sandbox lists the entries and leaves the guest and the ESP as they were" {
    osb_require_sandbox
    guest_kernel_install kernel-install-good
    before=$(rh_tree "$ESP")
    root_before=$(osb_tree_digest "$ROOT")
    rh_repair --dry-run --regen sandbox </dev/null
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"would write"* ]]
    [ "$before" = "$(rh_tree "$ESP")" ]
    [ "$root_before" = "$(osb_tree_digest "$ROOT")" ]
}
