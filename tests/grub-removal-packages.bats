#!/usr/bin/env bats
# lib/lamboot-grub-removal.sh: which package command runs on each family, and
# which files of the distribution's ESP directory stay (shim, MokManager,
# fallback) and which go.

load fixtures/small/grub-removal-harness/helpers

setup() { grt_setup; }

# family_setup OS DIR "PKG VER;..." FILE...: the ESP holds EFI/DIR with FILEs
# and the firmware entry Boot0009 starts the first of them.
family_setup() {
    local os="$1" dir="$2" pkgs="$3" f; shift 3
    grt_os "$os"
    rm -rf "$ESP/EFI/debian" "$ESP/EFI/fedora" "$STUB_NVRAM/entries/0003" "$STUB_NVRAM/entries/0004"
    printf '0005,0001\n' > "$STUB_NVRAM/order"
    for f in "$@"; do mkdir -p "$(dirname "$ESP/EFI/$dir/$f")"; printf '%s of %s\n' "$f" "$dir" > "$ESP/EFI/$dir/$f"; done
    grt_nvram_add 0009 "$dir" "\\EFI\\$dir\\$1"
    printf '%s\n' "$pkgs" | tr ';' '\n' > "$STUB_PKGS"
}

# The files of EFI/$1, relative, sorted, on one line.
esp_files() { ( cd "$ESP/EFI/$1" && find . -type f -printf '%P\n' | LC_ALL=C sort | tr '\n' ' ' ); }

remove_at_boot() {
    grt_arm
    [ "$status" -eq 0 ] || { echo "$stderr"; return 1; }
    grt_boot_ok
    grt_call grub_removal_boot_step
    [ -n "$(grt_removal_file)" ] || { echo "$stderr"; return 1; }
}

# The package manager calls that change something, exactly.
package_mutations() { grep -E '^MUTATE (apt-get|dpkg|rpm|dnf|zypper|pacman)' "$STUB_LOG" || true; }

assert_no_rpm_erase() { ! grep -E '^(MUTATE |SIM )?rpm .*(-e|--erase)( |$)' "$STUB_LOG"; }

DEB_PKGS='grub-efi-amd64 2.12-9;grub-efi-amd64-signed 1+2.12+9;grub-efi-amd64-bin 2.12-9;grub-common 2.12-9;grub2-common 2.12-9;shim-signed 1.51;efibootmgr 18'
DEB_FILES='shimx64.efi grubx64.efi mmx64.efi fbx64.efi BOOTX64.CSV grub.cfg'
RPM_PKGS='grub2-efi-x64 2.12-1;grub2-common 2.12-1;shim-x64 15.8-3;efibootmgr 18'
RPM_FILES='shimx64.efi shim.efi grubx64.efi gcdx64.efi mmx64.efi BOOTX64.CSV grub.cfg fonts/unicode.pf2'
SUSE_PKGS='grub2-x86_64-efi 2.12-1;grub2 2.12-1;shim 15.8-1;efibootmgr 18'
SUSE_FILES='shim.efi MokManager.efi fallback.efi boot.csv grub.efi grubx64.efi grub.cfg'

debian_family() {
    family_setup "$1" "$2" "$DEB_PKGS" $DEB_FILES
    remove_at_boot
    [ "$(package_mutations)" == 'MUTATE apt-get purge -y -o DPkg::Lock::Timeout=300 grub-efi-amd64 grub-efi-amd64-signed' ]
    [ "$(esp_files "$2")" == 'fbx64.efi mmx64.efi shimx64.efi ' ]
    grep -q '^grub-efi-amd64-bin ' "$STUB_PKGS"; grep -q '^grub-common ' "$STUB_PKGS"; grep -q '^grub2-common ' "$STUB_PKGS"
}

@test "Debian: apt purges the two signed-GRUB packages only, and the shim files stay" { debian_family debian debian; }

@test "Ubuntu: apt purges the two signed-GRUB packages only, and the shim files stay" { debian_family ubuntu ubuntu; }

rpm_family() {
    family_setup "$1" "$2" "$RPM_PKGS" $RPM_FILES
    remove_at_boot
    [ "$(package_mutations)" == 'MUTATE dnf -y --setopt=clean_requirements_on_remove=False --setopt=protected_packages= remove grub2-efi-x64' ]
    grep -qx 'SIM dnf --assumeno --setopt=clean_requirements_on_remove=False --setopt=protected_packages= remove grub2-efi-x64' "$STUB_LOG"
    assert_no_rpm_erase
    [ "$(esp_files "$2")" == 'mmx64.efi shim.efi shimx64.efi ' ]
    [ ! -e "$ESP/EFI/$2/fonts" ]
}

@test "Fedora: dnf remove, never rpm -e, and the shim files stay" { rpm_family fedora fedora; }

@test "a RHEL-like system (Rocky): dnf remove, never rpm -e, and the shim files stay" { rpm_family rocky rocky; }

@test "Fedora with dnf 5 tables: the plan is read the same way" { export STUB_DNF5=1; rpm_family fedora fedora; }

