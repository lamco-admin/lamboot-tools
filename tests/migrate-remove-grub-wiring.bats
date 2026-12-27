#!/usr/bin/env bats
# lamboot-migrate's use of the GRUB-removal engine. `to-lamboot --remove-grub`
# arms a removal that happens at the first boot where LamBoot proves itself;
# `--remove-grub=now` is the immediate form behind a typed word that no flag
# answers; `remove-grub status|--disarm|rollback` and the hidden
# `remove-grub-armed` (what the one-shot runs) call the engine and add nothing.
# Everything runs against the engine's fixture ESP and stand-ins.

load fixtures/small/migrate-grub-harness/helpers

setup() {
    mgr_setup
    ESP_BEFORE=$(grt_tree_sums "$ESP")
    KEPT_BEFORE=$(cd "$ESP/EFI/debian" && find . -maxdepth 1 -type f \( -iname 'shim*.efi' -o -iname 'mm*.efi' -o -iname 'fb*.efi' \) -printf '%f\n')
}

removed_nothing() {
    [ "$(grt_tree_sums "$ESP")" == "$ESP_BEFORE" ]
    mgr_no_removal
}

# Only GRUB's files leave the distribution's directory: the shim, MokManager,
# and the fallback program stay (the fixture's are compared before).
debian_grub_gone() {
    [ ! -e "$ESP/EFI/debian/grubx64.efi" ] || return 1
    [ ! -e "$ESP/EFI/debian/grub.cfg" ] || return 1
    local f
    for f in $KEPT_BEFORE; do
        [ -f "$ESP/EFI/debian/$f" ] || { echo "kept file missing: $f" >&2; return 1; }
    done
}

# ── arming ──────────────────────────────────────────────────────────────

@test "--remove-grub arms on a Debian tree and removes nothing" {
    mgr_run to-lamboot --remove-grub
    echo "$stderr" >&2
    [ "$status" -eq 0 ]
    [ -f "$(grt_armed_file)" ]
    removed_nothing
    [[ "$stderr" == *"armed: GRUB is removed automatically at the first boot where LamBoot proves it booted this system"* ]]
    [[ "$stderr" == *"remove-grub --disarm"* ]]
    grep -q '^lamboot-install ' "$STUB_LOG"
    [ -d "$ESP/EFI/debian" ]
}

@test "arming installs the one-shot through the engine, naming this tool's own path" {
    mgr_run to-lamboot --remove-grub
    [ "$status" -eq 0 ]
    unit="$LAMBOOT_GRUB_ROOT/etc/systemd/system/lamboot-migrate-remove-grub.service"
    [ -f "$unit" ]
    grep -q "^ExecStart=-.*lamboot-migrate remove-grub-armed" "$unit"
    grep -q "$MGR_TOOL remove-grub-armed" "$unit"
    grep -q '^systemctl enable ' "$STUB_LOG"
}

@test "the run's own backup directory and the engine's backup are one directory" {
    mgr_run to-lamboot --remove-grub
    [ "$status" -eq 0 ]
    [ "$(find "$LAMBOOT_BACKUP_ROOT" -mindepth 1 -maxdepth 1 -type d | wc -l)" -eq 1 ]
    dir=$(find "$LAMBOOT_BACKUP_ROOT" -mindepth 1 -maxdepth 1 -type d)
    [ -d "$dir/esp" ]
    [ -f "$dir/efi-vars.txt" ]
    [ -f "$dir/MANIFEST.json" ]
    [ -f "$dir/SUCCESS.flag" ]
}

@test "--yes, --auto and --force with --remove-grub arm and ask nothing" {
    mgr_run_closed to-lamboot --remove-grub --yes --auto --force
    [ "$status" -eq 0 ]
    [ -f "$(grt_armed_file)" ]
    removed_nothing
    [[ "$stderr" != *"type "* ]]
}

