#!/usr/bin/env bats
# lib/lamboot-grub-removal.sh: arming the one-shot, the purge list, status, disarm.
# Arming checks every precondition, backs up, writes the armed state and installs
# the one-shot, and removes nothing: no stub that deletes or purges is called.

load fixtures/small/grub-removal-harness/helpers
load support/noseek-efivars
load support/manpages

setup() { grt_setup; }

# A call that changes firmware or packages starts with MUTATE in the stub log.
no_removal_call() { [[ "$(grt_mutations)" == 0 ]]; }

@test "arming as a plain user is refused with 7 and writes nothing" {
    run --separate-stderr env -u LAMBOOT_GRUB_FAKE_ROOT bash "$GRT_HARNESS/call.sh" grub_removal_arm "$ESP" "$GRT_TOOL" < /dev/null
    [ "$status" -eq 7 ]
    [[ "$stderr" == *"needs root"* ]]
    [ ! -e "$LAMBOOT_GRUB_STATE_DIR" ]
    no_removal_call
}

@test "arming calls no removal stub at all and leaves the ESP and the firmware as they were" {
    before=$(grt_tree_sums "$ESP"); nvram_before=$(cat "$STUB_NVRAM"/entries/* "$STUB_NVRAM/order")
    grt_arm
    [ "$status" -eq 0 ]
    no_removal_call
    # Every package-manager call is a simulation or a query.
    ! grep -E '^(apt-get|rpm|pacman|dnf|zypper|dpkg) ' "$STUB_LOG" | grep -vE ' (-s|--test|-q|-Q|-Rp|-W) ' | grep -E 'purge|-e |-R|remove'
    [ "$(grt_tree_sums "$ESP" | grep -v '/EFI/LamBoot/')" == "$(printf '%s\n' "$before" | grep -v '/EFI/LamBoot/')" ]
    [ "$(cat "$STUB_NVRAM"/entries/* "$STUB_NVRAM/order")" == "$nvram_before" ]
    [ -d "$ESP/EFI/debian" ]
}

@test "arming writes a root-only armed state that names the running distro's GRUB and nothing else" {
    grt_require_jq
    grt_arm
    [ "$status" -eq 0 ]
    f=$(grt_armed_file)
    [ "$(stat -c %a "$f")" == 600 ]; [ "$(stat -c %a "$LAMBOOT_GRUB_STATE_DIR")" == 700 ]
    grt_json_ok "$f"
    [ "$(jq -r .kind "$f")" == lamboot-remove-grub-armed ]
    [ "$(jq -r .distro_id "$f")" == debian ]
    [ "$(jq -r .grub_esp_dir "$f")" == EFI/debian ]
    [ "$(jq -r '.grub_nvram_entries | length' "$f")" == 1 ]
    [ "$(jq -r '.grub_nvram_entries[0].number' "$f")" == 0003 ]
    [ "$(jq -r '.grub_nvram_entries[0].loader' "$f")" == '\EFI\debian\shimx64.efi' ]
    [ "$(jq -r '[.grub_packages[].name] | sort | join(" ")' "$f")" == "grub-efi-amd64 grub-efi-amd64-signed" ]
    [ "$(jq -r .lamboot_entry "$f")" == 0005 ]
    [ "$(jq -r .lamboot_sha256 "$f")" == "$(sha256sum "$ESP/EFI/LamBoot/lambootx64.efi" | cut -d' ' -f1)" ]
    [ "$(jq -r .boot_id_at_arming "$f")" == bootBeforeArming ]
    # The other distro's directory and entry are listed as left, with a reason.
    [ "$(jq -r '[.left[] | select(.item == "EFI/fedora")] | length' "$f")" == 1 ]
}

@test "arming takes a verified ESP snapshot and an NVRAM listing through the shared functions" {
    grt_arm
    [ "$status" -eq 0 ]
    f=$(grt_armed_file)
    bdir=$(grep -o '"backup_dir": "[^"]*"' "$f" | cut -d'"' -f4)
    [ -f "$bdir/SUCCESS.flag" ]
    [ -f "$bdir/nvram-efibootmgr.txt" ]
    grep -q 'Boot0003\* debian' "$bdir/nvram-efibootmgr.txt"
    run bash -c "source '$LAMBOOT_LIB_DIR/lamboot-toolkit-lib.sh'; source '$LAMBOOT_LIB_DIR/lamboot-esp-snapshot.sh'; esp_snapshot_verify '$bdir/esp'"
    [ "$status" -eq 0 ]
    [ -f "$bdir/esp/esp-manifest.tsv" ]
    grep -q 'EFI/debian/grubx64.efi' "$bdir/esp/esp-manifest.tsv"
}

@test "arming installs and enables the one-shot unit, generated from the library" {
    grt_arm
    [ "$status" -eq 0 ]
    unit="$LAMBOOT_GRUB_ROOT/etc/systemd/system/lamboot-migrate-remove-grub.service"
    [ -f "$unit" ]
    grep -qx 'Type=oneshot' "$unit"
    grep -qx 'ConditionFirmware=uefi' "$unit"
    grep -qx "ConditionPathExists=$LAMBOOT_GRUB_STATE_DIR/remove-grub.armed.json" "$unit"
    grep -qx "RequiresMountsFor=$ESP" "$unit"
    grep -qx 'After=multi-user.target lamboot-mark-success.service' "$unit"
    grep -qx 'Wants=lamboot-mark-success.service' "$unit"
    grep -qx "ExecStart=-$GRT_TOOL remove-grub-armed" "$unit"
    grep -qx 'WantedBy=multi-user.target' "$unit"
    grep -q '^systemctl enable lamboot-migrate-remove-grub.service' "$STUB_LOG"
    [ -e "$STUB_STATE/enabled/lamboot-migrate-remove-grub.service" ]
}

@test "the generated unit passes systemd-analyze verify" {
    lbt_need systemd-analyze
    grt_arm
    [ "$status" -eq 0 ]
    local unit="$LAMBOOT_GRUB_ROOT/etc/systemd/system/lamboot-migrate-remove-grub.service"
    # --man=no: verify would look the page up with man(1), where only an
    # installed package puts it. That the page ships is checked here instead.
    assert_documentation_pages "$unit"
    run --separate-stderr systemd-analyze verify --man=no "$unit"
    [[ "$stderr" != *lamboot-migrate-remove-grub* ]]
}

@test "arming refuses when the one-shot can't be enabled, and leaves nothing armed" {
    STUB_FAIL=enable grt_arm
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"one-shot couldn't be installed"* ]]
    [ ! -e "$(grt_armed_file)" ]
    [ ! -e "$LAMBOOT_GRUB_ROOT/etc/systemd/system/lamboot-migrate-remove-grub.service" ]
}

@test "a second arm is refused with 3 and changes nothing" {
    grt_arm; [ "$status" -eq 0 ]
    sum=$(sha256sum "$(grt_armed_file)")
    grt_arm
    [ "$status" -eq 3 ]
    [[ "$stderr" == *"already armed"* ]]
    [ "$(sha256sum "$(grt_armed_file)")" == "$sum" ]
}

@test "--dry-run arms nothing and writes nothing" {
    GRT_FLAGS="LAMBOOT_DRY_RUN=1" grt_arm
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"dry run"* ]]
    [ ! -e "$LAMBOOT_GRUB_STATE_DIR" ]
    [ -z "$(ls -A "$LAMBOOT_BACKUP_ROOT")" ]
    no_removal_call
}

@test "a proxmox-boot-tool host is refused, whatever the flags" {
    mkdir -p "$LAMBOOT_GRUB_ROOT/etc/kernel"; : > "$LAMBOOT_GRUB_ROOT/etc/kernel/proxmox-boot-uuids"
    GRT_FLAGS="LAMBOOT_YES=1 LAMBOOT_FORCE=1 LAMBOOT_AUTO=1" grt_arm
    [ "$status" -eq 4 ]
    [[ "$stderr" == *"proxmox-boot-tool"* ]]
    [[ "$stderr" == *"which packages such a host can lose"* ]]
    [ ! -e "$LAMBOOT_GRUB_STATE_DIR" ]
}

@test "arming is refused where LamBoot isn't installed" {
    rm -rf "$ESP/EFI/LamBoot"
    grt_arm
    [ "$status" -eq 4 ]
    [[ "$stderr" == *"LamBoot isn't installed"* ]]
}

@test "arming is refused when no firmware entry starts LamBoot" {
    rm -f "$STUB_NVRAM/entries/0005"; printf '0003,0004,0001\n' > "$STUB_NVRAM/order"
    grt_arm
    [ "$status" -eq 4 ]
    [[ "$stderr" == *"no firmware boot entry starts LamBoot"* ]]
}

@test "arming is refused when LamBoot's install manifest is missing" {
    rm -f "$ESP/EFI/LamBoot/.install-manifest"
    grt_arm
    [ "$status" -eq 4 ]
    [[ "$stderr" == *"install manifest"* ]]
}

@test "arming is refused on a distro the tool can't name a GRUB directory for" {
    grt_os mystery
    grt_arm
    [ "$status" -eq 4 ]
    [[ "$stderr" == *"mystery"* ]]
    [ ! -e "$LAMBOOT_GRUB_STATE_DIR" ]
}

@test "arming is refused on Alpine, which has none of the package tools the engine knows" {
    grt_os alpine
    grt_arm
    [ "$status" -eq 4 ]
    [[ "$stderr" == *"no package family"* ]]
    [ ! -e "$LAMBOOT_GRUB_STATE_DIR" ]
}

@test "a Pop!_OS directory with a machine suffix is found by its prefix, and the family comes from the distro id" {
    grt_os pop
    rm -rf "$ESP/EFI/debian" "$STUB_NVRAM/entries/0003"; printf '0005,0004,0001\n' > "$STUB_NVRAM/order"
    mkdir -p "$ESP/EFI/Pop_OS-1234abcd"; echo g > "$ESP/EFI/Pop_OS-1234abcd/grubx64.efi"
    grt_arm
    [ "$status" -eq 0 ]
    grep -q '"grub_esp_dir": "EFI/Pop_OS-1234abcd"' "$(grt_armed_file)"
}

@test "arming is a no-op (3) when the running distro has no GRUB directory on the ESP" {
    rm -rf "$ESP/EFI/debian"; rm -f "$STUB_NVRAM/entries/0003"
    grt_arm
    [ "$status" -eq 3 ]
    [[ "$stderr" == *"nothing to remove"* ]]
}

@test "arming is refused when two directories could be the distro's GRUB" {
    grt_os arch
    mkdir -p "$ESP/EFI/GRUB" "$ESP/EFI/arch"; echo g > "$ESP/EFI/GRUB/grubx64.efi"; echo a > "$ESP/EFI/arch/grubx64.efi"
    printf '%s\n' 'grub 2' 'efibootmgr 18' > "$STUB_PKGS"
    grt_arm
    [ "$status" -eq 4 ]
    [[ "$stderr" == *"more than one ESP directory"* ]]
}

@test "arming is refused when a file LamBoot's manifest lists sits inside the candidate directory" {
    printf 'sha256:%s  EFI/debian/shimx64.efi\n' "$(sha256sum "$ESP/EFI/debian/shimx64.efi" | cut -d' ' -f1)" >> "$ESP/EFI/LamBoot/.install-manifest"
    grt_arm
    [ "$status" -eq 4 ]
    [[ "$stderr" == *"install manifest lists a file inside EFI/debian"* ]]
}

@test "an efibootmgr 17 listing, with the loader inside File(), is read the same way" {
    grt_require_jq
    printf 'Boot0003* debian\tHD(1,GPT,%s,0x800,0x1e8000)/File(\\EFI\\debian\\shimx64.efi)\n' "$GRT_GUID" > "$STUB_NVRAM/entries/0003"
    grt_arm
    [ "$status" -eq 0 ]
    [ "$(jq -r '.grub_nvram_entries[0].number' "$(grt_armed_file)")" == 0003 ]
    [ "$(jq -r '.grub_nvram_entries[0].loader' "$(grt_armed_file)")" == '\EFI\debian\shimx64.efi' ]
}

@test "a purge that would drag shim out arms disabling instead, and says which" {
    printf 'shim-signed\n' > "$T/collateral"
    STUB_COLLATERAL="$T/collateral" grt_arm
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"would also remove: shim-signed"* ]]
    [ "$(jq -r .removal_mode "$(grt_armed_file)")" == disabled ]
    [ "$(jq -r '.grub_packages | length' "$(grt_armed_file)")" == 0 ]
}

@test "arming is refused when lamboot-inspect isn't installed" {
    rm -f "$T/stubs/lamboot-inspect"
    PATH="$T/stubs:/usr/bin:/bin" grt_arm
    [ "$status" -eq 7 ]
    [[ "$stderr" == *"lamboot-inspect is needed"* ]]
}

@test "arming is refused with 6 where there is neither systemd nor an OpenRC local service" {
    rm -rf "$LAMBOOT_GRUB_ROOT/run/systemd"
    grt_arm
    [ "$status" -eq 6 ]
    [[ "$stderr" == *"neither systemd nor an OpenRC"* ]]
}

@test "on OpenRC the one-shot is a local.d script and proof P3 is recorded as not applicable" {
    grt_require_jq
    rm -rf "$LAMBOOT_GRUB_ROOT/run/systemd"
    mkdir -p "$LAMBOOT_GRUB_ROOT/etc/runlevels/default"; : > "$LAMBOOT_GRUB_ROOT/etc/runlevels/default/local"
    grt_arm
    [ "$status" -eq 0 ]
    s="$LAMBOOT_GRUB_ROOT/etc/local.d/50-lamboot-remove-grub.start"
    [ -x "$s" ]
    grep -q "remove-grub-armed" "$s"
    [ "$(jq -r .init "$(grt_armed_file)")" == openrc ]
    ! grep -q '^systemctl' "$STUB_LOG"
}

# ── the purge list ──────────────────────────────────────────────────────────

@test "the purge list never contains a shim package, for every package family" {
    for fam in apt dnf zypper pacman; do
        run bash "$GRT_HARNESS/call.sh" grub_removal_purge_list "$fam"
        [ "$status" -eq 0 ]
        [ -n "$output" ]
        [[ "$output" != *shim* ]]
    done
}

@test "the purge list holds nothing LamBoot's installer, hooks or Secure Boot chain use" {
    for fam in apt dnf zypper pacman; do
        run bash "$GRT_HARNESS/call.sh" grub_removal_purge_list "$fam"
        for kept in shim-signed shim-signed-common shim-x64 shim efibootmgr mokutil os-prober grub-common grub2-common grub-efi-amd64-bin grub2-tools; do
            [[ " $output " != *" $kept "* ]]
        done
    done
}

@test "an unknown family has no purge list" {
    run bash "$GRT_HARNESS/call.sh" grub_removal_purge_list nonsense
    [ "$status" -eq 1 ]
}

@test "the family follows the distro: Debian, Ubuntu, Fedora, openSUSE, Arch, Artix and Devuan get their own package names" {
    declare -A want=([artix]=grub [devuan]=grub-efi-amd64 [debian]=grub-efi-amd64 [ubuntu]=grub-efi-amd64 [fedora]=grub2-efi-x64 [opensuse-tumbleweed]=grub2-x86_64-efi [arch]=grub)
    declare -A pkgs=([artix]='grub 1' [devuan]='grub-efi-amd64 1' [debian]='grub-efi-amd64 1' [ubuntu]='grub-efi-amd64 1' [fedora]='grub2-efi-x64 1' [opensuse-tumbleweed]='grub2-x86_64-efi 1' [arch]='grub 1')
    declare -A dirs=([artix]=artix [devuan]=devuan [debian]=debian [ubuntu]=ubuntu [fedora]=fedora [opensuse-tumbleweed]=opensuse [arch]=GRUB)
    for id in debian ubuntu fedora opensuse-tumbleweed arch artix devuan; do
        rm -rf "$LAMBOOT_GRUB_STATE_DIR"; rm -rf "$ESP/EFI/debian" "$ESP/EFI/fedora" "$ESP/EFI/ubuntu" "$ESP/EFI/opensuse" "$ESP/EFI/GRUB" "$ESP/EFI/artix" "$ESP/EFI/devuan"
        d="${dirs[$id]}"; mkdir -p "$ESP/EFI/$d"; echo x > "$ESP/EFI/$d/grubx64.efi"
        rm -f "$STUB_NVRAM"/entries/0003 "$STUB_NVRAM"/entries/0004; printf '0005,0001\n' > "$STUB_NVRAM/order"
        grt_os "$id"
        printf '%s\n' "${pkgs[$id]}" 'efibootmgr 18' 'shim-signed 1' 'shim-x64 1' 'shim 1' 'shim-signed-common 1' > "$STUB_PKGS"
        grt_arm
        [ "$status" -eq 0 ]
        grep -q "\"name\":\"${want[$id]}\"" "$(grt_armed_file)"
        ! grep -A9 '"grub_packages"' "$(grt_armed_file)" | grep -q '"name":"shim'
        rm -f "$(grt_armed_file)"
    done
}

# ── status and disarm ───────────────────────────────────────────────────────

@test "status says not armed on a machine that never armed" {
    mkdir -p "$LAMBOOT_GRUB_STATE_DIR"
    grt_call grub_removal_status
    [ "$status" -eq 0 ]
    [[ "$output" == *"not armed"* ]]
}

@test "status of an armed removal names since when, which GRUB, and how to cancel" {
    grt_arm
    grt_call grub_removal_status
    [ "$status" -eq 0 ]
    [[ "$output" == *"armed since 20"* ]]
    [[ "$output" == *"EFI/debian"* ]]
    [[ "$output" == *"1 firmware entry"* ]]
    [[ "$output" == *"remove-grub --disarm"* ]]
}

@test "status --json validates and carries the state" {
    grt_require_jq
    grt_arm
    grt_call grub_removal_status_json
    [ "$status" -eq 0 ]
    printf '%s' "$output" | jq -e . >/dev/null
    [ "$(printf '%s' "$output" | jq -r .state)" == armed ]
    [ "$(printf '%s' "$output" | jq -r .esp_dir)" == EFI/debian ]
    [ "$(printf '%s' "$output" | jq -r .armed_entries)" == 1 ]
}

@test "status --json of a machine that never armed validates too" {
    grt_require_jq
    mkdir -p "$LAMBOOT_GRUB_STATE_DIR"
    grt_call grub_removal_status_json
    [ "$status" -eq 0 ]
    [ "$(printf '%s' "$output" | jq -r .state)" == not_armed ]
    [ "$(printf '%s' "$output" | jq -r .armed_entries)" == null ]
}

@test "status as a plain user says it needs root" {
    run --separate-stderr env -u LAMBOOT_GRUB_FAKE_ROOT bash "$GRT_HARNESS/call.sh" grub_removal_status < /dev/null
    [ "$status" -eq 7 ]
}

@test "disarm removes the state and the unit, restores nothing, and status says who disarmed it" {
    grt_arm
    ESP_BEFORE=$(grt_tree_sums "$ESP")
    grt_call grub_removal_disarm
    [ "$status" -eq 0 ]
    [ ! -e "$(grt_armed_file)" ]
    [ ! -e "$LAMBOOT_GRUB_ROOT/etc/systemd/system/lamboot-migrate-remove-grub.service" ]
    [ ! -e "$STUB_STATE/enabled/lamboot-migrate-remove-grub.service" ]
    no_removal_call
    [ "$(grt_tree_sums "$ESP")" == "$ESP_BEFORE" ]
    grt_call grub_removal_status
    [[ "$output" == *"disarmed (disarmed by user)"* ]]
}

@test "disarm of something that isn't armed is a no-op (3)" {
    grt_call grub_removal_disarm
    [ "$status" -eq 3 ]
}

@test "after a disarm the removal can be armed again" {
    grt_arm; [ "$status" -eq 0 ]
    grt_call grub_removal_disarm; [ "$status" -eq 0 ]
    grt_arm
    [ "$status" -eq 0 ]
    [ -f "$(grt_armed_file)" ]
}

@test "the engine's seams are ignored when it runs as root" {
    # A user namespace gives uid 0 without privileges; only a path resolver runs.
    command -v unshare >/dev/null && unshare -r true 2>/dev/null || skip "no unprivileged user namespace"
    run unshare -r env LAMBOOT_GRUB_STATE_DIR=/tmp/poison LAMBOOT_GRUB_ROOT=/tmp/poison LAMBOOT_EFIVARS_DIR=/tmp/poison \
        LAMBOOT_GRUB_TIMEOUT=1 LAMBOOT_GRUB_TEST_HOOK=/bin/true LAMBOOT_GRUB_BOOT_ID_FILE=/tmp/poison bash -c "
        source '$LAMBOOT_LIB_DIR/lamboot-toolkit-lib.sh'; source '$LAMBOOT_LIB_DIR/lamboot-esp-snapshot.sh'; source '$LAMBOOT_LIB_DIR/lamboot-grub-removal.sh'
        _gr_seams; printf '%s|%s|%s|%s|%s|%s|%s\n' \"\$GR_STATE\" \"\$GR_ROOT\" \"\$GR_EFIVARS\" \"\$GR_TIMEOUT\" \"\$GR_HOOK\" \"\$GR_BOOT_ID_FILE\" \"\$LAMBOOT_EFIVARS_DIR\""
    [ "$status" -eq 0 ]
    [ "$output" == '/var/lib/lamboot-tools||/sys/firmware/efi/efivars|120||/proc/sys/kernel/random/boot_id|/sys/firmware/efi/efivars' ]
}

@test "preflight needs no LamBoot: it prints the plan and writes nothing" {
    rm -rf "$ESP/EFI/LamBoot" "$STUB_NVRAM/entries/0005"; printf '0003,0004,0001\n' > "$STUB_NVRAM/order"
    before=$(grt_tree_sums "$ESP")
    grt_call grub_removal_preflight "$ESP"
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"would run: apt-get purge -y -o DPkg::Lock::Timeout=300 grub-efi-amd64 grub-efi-amd64-signed"* ]]
    [[ "$stderr" == *"would remove: EFI/debian/grubx64.efi"* ]]
    [[ "$stderr" == *"would keep: EFI/debian/shimx64.efi"* ]]
    [ "$(grt_tree_sums "$ESP")" == "$before" ]
    [ ! -e "$LAMBOOT_GRUB_STATE_DIR" ]
    [ "$(grt_mutations)" == 0 ]
}

@test "preflight refuses what an arm would refuse, and says why" {
    mkdir -p "$LAMBOOT_GRUB_ROOT/etc/kernel"; : > "$LAMBOOT_GRUB_ROOT/etc/kernel/proxmox-boot-uuids"
    grt_call grub_removal_preflight "$ESP"
    [ "$status" -eq 4 ]
    [[ "$stderr" == *proxmox-boot-tool* ]]
}

@test "the boot step under --dry-run changes nothing and leaves the removal armed" {
    grt_arm
    [ "$status" -eq 0 ]
    grt_boot_ok
    before=$(grt_tree_sums "$ESP")
    GRT_FLAGS="LAMBOOT_DRY_RUN=1" grt_call grub_removal_boot_step
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"would run: apt-get purge"* ]]
    [ "$(grt_tree_sums "$ESP")" == "$before" ]
    [ -e "$(grt_armed_file)" ]
    [ "$(grt_mutations)" == 0 ]
}

# ── a removal whose one-shot can't run ──────────────────────────────────

stale() { grt_call grub_removal_stale; }

@test "a healthy armed removal isn't stale" {
    grt_arm; [ "$status" -eq 0 ]
    stale
    [ "$status" -ne 0 ]
    [ -z "$output" ]
    grt_call grub_removal_status
    [[ "$output" != *STALE* ]]
}

@test "an armed removal is stale once the program the one-shot runs is gone" {
    grt_arm; [ "$status" -eq 0 ]
    rm "$GRT_TOOL"
    stale
    [ "$status" -eq 0 ]
    [[ "$output" == *"$GRT_TOOL"*"gone"* ]]
    grt_call grub_removal_status
    [[ "$output" == *"STALE, it can not run"*"remove-grub --disarm"* ]]
    grt_call grub_removal_status_json
    [[ "$output" == *'"stale": '*"$GRT_TOOL"* || "$output" == *'"stale":'*"$GRT_TOOL"* ]]
    # Reporting it changes nothing; disarming still works without the tool.
    [ -f "$(grt_armed_file)" ]
    grt_call grub_removal_disarm
    [ "$status" -eq 0 ]
    [ ! -e "$(grt_armed_file)" ]
    no_removal_call
}

@test "an armed removal is stale when its one-shot unit is gone or disabled" {
    grt_arm; [ "$status" -eq 0 ]
    rm "$STUB_STATE/enabled/lamboot-migrate-remove-grub.service"
    stale
    [[ "$output" == *"disabled or masked"* ]]
    rm "$LAMBOOT_GRUB_ROOT/etc/systemd/system/lamboot-migrate-remove-grub.service"
    stale
    [[ "$output" == *"is gone"* ]]
}

@test "the unit's first line says in the journal that the program is gone, and ends well" {
    grt_arm; [ "$status" -eq 0 ]
    local unit line script
    unit="$LAMBOOT_GRUB_ROOT/etc/systemd/system/lamboot-migrate-remove-grub.service"
    line=$(grep '^ExecStartPre=-/bin/sh -c ' "$unit")
    script=${line#*-c \'}
    script=${script%\'}
    run --separate-stderr /bin/sh -c "$script"
    [ "$status" -eq 0 ]
    [ -z "$stderr" ]
    rm "$GRT_TOOL"
    run --separate-stderr /bin/sh -c "$script"
    [ "$status" -eq 0 ]
    [[ "$stderr" == "<3>lamboot-migrate: the armed GRUB removal can not run"*"$GRT_TOOL is gone"* ]]
    # systemd expands $ and % in the line.
    [[ "$script" != *'$'* && "$script" != *%* ]]
}

@test "the OpenRC script says the program is gone and exits 0" {
    rm -rf "$LAMBOOT_GRUB_ROOT/run/systemd/system"
    mkdir -p "$LAMBOOT_GRUB_ROOT/etc/local.d" "$LAMBOOT_GRUB_ROOT/etc/runlevels/default"
    : > "$LAMBOOT_GRUB_ROOT/etc/runlevels/default/local"
    grt_arm; [ "$status" -eq 0 ]
    rm "$GRT_TOOL"
    run --separate-stderr /bin/sh "$LAMBOOT_GRUB_ROOT/etc/local.d/50-lamboot-remove-grub.start"
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"$GRT_TOOL is gone"* ]]
}

@test "the armed removal acts where the variable files can't seek" {
    lbt_noseek_efivars
    grt_arm
    [ "$status" -eq 0 ]
    grt_boot_ok
    grt_call grub_removal_boot_step
    [ -n "$(grt_removal_file)" ] || { echo "$stderr"; return 1; }
}
