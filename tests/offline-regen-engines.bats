#!/usr/bin/env bats
# lib/lamboot-offline-sandbox.sh: choosing between the two engines, the gate
# every result passes, and the host writer called from bash. Tests that need
# real bubblewrap are skipped with a "SANDBOX-SKIP" message where it can't run.

load support/helpers
load offline-regen-common.bats

setup_file() {
    osb_build_base_root "$BATS_FILE_TMPDIR/base-root"
}

setup() {
    osb_load
    osb_new_case
}

entries_in() { find "$1/loader/entries" -maxdepth 1 -type f -printf '%f\n' 2>/dev/null | LC_ALL=C sort; }

# ── engine choice ───────────────────────────────────────────────────────

@test "choose: writer mode never looks at bwrap" {
    LAMBOOT_BWRAP_OVERRIDE="$BATS_TEST_TMPDIR/none" offline_regen_choose writer "$ROOT"
    [ "$OFFLINE_REGEN_ENGINE" = writer ]
}

@test "choose: auto takes the sandbox when bwrap works and the guest has kernel-install" {
    lbt_stub bwrap 'if [ "$1" = --version ]; then echo "bubblewrap 0.12.0"; fi; exit 0'
    LAMBOOT_BWRAP_OVERRIDE="$BATS_TEST_TMPDIR/stubs/bwrap" offline_regen_choose auto "$ROOT"
    [ "$OFFLINE_REGEN_ENGINE" = sandbox ]
}

@test "choose: auto falls back to the writer, with the reason, when bwrap is too old" {
    lbt_stub bwrap 'echo "bubblewrap 0.7.0"'
    LAMBOOT_BWRAP_OVERRIDE="$BATS_TEST_TMPDIR/stubs/bwrap" osb_run offline_regen_choose auto "$ROOT"
    [ "$status" -eq 0 ]
    [[ "$output" == *"using the host writer"*"0.7.0 is older than 0.8.0"* ]]
    LAMBOOT_BWRAP_OVERRIDE="$BATS_TEST_TMPDIR/stubs/bwrap" offline_regen_choose auto "$ROOT"
    [ "$OFFLINE_REGEN_ENGINE" = writer ]
}

@test "choose: auto falls back to the writer when user namespaces are unavailable, and sandbox mode refuses with 6" {
    lbt_stub bwrap 'if [ "$1" = --version ]; then echo "bubblewrap 0.12.0"; exit 0; fi; echo "no userns" >&2; exit 1'
    export LAMBOOT_BWRAP_OVERRIDE="$BATS_TEST_TMPDIR/stubs/bwrap"
    offline_regen_choose auto "$ROOT"
    [ "$OFFLINE_REGEN_ENGINE" = writer ]
    osb_run offline_regen_choose sandbox "$ROOT"
    [ "$status" -eq 6 ]
}

@test "choose: sandbox mode with no bwrap refuses with 7 and never falls back" {
    export LAMBOOT_BWRAP_OVERRIDE="$BATS_TEST_TMPDIR/not-there"
    osb_run offline_regen_choose sandbox "$ROOT"
    [ "$status" -eq 7 ]
    [[ "$output" == *"can't run"* ]]
    [ -z "$OFFLINE_REGEN_ENGINE" ]
}

@test "choose: a guest without kernel-install gets the writer under auto, and sandbox mode refuses" {
    osb_new_case none
    lbt_stub bwrap 'if [ "$1" = --version ]; then echo "bubblewrap 0.12.0"; fi; exit 0'
    export LAMBOOT_BWRAP_OVERRIDE="$BATS_TEST_TMPDIR/stubs/bwrap"
    offline_regen_choose auto "$ROOT"
    [ "$OFFLINE_REGEN_ENGINE" = writer ]
    osb_run offline_regen_choose sandbox "$ROOT"
    [ "$status" -eq 6 ]
    [[ "$OFFLINE_REGEN_REASON" == *"no kernel-install"* ]]
}

@test "choose: any other mode word is a usage error (1)" {
    osb_run offline_regen_choose chroot "$ROOT"
    [ "$status" -eq 1 ]
}

@test "choose: falling back leaves a finding the repair report can show" {
    lbt_stub bwrap 'echo "bubblewrap 0.7.0"'
    LAMBOOT_BWRAP_OVERRIDE="$BATS_TEST_TMPDIR/stubs/bwrap" offline_regen_choose auto "$ROOT" 2>/dev/null
    [[ "$LAMBOOT_JSON_FINDINGS" == *'repair.offline.regen.sandbox_unavailable'* ]]
}