@test "a Fedora tree arms the Fedora packages and directory" {
    mgr_distro fedora
    ESP_BEFORE=$(grt_tree_sums "$ESP")
    mgr_run to-lamboot --remove-grub
    [ "$status" -eq 0 ]
    f=$(grt_armed_file)
    grep -q '"grub_esp_dir": "EFI/fedora"' "$f"
    grep -q '"name":"grub2-efi-x64"' "$f"
    ! grep -q '"name":"shim' "$f"
    removed_nothing
}

@test "an openSUSE tree arms the openSUSE packages and directory" {
    mgr_distro opensuse-tumbleweed
    ESP_BEFORE=$(grt_tree_sums "$ESP")
    mgr_run to-lamboot --remove-grub
    [ "$status" -eq 0 ]
    f=$(grt_armed_file)
    grep -q '"grub_esp_dir": "EFI/opensuse"' "$f"
    grep -q '"name":"grub2-x86_64-efi"' "$f"
    ! grep -q '"name":"shim' "$f"
    removed_nothing
}

@test "an Ubuntu tree arms the two GRUB packages and leaves the -bin and common packages" {
    mgr_distro ubuntu
    mgr_run to-lamboot --remove-grub
    [ "$status" -eq 0 ]
    f=$(grt_armed_file)
    grep -q '"name":"grub-efi-amd64"' "$f"
    grep -q '"name":"grub-efi-amd64-signed"' "$f"
    ! grep -q 'grub-efi-amd64-bin\|"name":"grub-common"\|grub2-common\|shim-signed' "$f"
}

@test "a proxmox-boot-tool host is refused with exit 4 before LamBoot is installed, and nothing is armed" {
    mkdir -p "$LAMBOOT_GRUB_ROOT/etc/kernel"; : > "$LAMBOOT_GRUB_ROOT/etc/kernel/proxmox-boot-uuids"
    mgr_run to-lamboot --remove-grub
    [ "$status" -eq 4 ]
    [[ "$stderr" == *"proxmox-boot-tool"* ]]
    [[ "$stderr" == *"Nothing was installed or removed"* ]]
    [ ! -e "$(grt_armed_file)" ]
    ! grep -q '^lamboot-install ' "$STUB_LOG"
    removed_nothing
}

@test "an already armed system is passed through as exit 3 and stays armed" {
    mgr_run to-lamboot --remove-grub
    [ "$status" -eq 0 ]
    first=$(cat "$(grt_armed_file)")
    mgr_run to-lamboot --remove-grub
    [ "$status" -eq 3 ]
    [[ "$stderr" == *"already armed"* ]]
    [ "$(cat "$(grt_armed_file)")" == "$first" ]
}

@test "a tree with no GRUB directory is exit 3 and says there is nothing to remove" {
    rm -rf "$ESP/EFI/debian"
    mgr_run to-lamboot --remove-grub
    [ "$status" -eq 3 ]
    [[ "$stderr" == *"nothing to remove"* ]]
    [ ! -e "$(grt_armed_file)" ]
}

@test "an unknown distro is refused with exit 4" {
    grt_os mystery
    mgr_run to-lamboot --remove-grub
    [ "$status" -eq 4 ]
    [ ! -e "$(grt_armed_file)" ]
}

@test "a missing tool the engine needs is exit 7" {
    rm -f "$T/stubs/lamboot-inspect"
    PATH="$T/stubs:/usr/bin:/bin"
    mgr_run to-lamboot --remove-grub
    [ "$status" -eq 7 ]
    [[ "$stderr" == *"lamboot-inspect"* ]]
    [ ! -e "$(grt_armed_file)" ]
}

@test "no init the one-shot can use is exit 6" {
    rm -rf "$LAMBOOT_GRUB_ROOT/run/systemd/system" "$LAMBOOT_GRUB_ROOT/etc/local.d"
    mgr_run to-lamboot --remove-grub
    [ "$status" -eq 6 ]
    [ ! -e "$(grt_armed_file)" ]
}