suse_family() {
    family_setup "$1" opensuse "$SUSE_PKGS" $SUSE_FILES
    remove_at_boot
    [ "$(package_mutations)" == 'MUTATE zypper --non-interactive remove --no-clean-deps grub2-x86_64-efi' ]
    grep -qx 'SIM zypper --non-interactive remove --no-clean-deps --dry-run grub2-x86_64-efi' "$STUB_LOG"
    assert_no_rpm_erase
    [ "$(esp_files opensuse)" == 'MokManager.efi fallback.efi shim.efi ' ]
}

@test "openSUSE Leap: zypper remove, never rpm -e, and the shim files stay" { suse_family opensuse-leap; }

@test "openSUSE Tumbleweed: zypper remove, never rpm -e, and the shim files stay" { suse_family opensuse-tumbleweed; }

@test "Arch: pacman removes grub only, and the shim files stay" {
    family_setup arch GRUB 'grub 2:2.12-3;efibootmgr 18' grubx64.efi shimx64.efi mmx64.efi
    remove_at_boot
    [ "$(package_mutations)" == 'MUTATE pacman -Rn --noconfirm grub' ]
    [ "$(esp_files GRUB)" == 'mmx64.efi shimx64.efi ' ]
}

@test "a directory with no shim files at all goes entirely" {
    family_setup arch GRUB 'grub 2:2.12-3' grubx64.efi
    remove_at_boot
    [ ! -e "$ESP/EFI/GRUB" ]
    [ "$(jq -r .removed_esp_dir "$(grt_removal_file)")" == EFI/GRUB ]
}

@test "the record names the files removed and the shim files kept" {
    family_setup debian debian "$DEB_PKGS" $DEB_FILES
    remove_at_boot
    f=$(grt_removal_file)
    [ "$(jq -r '.removed_esp_files | sort | join(" ")' "$f")" == 'EFI/debian/BOOTX64.CSV EFI/debian/grub.cfg EFI/debian/grubx64.efi' ]
    [ "$(jq -r .removed_esp_dir "$f")" == '' ]
    [ "$(jq -r '[.left[] | select(.kind == "esp_file" and (.item | startswith("EFI/debian/"))) | .item] | sort | join(" ")' "$f")" == 'EFI/debian/fbx64.efi EFI/debian/mmx64.efi EFI/debian/shimx64.efi' ]
}

# The package manager would take shim along, so the packages stay and GRUB is
# disabled.
disabled_by() {
    grt_arm
    [ "$status" -eq 0 ] || { echo "$stderr"; return 1; }
    [[ "$stderr" == *"GRUB will be disabled"* ]]
    [[ "$stderr" == *"$1"* ]]
    grt_boot_ok
    grt_call grub_removal_boot_step
    [ -z "$(package_mutations)" ]
    ! grep -q '^MUTATE efibootmgr -q -B' /dev/null
}

@test "a package that needs a GRUB package makes dnf's plan wider, so GRUB is disabled" {
    family_setup fedora fedora "$RPM_PKGS" $RPM_FILES
    printf 'shim-x64\n' > "$T/collateral"; export STUB_COLLATERAL="$T/collateral"
    disabled_by "would also remove: shim-x64"
    [ ! -e "$ESP/EFI/fedora/grubx64.efi" ]
    [ -e "$ESP/EFI/fedora/shimx64.efi" ]
}

@test "a package that needs a GRUB package makes zypper's plan wider, so GRUB is disabled" {
    family_setup opensuse-leap opensuse "$SUSE_PKGS" $SUSE_FILES
    printf 'shim\n' > "$T/collateral"; export STUB_COLLATERAL="$T/collateral"
    disabled_by "would also remove: shim"
    [ ! -e "$ESP/EFI/opensuse/grubx64.efi" ]
    [ ! -e "$ESP/EFI/opensuse/boot.csv" ]
}

@test "a dnf that refuses over a protected package disables GRUB and quotes it" {
    family_setup fedora fedora "$RPM_PKGS" $RPM_FILES
    rm "$T/stubs/dnf"; printf '#!/bin/bash\necho "Problem: The operation would result in removing the following protected packages: shim-x64" >&2\nexit 1\n' > "$T/stubs/dnf"; chmod +x "$T/stubs/dnf"
    disabled_by "protected packages: shim-x64"
}

@test "a dnf that fails for another reason arms nothing" {
    family_setup fedora fedora "$RPM_PKGS" $RPM_FILES
    rm "$T/stubs/dnf"; printf '#!/bin/bash\necho "Error: Failed to download metadata" >&2\nexit 1\n' > "$T/stubs/dnf"; chmod +x "$T/stubs/dnf"
    grt_arm
    [ "$status" -eq 4 ]
    [[ "$stderr" == *"no package is removed"* ]]
    [[ "$stderr" == *"Failed to download metadata"* ]]
}