# ── the host writer through the library ─────────────────────────────────

@test "writer: entries are installed and equal the real Debian entries" {
    osb_run offline_regen_run writer "$ROOT" "$ESP"
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    [ "$OFFLINE_REGEN_WROTE" -eq 2 ]
    [ "$(entries_in "$ESP")" = "$(printf 'debian-6.19.10+deb14-amd64.conf\ndebian-7.3.5+deb14-amd64.conf')" ]
    local f
    for f in "$OSB_FIXTURES"/offline-root-debian/expected/*.conf; do
        python3 -I - "$f" "$ESP/loader/entries/$(basename "$f")" <<'PY'
import sys
def fields(p):
    return {l.split(None, 1)[0]: l.split(None, 1)[1].strip() for l in open(p) if l.strip() and not l.startswith("#")}
a, b = fields(sys.argv[1]), fields(sys.argv[2])
assert a == b, (a, b)
PY
    done
}

@test "writer: a second run adds nothing and exits 3" {
    offline_regen_run writer "$ROOT" "$ESP" 2>/dev/null
    local before
    before=$(osb_tree_digest "$ESP")
    osb_run offline_regen_run writer "$ROOT" "$ESP"
    [ "$status" -eq 3 ]
    [ "$before" = "$(osb_tree_digest "$ESP")" ]
}

@test "writer: --dry-run lists the entries and writes nothing" {
    local before
    before=$(osb_tree_digest "$ESP")
    LAMBOOT_DRY_RUN=1 osb_run offline_regen_run writer "$ROOT" "$ESP"
    [ "$status" -eq 0 ]
    [[ "$output" == *"DRY-RUN: would write esp entry debian-7.3.5+deb14-amd64.conf"* ]]
    [ "$before" = "$(osb_tree_digest "$ESP")" ]
}

@test "writer: a kernel directory named with a quote and a touch command runs nothing and is skipped by name" {
    mkdir "$ROOT/usr/lib/modules/x';touch P;'"
    : > "$ROOT/boot/vmlinuz-x';touch P;'"
    : > "$ROOT/boot/initrd.img-x';touch P;'"
    local here="$PWD"
    cd "$BATS_TEST_TMPDIR"
    osb_run offline_regen_run writer "$ROOT" "$ESP"
    cd "$here"
    [ "$status" -eq 0 ]
    [ ! -e "$BATS_TEST_TMPDIR/P" ] && [ ! -e "$ROOT/P" ] && [ ! -e "$ESP/P" ]
    [ "$(entries_in "$ESP" | wc -l)" -eq 2 ]
    [[ "$output" == *"a kernel version never has"* ]]
}

@test "writer: a symlink loader -> /etc on the ESP is refused and nothing is written through it" {
    local host="$BATS_TEST_TMPDIR/host-etc"
    mkdir "$host"
    ln -s "$host" "$ESP/loader"
    osb_run offline_regen_run writer "$ROOT" "$ESP"
    [ "$status" -eq 6 ]
    [[ "$output" == *"symbolic link"* ]]
    [ -z "$(ls -A "$host")" ]
}

@test "writer: a symlinked entries directory inside the guest is never read or written" {
    mkdir -p "$ROOT/etc/real-target"
    ln -s /etc/real-target "$ROOT/boot/loader"
    osb_run offline_regen_run writer "$ROOT" "$ESP"
    [ -z "$(ls -A "$ROOT/etc/real-target")" ]
    [ -d "$ESP/loader/entries" ]
}

@test "writer: a UKI-only root writes no Type 1 entry and exits 3 naming the UKI" {
    local d="$BATS_TEST_TMPDIR/arch"
    mkdir -p "$d"
    cp -a "$OSB_FIXTURES/offline-root-arch-uki/." "$d/"
    osb_run offline_regen_run writer "$d/root" "$d/esp"
    [ "$status" -eq 3 ]
    [[ "$OFFLINE_REGEN_REASON" == *"boots through the UKI EFI/Linux/arch-linux.efi"* ]]
    [ ! -e "$d/esp/loader" ]
}

@test "writer: when root= can't be determined nothing is written and the reason says what is missing" {
    rm "$ROOT/etc/kernel/cmdline"
    printf '/dev/sda2 / ext4 defaults 0 1\nUUID=4A9F-0001 /boot/efi vfat defaults 0 1\n' > "$ROOT/etc/fstab"
    osb_run offline_regen_run writer "$ROOT" "$ESP"
    [ "$status" -eq 6 ]
    [[ "$OFFLINE_REGEN_REASON" == *"can't determine root="*"pass --root-uuid"* ]]
    [ ! -e "$ESP/loader" ]
    osb_run offline_regen_run writer "$ROOT" "$ESP" "" 4a9f6c93-f81e-4736-982a-bea00129918b
    [ "$status" -eq 0 ]
}

@test "writer: Fedora with systemd-boot gets the machine-id layout the distro writes" {
    local d="$BATS_TEST_TMPDIR/fedora"
    mkdir -p "$d"
    cp -a "$OSB_FIXTURES/offline-root-fedora-sdboot/." "$d/"
    osb_run offline_regen_run writer "$d/root" "$d/esp"
    [ "$status" -eq 0 ]
    local name=fbe49b20143341459f1742c282c002a3-7.2.11-300.fc45.x86_64.conf
    [ -f "$d/esp/loader/entries/$name" ]
    grep -q '^linux      /fbe49b20143341459f1742c282c002a3/7.2.11-300.fc45.x86_64/linux$' "$d/esp/loader/entries/$name"
    grep -q '^sort-key   fedora$' "$d/esp/loader/entries/$name"
}

@test "writer: an entry for a kernel with no initramfs on a non-UKI root is never written" {
    rm "$ROOT/boot/initrd.img-7.3.5+deb14-amd64"
    osb_run offline_regen_run writer "$ROOT" "$ESP"
    [ "$status" -eq 0 ]
    [ "$(entries_in "$ESP")" = "debian-6.19.10+deb14-amd64.conf" ]
    [[ "$output" == *"no initramfs"* ]]
}

# ── the gate, with the real sandbox ─────────────────────────────────────

@test "sandbox: the engine's entries are installed and equal the host writer's, field by field" {
    osb_require_sandbox
    osb_run offline_regen_run sandbox "$ROOT" "$ESP"
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    [ "$OFFLINE_REGEN_WROTE" -eq 2 ]
    [[ "$LAMBOOT_JSON_FINDINGS" != *engines_differ* ]]
    local f
    for f in "$OSB_FIXTURES"/offline-root-debian/expected/*.conf; do
        python3 -I - "$f" "$ESP/loader/entries/$(basename "$f")" <<'PY'
import sys
def fields(p):
    return {l.split(None, 1)[0]: l.split(None, 1)[1].strip() for l in open(p) if l.strip() and not l.startswith("#")}
assert fields(sys.argv[1]) == fields(sys.argv[2])
PY
    done
}

@test "sandbox: a second run adds no duplicates" {
    osb_require_sandbox
    offline_regen_run sandbox "$ROOT" "$ESP" 2>/dev/null
    local before
    before=$(osb_tree_digest "$ESP")
    osb_run offline_regen_run sandbox "$ROOT" "$ESP"
    [ "$status" -eq 3 ]
    [ "$before" = "$(osb_tree_digest "$ESP")" ]
    [ "$(entries_in "$ESP" | wc -l)" -eq 2 ]
}

@test "sandbox: an entry with an unknown key or an escape sequence discards the whole run" {
    osb_require_sandbox
    osb_new_case kernel-install-badentry
    local before
    before=$(osb_tree_digest "$ESP")
    osb_run offline_regen_run sandbox "$ROOT" "$ESP"
    [ "$status" -eq 4 ]
    [[ "$output" == *"unknown key"* ]]
    [[ "$output" == *"control character"* ]]
    [ "$before" = "$(osb_tree_digest "$ESP")" ]
    [[ "$LAMBOOT_JSON_FINDINGS" == *repair.offline.regen.output_rejected* ]]
}

@test "sandbox: an entries directory replaced by a link to a host directory is refused and the host is untouched" {
    osb_require_sandbox
    local host="$BATS_TEST_TMPDIR/host-dir"
    mkdir "$host"
    printf 'title x\nlinux /boot/vmlinuz-6.19.10+deb14-amd64\ninitrd /boot/initrd.img-6.19.10+deb14-amd64\n' > "$host/planted.conf"
    osb_new_case kernel-install-symlink
    printf '%s\n' "$host" > "$ROOT/etc/hostile-targets"
    osb_run offline_regen_run sandbox "$ROOT" "$ESP"
    [ "$status" -eq 4 ]
    [[ "$output" == *"symbolic link"* ]]
    [ "$(ls "$host")" = planted.conf ]
    [ ! -e "$ESP/loader" ]
}

@test "sandbox: an entry that is a link to a host file is refused" {
    osb_require_sandbox
    osb_new_case kernel-install-link-entry
    printf '%s\n' "$CANARY" > "$ROOT/etc/hostile-targets"
    osb_run offline_regen_run sandbox "$ROOT" "$ESP"
    [ "$status" -eq 4 ]
    [[ "$output" == *"not a regular file"* ]]
    [ "$(cat "$CANARY")" = "host secret" ]
    [ ! -e "$ESP/loader" ]
}

@test "sandbox: an entry with no initrd line, the UKI-only mistake, is refused" {
    osb_require_sandbox
    osb_new_case kernel-install-noinitrd
    osb_run offline_regen_run sandbox "$ROOT" "$ESP"
    [ "$status" -eq 4 ]
    [[ "$output" == *"no initrd"* ]]
    [ ! -e "$ESP/loader" ]
}

@test "sandbox: a kernel-install that hangs is killed, the run is discarded and the ESP is untouched" {
    osb_require_sandbox
    osb_new_case kernel-install-hang
    local before
    before=$(osb_tree_digest "$ESP")
    LAMBOOT_SANDBOX_TIMEOUT=2 osb_run offline_regen_run sandbox "$ROOT" "$ESP"
    [ "$status" -eq 4 ]
    [[ "$output" == *"ran longer than 2 seconds"* ]]
    [ "$before" = "$(osb_tree_digest "$ESP")" ]
    [[ "$LAMBOOT_JSON_FINDINGS" == *repair.offline.regen.sandbox_timeout* ]]
}

@test "sandbox: a hostile run leaves the host canary and the whole ESP as they were" {
    osb_require_sandbox
    osb_new_case kernel-install-probe
    cp "$OSB_FIXTURES/offline-root-sandbox/kernel-install-good" "$ROOT/usr/bin/kernel-install-good"
    local root_before
    root_before=$(osb_tree_digest "$ROOT")
    osb_run offline_regen_run sandbox "$ROOT" "$ESP"
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    [ "$(cat "$CANARY")" = "host secret" ]
    [ "$root_before" = "$(osb_tree_digest "$ROOT")" ]
    [ "$(entries_in "$ESP" | wc -l)" -eq 2 ]
    [ ! -e "$ESP/probe" ] && [ ! -e "$ESP/ran.txt" ]
}

@test "auto: with real bwrap and a guest kernel-install, the sandbox is the engine" {
    osb_require_sandbox
    osb_run offline_regen_run auto "$ROOT" "$ESP"
    [ "$status" -eq 0 ]
    [ "$OFFLINE_REGEN_ENGINE" = sandbox ]
}

# A sandbox's kernel-install reads root= from the running kernel or from
# findmnt, and neither answers for the target there.
@test "gate: a new entry that names another root is refused, the target's own is taken" {
    local uuid=4a9f6c93-f81e-4736-982a-bea00129918b
    mkdir -p "$OUT/esp/loader/entries"
    printf 'title x\nversion 7.3.5+deb14-amd64\nlinux /boot/vmlinuz-7.3.5+deb14-amd64\ninitrd /boot/initrd.img-7.3.5+deb14-amd64\noptions root=UUID=ext4 rw\n' > "$OUT/esp/loader/entries/x.conf"
    osb_run offline_regen_validate "$OUT" "$ROOT" "$ESP" "$uuid"
    [ "$status" -eq 4 ]
    [[ "$output" == *"root=UUID=ext4 is not the target's root filesystem"* ]]
    sed -i "s/UUID=ext4/UUID=$uuid/" "$OUT/esp/loader/entries/x.conf"
    osb_run offline_regen_validate "$OUT" "$ROOT" "$ESP" "$uuid"
    [ "$status" -eq 0 ]
}

@test "sandbox: under auto, entries with a wrong root= give way to the host writer" {
    osb_require_sandbox
    osb_new_case kernel-install-wrong-root
    osb_run offline_regen_run auto "$ROOT" "$ESP" "" 4a9f6c93-f81e-4736-982a-bea00129918b
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    [[ "$output" == *"using the host writer"* ]]
    ! grep -rq 'UUID=ext4' "$ESP/loader/entries"
    [ "$(entries_in "$ESP" | wc -l)" -eq 2 ]
}

@test "sandbox: asked for by name, entries with a wrong root= are refused and nothing is written" {
    osb_require_sandbox
    osb_new_case kernel-install-wrong-root
    local before
    before=$(osb_tree_digest "$ESP")
    osb_run offline_regen_run sandbox "$ROOT" "$ESP" "" 4a9f6c93-f81e-4736-982a-bea00129918b
    [ "$status" -eq 4 ]
    [ "$before" = "$(osb_tree_digest "$ESP")" ]
}