@test "the engine's refusal reaches the JSON envelope with its exit code and a finding id" {
    mkdir -p "$LAMBOOT_GRUB_ROOT/etc/kernel"; : > "$LAMBOOT_GRUB_ROOT/etc/kernel/proxmox-boot-uuids"
    mgr_run to-lamboot --remove-grub --json
    [ "$status" -eq 4 ]
    echo "$output" | jq -e '.exit_code == 4 or .summary.exit_code == 4' >/dev/null
    echo "$output" | jq -e '[.findings[].id] | index("migrate.remove_grub.refused")' >/dev/null
    echo "$output" | jq -e '.findings[] | select(.id == "migrate.remove_grub.refused") | .message | test("proxmox-boot-tool")' >/dev/null
}

@test "arming with --json carries the engine's state in the envelope" {
    mgr_run to-lamboot --remove-grub --json
    [ "$status" -eq 0 ]
    echo "$output" | jq -e '.findings[] | select(.id == "migrate.remove_grub.armed") | .context.state == "armed"' >/dev/null
    echo "$output" | jq -e '.findings[] | select(.id == "migrate.remove_grub.armed") | .context.esp_dir == "EFI/debian"' >/dev/null
    echo "$output" | jq -e '.backup_dir | length > 0' >/dev/null
}

@test "--dry-run prints the engine's plan and writes nothing" {
    mgr_run to-lamboot --remove-grub --dry-run
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"GRUB on Debian GNU/Linux"* ]]
    [[ "$stderr" == *"EFI/debian"* ]]
    [[ "$stderr" == *"dry run: would back up the ESP"* ]]
    [ ! -e "$LAMBOOT_GRUB_STATE_DIR" ]
    [ ! -e "$LAMBOOT_GRUB_ROOT/etc/systemd/system/lamboot-migrate-remove-grub.service" ]
    [ -z "$(find "$LAMBOOT_BACKUP_ROOT" -mindepth 1)" ]
    ! grep -q '^lamboot-install ' "$STUB_LOG"
    removed_nothing
}

@test "--dry-run on a proxmox-boot-tool host shows the refusal as exit 4" {
    mkdir -p "$LAMBOOT_GRUB_ROOT/etc/kernel"; : > "$LAMBOOT_GRUB_ROOT/etc/kernel/proxmox-boot-uuids"
    mgr_run to-lamboot --remove-grub --dry-run
    [ "$status" -eq 4 ]
    [ ! -e "$LAMBOOT_GRUB_STATE_DIR" ]
}

@test "--dry-run before LamBoot is installed prints the engine's plan, says what a real run checks, and exits 0" {
    rm -rf "$ESP/EFI/LamBoot"
    mgr_run to-lamboot --remove-grub --dry-run
    [ "$status" -eq 0 ]
    [[ "$stderr$output" == *"EFI/debian/grubx64.efi"* ]]
    [[ "$stderr" == *"LamBoot isn't installed"* ]]
    [ ! -e "$LAMBOOT_GRUB_STATE_DIR" ]
}

@test "a removal that would be refused stops before lamboot-install, in a real run too" {
    mkdir -p "$LAMBOOT_GRUB_ROOT/etc/kernel"; : > "$LAMBOOT_GRUB_ROOT/etc/kernel/proxmox-boot-uuids"
    for form in --remove-grub --remove-grub=now; do
        : > "$STUB_LOG"
        mgr_run to-lamboot "$form"
        [ "$status" -eq 4 ]
        ! grep -q '^lamboot-install ' "$STUB_LOG"
        [[ "$stderr" == *"Nothing was installed or removed"* ]]
        [ ! -e "$LAMBOOT_GRUB_STATE_DIR" ]
    done
    removed_nothing
}

@test "without --remove-grub nothing about the removal is touched" {
    mgr_run to-lamboot
    [ "$status" -eq 0 ]
    [ ! -e "$LAMBOOT_GRUB_STATE_DIR" ]
    [[ "$stderr" != *"GRUB removal"* ]]
    removed_nothing
}

# ── the immediate form ──────────────────────────────────────────────────