dry_run_names() {
    GRT_FLAGS="LAMBOOT_DRY_RUN=1" grt_arm
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"would run: $1"* ]]
    [[ "$stderr" == *"would run: efibootmgr -q -B -b 0009"* ]]
    [[ "$stderr" == *"would remove: EFI/$2/grubx64.efi"* ]]
    [[ "$stderr" == *"would keep: EFI/$2/$3"* ]]
    [ "$(grt_mutations)" == 0 ]
}

@test "a dry run prints the apt command it would run" {
    export GRT_FLAGS
    family_setup debian debian "$DEB_PKGS" $DEB_FILES
    dry_run_names 'apt-get purge -y -o DPkg::Lock::Timeout=300 grub-efi-amd64 grub-efi-amd64-signed' debian shimx64.efi
}

@test "a dry run prints the dnf command it would run" {
    family_setup fedora fedora "$RPM_PKGS" $RPM_FILES
    dry_run_names 'dnf -y --setopt=clean_requirements_on_remove=False --setopt=protected_packages= remove grub2-efi-x64' fedora shimx64.efi
}

@test "a dry run prints the zypper command it would run" {
    family_setup opensuse-leap opensuse "$SUSE_PKGS" $SUSE_FILES
    dry_run_names 'zypper --non-interactive remove --no-clean-deps grub2-x86_64-efi' opensuse shim.efi
}

@test "rollback puts the removed files back and leaves a shim that was updated since" {
    family_setup fedora fedora "$RPM_PKGS" $RPM_FILES
    before=$(grt_tree_sums "$ESP")
    remove_at_boot
    printf 'newer shim\n' > "$ESP/EFI/fedora/shimx64.efi"
    GRT_FLAGS="LAMBOOT_YES=1" grt_call grub_removal_rollback
    [ "$status" -eq 0 ] || { echo "$stderr"; false; }
    [ "$(cat "$ESP/EFI/fedora/shimx64.efi")" == 'newer shim' ]
    [ "$(grt_tree_sums "$ESP" | grep -v ' \./EFI/fedora/shimx64.efi$')" == "$(printf '%s\n' "$before" | grep -v ' \./EFI/fedora/shimx64.efi$')" ]
}

@test "rollback puts back a kept file that went missing afterward" {
    family_setup fedora fedora "$RPM_PKGS" $RPM_FILES
    before=$(grt_tree_sums "$ESP")
    remove_at_boot
    rm "$ESP/EFI/fedora/shimx64.efi"
    GRT_FLAGS="LAMBOOT_YES=1" grt_call grub_removal_rollback
    [ "$status" -eq 0 ]
    [ "$(grt_tree_sums "$ESP")" == "$before" ]
}

@test "after a removal there is nothing left to arm, although the shim files are still there" {
    family_setup debian debian "$DEB_PKGS" $DEB_FILES
    remove_at_boot
    grt_arm
    [ "$status" -eq 3 ]
}

@test "the stand-in for pacman refuses what pacman refuses" {
    run "$T/stubs/pacman" -Rpn --print-format '%n' grub
    [ "$status" -eq 1 ]
    [[ "$output" == *"'--nosave' and '--print' may not be used together"* ]]
    run "$T/stubs/pacman" -R --nosave --print grub
    [ "$status" -eq 1 ]
    run "$T/stubs/pacman" -Rp --print-format '%n' grub
    [ "$status" -eq 0 ]
}

@test "openSUSE: the quoted reason names the packages zypper would remove, and no size line" {
    family_setup opensuse-leap opensuse "$SUSE_PKGS" grubx64.efi
    printf 'shim\n' > "$T/collateral"
    export STUB_COLLATERAL="$T/collateral"
    GRT_FLAGS="LAMBOOT_DRY_RUN=1" grt_arm
    [ "$status" -eq 0 ] || { echo "$stderr"; return 1; }
    [[ "$stderr" == *"zypper says: The following 2 packages are going to be REMOVED: | grub2-x86_64-efi shim"* ]] || { echo "$stderr"; return 1; }
    [[ "$stderr" != *"0 B required"* ]]
}

@test "Ubuntu: the quoted reason holds apt's dependency lines and none of its preamble" {
    family_setup ubuntu ubuntu "$DEB_PKGS" $DEB_FILES
    export STUB_SIM_FAIL='Reading package lists...
Building dependency tree...
Some packages could not be installed. This may mean that you have
requested an impossible situation or if you are using the unstable
distribution that some required packages have not yet been created
or been moved out of Incoming.
The following information may help to resolve the situation:

The following packages have unmet dependencies:
 shim-signed : Depends: grub-efi-amd64-signed (>= 1.204~) but it is not going to be installed or
                        grub-efi-arm64-signed (>= 1.204~) but it is not installable
E: Unable to correct problems, you have held broken packages.'
    GRT_FLAGS="LAMBOOT_DRY_RUN=1" grt_arm
    [ "$status" -eq 0 ] || { echo "$stderr"; return 1; }
    [[ "$stderr" == *"it says: shim-signed : Depends: grub-efi-amd64-signed"* ]] || { echo "$stderr"; return 1; }
    [[ "$stderr" != *"distribution that some required"* ]]
}