@test "--remove-grub=now with no word typed removes nothing and exits 5, whatever flags are given" {
    mgr_boot_through_lamboot
    mgr_run_closed to-lamboot --remove-grub=now --yes --auto --force
    [ "$status" -eq 5 ]
    removed_nothing
    [ ! -e "$(grt_armed_file)" ]
}

@test "--remove-grub=now with a wrong word, including yes, removes nothing" {
    mgr_boot_through_lamboot
    mgr_run_typed yes to-lamboot --remove-grub=now --yes
    [ "$status" -eq 5 ]
    removed_nothing
}

@test "--remove-grub=now after a proven LamBoot boot removes GRUB on the typed word" {
    mgr_boot_through_lamboot
    mgr_run_typed remove-grub to-lamboot --remove-grub=now
    echo "$stderr" >&2
    [ "$status" -eq 0 ]
    debian_grub_gone
    [ -d "$ESP/EFI/fedora" ]
    ! grt_nvram_has 0003
    ! grep -q '^grub-efi-amd64 ' "$STUB_PKGS"
    grep -q '^shim-signed ' "$STUB_PKGS"
}

@test "--remove-grub=now when this boot didn't go through LamBoot wants the other word" {
    mgr_run_typed remove-grub to-lamboot --remove-grub=now
    [ "$status" -eq 5 ]
    removed_nothing
    [[ "$stderr" == *"remove-grub-without-boot-test"* ]]
}

@test "--remove-grub=now --dry-run prints the plan, asks nothing and removes nothing" {
    mgr_boot_through_lamboot
    mgr_run_closed to-lamboot --remove-grub=now --dry-run
    [ "$status" -eq 0 ]
    removed_nothing
    [[ "$stderr" == *"dry run"* ]]
}

@test "plain --remove-grub arms even when this boot already went through LamBoot, and names the immediate form" {
    mgr_boot_through_lamboot
    mgr_run to-lamboot --remove-grub
    [ "$status" -eq 0 ]
    [ -f "$(grt_armed_file)" ]
    removed_nothing
    [[ "$stderr" == *"--remove-grub=now"* ]]
}

@test "an unknown value of --remove-grub is a usage error" {
    mgr_run to-lamboot --remove-grub=later
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"--remove-grub"* ]]
    [ ! -e "$LAMBOOT_GRUB_STATE_DIR" ]
}

@test "--preserve-grub after --remove-grub cancels the arming" {
    mgr_run to-lamboot --remove-grub --preserve-grub
    [ "$status" -eq 0 ]
    [ ! -e "$(grt_armed_file)" ]
}

# ── the one-shot, status, disarm, rollback ──────────────────────────────

@test "the first proven boot removes GRUB through the hidden entry the one-shot runs" {
    mgr_run to-lamboot --remove-grub
    [ "$status" -eq 0 ]
    mgr_boot_through_lamboot
    mgr_run remove-grub-armed
    [ "$status" -eq 0 ]
    debian_grub_gone
    [ -d "$ESP/EFI/fedora" ]
    ! grt_nvram_has 0003
    ! grep -q '^grub-efi-amd64 ' "$STUB_PKGS"
    grep -q '^grub-efi-amd64-bin ' "$STUB_PKGS"
    grep -q '^shim-signed ' "$STUB_PKGS"
    [ ! -e "$(grt_armed_file)" ]
    mgr_run remove-grub status
    [ "$status" -eq 0 ]
    [[ "$output" == *"removed at"* ]]
}

@test "the same boot that armed the removal doesn't remove anything" {
    mgr_run to-lamboot --remove-grub
    mgr_boot_through_lamboot
    printf 'bootBeforeArming\n' > "$LAMBOOT_GRUB_BOOT_ID_FILE"
    mgr_run remove-grub-armed
    [ "$status" -eq 0 ]
    [ -d "$ESP/EFI/debian" ]
    [ -f "$(grt_armed_file)" ]
}

@test "a boot that didn't go through LamBoot removes nothing, says which proof failed and disarms" {
    mgr_run to-lamboot --remove-grub
    printf 'bootAfterReboot\n' > "$LAMBOOT_GRUB_BOOT_ID_FILE"
    mgr_run remove-grub-armed
    [ "$status" -eq 0 ]
    removed_nothing
    [ ! -e "$(grt_armed_file)" ]
    mgr_run remove-grub status
    [[ "$output" == *"disarmed"* ]]
    [[ "$output" == *"Failed proof: P1"* ]]
}

@test "remove-grub-armed with nothing armed says so, changes nothing and exits 0" {
    mgr_run remove-grub-armed
    [ "$status" -eq 0 ]
    removed_nothing
}

@test "remove-grub-armed prints no banner and no JSON" {
    mgr_run to-lamboot --remove-grub
    mgr_run remove-grub-armed --json
    [ "$status" -eq 0 ]
    [ -z "$output" ]
}

@test "remove-grub status says not armed on a machine that never armed" {
    mkdir -p "$LAMBOOT_GRUB_STATE_DIR"
    mgr_run remove-grub status
    [ "$status" -eq 0 ]
    [[ "$output" == *"not armed"* ]]
}

@test "remove-grub with no word is the same as status" {
    mgr_run to-lamboot --remove-grub
    mgr_run remove-grub
    [ "$status" -eq 0 ]
    [[ "$output" == *"armed since"* ]]
}

@test "remove-grub status of an armed removal names the directory and how to cancel" {
    mgr_run to-lamboot --remove-grub
    mgr_run remove-grub status
    [ "$status" -eq 0 ]
    [[ "$output" == *"armed since"* ]]
    [[ "$output" == *"EFI/debian"* ]]
    [[ "$output" == *"remove-grub --disarm"* ]]
}

@test "remove-grub status --json is the engine's state in the envelope" {
    mgr_run to-lamboot --remove-grub
    mgr_run remove-grub status --json
    [ "$status" -eq 0 ]
    echo "$output" | jq -e '.findings[] | select(.id == "migrate.remove_grub.status") | .context.state == "armed"' >/dev/null
    echo "$output" | jq -e '.findings[] | select(.id == "migrate.remove_grub.status") | .context.esp_dir == "EFI/debian"' >/dev/null
}

@test "remove-grub --disarm cancels an armed removal and removes nothing" {
    mgr_run to-lamboot --remove-grub
    mgr_run remove-grub --disarm
    [ "$status" -eq 0 ]
    [ ! -e "$(grt_armed_file)" ]
    [ ! -e "$LAMBOOT_GRUB_ROOT/etc/systemd/system/lamboot-migrate-remove-grub.service" ]
    removed_nothing
    mgr_run remove-grub status
    [[ "$output" == *"disarmed"* ]]
}

@test "remove-grub --disarm with nothing armed is exit 3" {
    mgr_run remove-grub --disarm
    [ "$status" -eq 3 ]
    [[ "$stderr" == *"isn't armed"* ]]
}

@test "remove-grub --disarm --dry-run changes nothing" {
    mgr_run to-lamboot --remove-grub
    mgr_run remove-grub --disarm --dry-run
    [ "$status" -eq 0 ]
    [ -f "$(grt_armed_file)" ]
}

@test "remove-grub rollback restores what the removal recorded, on the typed word" {
    mgr_run to-lamboot --remove-grub
    mgr_boot_through_lamboot
    mgr_run remove-grub-armed
    before=$(grt_tree_sums "$ESP" | grep -v '/EFI/LamBoot/')
    debian_grub_gone
    mgr_run_typed restore-grub remove-grub rollback
    echo "$stderr" >&2
    [ "$status" -eq 0 ]
    [ -f "$ESP/EFI/debian/shimx64.efi" ]
    [ -f "$ESP/EFI/debian/grubx64.efi" ]
    grt_nvram_has 0003
    [[ "$stderr" == *"GRUB is back"* ]]
}

@test "remove-grub rollback with no word typed restores nothing and exits 5" {
    mgr_run to-lamboot --remove-grub
    mgr_boot_through_lamboot
    mgr_run remove-grub-armed
    mgr_run_closed remove-grub rollback
    [ "$status" -eq 5 ]
    debian_grub_gone
    mgr_run_closed remove-grub rollback --auto --force
    [ "$status" -eq 5 ]
    debian_grub_gone
}

@test "remove-grub rollback --yes restores GRUB with stdin closed and says --yes answered" {
    mgr_run to-lamboot --remove-grub
    mgr_boot_through_lamboot
    mgr_run remove-grub-armed
    mgr_run_closed remove-grub rollback --yes
    echo "$stderr" >&2
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"confirmation given by --yes"* ]]
    [ -f "$ESP/EFI/debian/shimx64.efi" ]
    grt_nvram_has 0003
}

@test "remove-grub rollback --yes --dry-run restores nothing" {
    mgr_run to-lamboot --remove-grub
    mgr_boot_through_lamboot
    mgr_run remove-grub-armed
    mgr_run_closed remove-grub rollback --yes --dry-run
    [ "$status" -eq 0 ]
    debian_grub_gone
}

@test "remove-grub rollback of an armed removal that hasn't run disarms it" {
    mgr_run to-lamboot --remove-grub
    mgr_run remove-grub rollback
    [ "$status" -eq 0 ]
    [ ! -e "$(grt_armed_file)" ]
    [ -d "$ESP/EFI/debian" ]
}

@test "remove-grub rollback with nothing recorded is exit 3" {
    mgr_run remove-grub rollback
    [ "$status" -eq 3 ]
}

@test "rollback with the backup directory of a removed GRUB goes to the engine" {
    mgr_run to-lamboot --remove-grub
    mgr_boot_through_lamboot
    mgr_run remove-grub-armed
    dir=$(find "$LAMBOOT_BACKUP_ROOT" -mindepth 1 -maxdepth 1 -type d)
    [ -f "$dir/grub-removal/REMOVAL.json" ]
    mgr_run_typed restore-grub rollback --backup-dir "$dir"
    echo "$stderr" >&2
    [ "$status" -eq 0 ]
    [ -f "$ESP/EFI/debian/shimx64.efi" ]
    ! grep -q '^sgdisk\|^dd ' "$STUB_LOG"
}

@test "rollback of a to-lamboot backup with no removal still names lamboot-install --remove" {
    mgr_run to-lamboot
    dir=$(find "$LAMBOOT_BACKUP_ROOT" -mindepth 1 -maxdepth 1 -type d)
    mgr_run rollback --backup-dir "$dir"
    [ "$status" -eq 4 ]
    [[ "$stderr" == *"lamboot-install --remove"* ]]
}

@test "status shows the removal as a finding with the engine's state" {
    mgr_run to-lamboot --remove-grub
    mgr_run status --json
    [ "$status" -eq 0 ]
    echo "$output" | jq -e '.findings[] | select(.id == "migrate.status.grub_removal") | .context.state == "armed"' >/dev/null
}

@test "status on a machine that never armed says not armed" {
    mkdir -p "$LAMBOOT_GRUB_STATE_DIR"
    mgr_run status --json
    echo "$output" | jq -e '.findings[] | select(.id == "migrate.status.grub_removal") | .context.state == "not_armed"' >/dev/null
}

@test "--reboot with an armed removal says the reboot is what lets LamBoot prove itself" {
    mgr_run to-lamboot --remove-grub --reboot --dry-run
    [ "$status" -eq 0 ]
    mgr_run to-lamboot --remove-grub --reboot --yes
    echo "$stderr" >&2
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"This reboot is what lets LamBoot prove itself"* ]]
    grep -q '^systemctl reboot' "$STUB_LOG"
}

# ── what the arguments may be ───────────────────────────────────────────

@test "remove-grub takes status, rollback and --disarm, and nothing else" {
    mgr_run remove-grub frobnicate
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"status, rollback"* ]]
}

@test "--disarm belongs to remove-grub" {
    mgr_run to-lamboot --disarm
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"--disarm belongs to remove-grub"* ]]
}

@test "remove-grub needs root" {
    run --separate-stderr bash -c 'cd "$1" && env -u LAMBOOT_GRUB_FAKE_ROOT LAMBOOT_LIB_DIR="$2" bash "$3" remove-grub status </dev/null' _ "$T" "$LAMBOOT_LIB_DIR" "$MGR_TOOL"
    [ "$status" -eq 7 ]
}

# ── a removal that can't run ────────────────────────────────────────────

@test "every command warns about an armed removal that can't run, and --disarm cancels it" {
    mgr_run to-lamboot --remove-grub
    [ "$status" -eq 0 ]
    rm "$LAMBOOT_GRUB_ROOT/etc/systemd/system/lamboot-migrate-remove-grub.service"
    mgr_run status
    [[ "$stderr" == *"the armed GRUB removal can't run"*"remove-grub --disarm"* ]]
    mgr_run status --json
    [[ "$output" == *"migrate.remove_grub.stale"* ]]
    mgr_run remove-grub --json
    [[ "$output" == *"migrate.remove_grub.stale"* ]]
    mgr_run remove-grub --disarm
    [ "$status" -eq 0 ]
    [[ "$stderr" != *"can't run"* ]]
    mgr_run status
    [[ "$stderr" != *"can't run"* ]]
    removed_nothing
}

@test "a second --remove-grub refuses before anything is installed, and says since when and how to cancel" {
    mgr_run to-lamboot --remove-grub
    [ "$status" -eq 0 ]
    since=$(sed -n 's/^  "armed_at": "\(.*\)",$/\1/p' "$(grt_armed_file)")
    [ -n "$since" ]
    : > "$STUB_LOG"
    mgr_run to-lamboot --remove-grub
    [ "$status" -eq 3 ]
    [[ "$stderr" == *"already armed (since $since)"* ]]
    [[ "$stderr" == *"lamboot-migrate remove-grub --disarm"* ]]
    [[ "$stderr" == *"Nothing was installed or removed"* ]]
    ! grep -q '^lamboot-install ' "$STUB_LOG"
}

@test "--dry-run --remove-grub doesn't report an installation" {
    mgr_run to-lamboot --remove-grub --dry-run
    [ "$status" -eq 0 ]
    [[ "$stderr" != *"LamBoot installed. Reboot to test."* ]]
    [[ "$stderr" == *"dry run: nothing was installed"* ]]
}

@test "status calls a removal that finished with problems partial, not removed" {
    mkdir -p "$LAMBOOT_GRUB_STATE_DIR"; chmod 0700 "$LAMBOOT_GRUB_STATE_DIR"
    printf '{\n  "schema": 1,\n  "outcome": "partial",\n  "mode": "armed_boot",\n  "at": "2026-12-25T00:00:00Z"\n}\n' > "$(grt_attempt_file)"
    mgr_run status
    [[ "$stderr$output" == *"GRUB removal: partial"* ]]
}

@test "--dry-run on a system with no GRUB says what the real run says, with its exit code" {
    rm -rf "$ESP/EFI/debian" "$ESP/EFI/LamBoot"
    mgr_run to-lamboot --remove-grub --dry-run
    [ "$status" -eq 3 ] || { echo "$stderr"; return 1; }
    [[ "$stderr" == *"nothing to remove"* ]]
    [[ "$stderr" != *"arms the removal"* ]]
    [ ! -e "$LAMBOOT_GRUB_STATE_DIR" ]
}

@test "a run that disabled GRUB ends by saying disabled" {
    printf 'shim-signed\n' > "$T/collateral"
    export STUB_COLLATERAL="$T/collateral"
    mgr_boot_through_lamboot
    mgr_run_typed remove-grub to-lamboot --remove-grub=now
    [ "$status" -eq 0 ] || { echo "$stderr"; return 1; }
    [[ "$stderr$output" == *"GRUB was disabled after this run"* ]] || { echo "$stderr$output"; return 1; }
    [[ "$stderr$output" != *"GRUB was removed after this run"* ]]
}
