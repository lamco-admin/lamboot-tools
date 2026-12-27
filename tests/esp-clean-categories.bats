#!/usr/bin/env bats
# lamboot-esp clean: the categories of SPEC-LAMBOOT-BOOT-AUDIT-AND-HYGIENE
# section 6 and --category, --exclude (E5). The three old categories stay the
# default and the four new ones are listed only when named, so a plain clean
# and the doctor's `clean --apply --yes` never remove a vendor directory, a
# loader entry or a loader binary. Guards under test: the running kernel's UKI
# and entry never appear, the default entry, the loader a boot entry names,
# and the copy of the fallback loader stay.

load fixtures/small/repair-harness/helpers

setup() {
    rh_setup
    rh_esp_installed
    rh_mount_esp
    RUNNING="$(uname -r)"
    mkdir -p "$RH_ESP/EFI/Linux" "$RH_ESP/EFI/orphan" "$RH_ESP/EFI/Microsoft/Boot" "$RH_ESP/EFI/empty1/sub" "$RH_ESP/EFI/old-shim"
    # a live kernel the entries can point at, and the running kernel's UKI
    printf 'KERNEL\n' > "$RH_ESP/vmlinuz-live"
    printf 'INITRD\n' > "$RH_ESP/initrd-live"
    printf 'UKI-RUNNING\n' > "$RH_ESP/EFI/Linux/linux-${RUNNING}.efi"
    printf 'UKI-OLD\n' > "$RH_ESP/EFI/Linux/linux-1.2.3-old.efi"
    printf 'title Live\nlinux /vmlinuz-live\ninitrd /initrd-live\n' > "$RH_ESP/loader/entries/live.conf"
    printf 'title Dead\nversion 1.2.3\nlinux /vmlinuz-gone\ninitrd /initrd-gone\n' > "$RH_ESP/loader/entries/dead.conf"
    printf 'title Running\nversion %s\nlinux /vmlinuz-%s-missing\n' "$RUNNING" "$RUNNING" > "$RH_ESP/loader/entries/running.conf"
    printf 'title Default\nlinux /vmlinuz-default-gone\n' > "$RH_ESP/loader/entries/mydefault.conf"
    printf 'default mydefault\n' > "$RH_ESP/loader/loader.conf"
    printf 'ORPHAN-LOADER\n' > "$RH_ESP/EFI/orphan/orphan.efi"
    printf 'WIN\n' > "$RH_ESP/EFI/Microsoft/Boot/bootmgfw.efi"
    # a byte-identical copy of the distro's shim in a directory nothing names
    cp "$RH_ESP/EFI/debian/shimx64.efi" "$RH_ESP/EFI/old-shim/shimx64.efi"
    export STUB_EFIBOOTMGR='BootCurrent: 0001\nBootOrder: 0001,0002\nBoot0001* debian\tHD(1,GPT,x)/File(\\EFI\\debian\\shimx64.efi)\nBoot0002* LamBoot\tHD(1,GPT,x)/File(\\EFI\\LamBoot\\lambootx64.efi)'
}

esp() { run --separate-stderr timeout 20 bash "$RH_ASROOT" "$RH_ESPTOOL" "$@"; }
preview() { esp clean --esp "$RH_ESP" "$@" --json </dev/null; printf '%s' "$output" | jq -r '[.findings[] | select(.id == "esp.clean.preview") | .context.files[]] | map(sub("^" + $esp + "/"; "")) | sort | join("\n")' --arg esp "$RH_ESP"; }

@test "a plain clean lists none of the four new categories" {
    list=$(preview)
    [[ "$list" != *orphan* && "$list" != *dead.conf* && "$list" != *old-shim* && "$list" != *empty1* ]]
}

@test "--category with an unknown word exits 1 and lists the real ones, and so does --exclude" {
    esp clean --esp "$RH_ESP" --category bogus </dev/null
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"orphan-vendor-dirs"*"dead-bls"*"duplicate-loaders"*"empty-dirs"* ]]
    esp clean --esp "$RH_ESP" --exclude bogus </dev/null
    [ "$status" -eq 1 ]
    esp clean --esp "$RH_ESP" --category </dev/null
    [ "$status" -eq 1 ]
}

@test "dead-bls lists an entry whose kernel isn't anywhere, and no other entry" {
    list=$(preview --category dead-bls)
    [ "$list" = "loader/entries/dead.conf" ]
}

@test "dead-bls never lists the running kernel's entry or the default entry, though their kernels are missing" {
    list=$(preview --category dead-bls)
    [[ "$list" != *running.conf* && "$list" != *mydefault.conf* ]]
}

@test "dead-bls applied removes that entry only, after the word is typed or --yes" {
    esp clean --esp "$RH_ESP" --category dead-bls --apply --yes </dev/null
    [ "$status" -eq 0 ]
    [ ! -e "$RH_ESP/loader/entries/dead.conf" ]
    [ -f "$RH_ESP/loader/entries/live.conf" ]
    [ -f "$RH_ESP/loader/entries/running.conf" ]
    [ -f "$RH_ESP/loader/entries/mydefault.conf" ]
    [ -f "$RH_ESP/EFI/Linux/linux-${RUNNING}.efi" ]
}

@test "dead-bls sees a kernel that lives on the root: an entry for /boot/... isn't dead when the offline root has it" {
    mkdir -p "$BATS_TEST_TMPDIR/root/boot"
    printf 'K\n' > "$BATS_TEST_TMPDIR/root/boot/vmlinuz-gone"
    printf 'I\n' > "$BATS_TEST_TMPDIR/root/boot/initrd-gone"
    printf 'title Dead\nlinux /boot/vmlinuz-gone\ninitrd /boot/initrd-gone\n' > "$RH_ESP/loader/entries/dead.conf"
    RH_OFFLINE_ESP="$RH_ESP" RH_OFFLINE_ROOT="$BATS_TEST_TMPDIR/root" esp clean --esp "$RH_ESP" --category dead-bls --json </dev/null
    printf '%s' "$output" | jq -e '[.findings[] | select(.id == "esp.clean.preview") | .context.files[] | select(test("dead.conf"))] | length == 0' >/dev/null
}

@test "dead-bls offline with no root to look in lists nothing, since nothing is known" {
    RH_OFFLINE_ESP="$RH_ESP" RH_OFFLINE_ROOT="" esp clean --esp "$RH_ESP" --category dead-bls --json </dev/null
    printf '%s' "$output" | jq -e '[.findings[] | select(.id == "esp.clean.no_stale")] | length == 1' >/dev/null
}

@test "orphan-vendor-dirs lists a directory no boot entry names, and never the named ones, BOOT, LamBoot, Linux or Microsoft" {
    list=$(preview --category orphan-vendor-dirs)
    [[ "$list" == *"EFI/orphan"* ]]
    [[ "$list" == *"EFI/empty1"* ]]
    [[ "$list" != *"EFI/debian"* && "$list" != *"EFI/BOOT"* && "$list" != *"EFI/LamBoot"* && "$list" != *"EFI/Linux"* && "$list" != *"Microsoft"* ]]
}

@test "orphan-vendor-dirs keeps a directory that holds a copy of the fallback loader" {
    mkdir -p "$RH_ESP/EFI/fbcopy"
    cp "$RH_ESP/EFI/BOOT/BOOTX64.EFI" "$RH_ESP/EFI/fbcopy/shimx64.efi"
    list=$(preview --category orphan-vendor-dirs)
    [[ "$list" != *fbcopy* ]]
}

@test "orphan-vendor-dirs applied removes the directory with its tree, and nothing else" {
    esp clean --esp "$RH_ESP" --category orphan-vendor-dirs --exclude duplicate-loaders --apply --yes </dev/null
    [ "$status" -eq 0 ]
    [ ! -e "$RH_ESP/EFI/orphan" ]
    [ -f "$RH_ESP/EFI/debian/shimx64.efi" ]
    [ -f "$RH_ESP/EFI/Microsoft/Boot/bootmgfw.efi" ]
    [ -f "$RH_ESP/EFI/LamBoot/lambootx64.efi" ]
}

@test "the firmware's boot entries unreadable (offline): orphan-vendor-dirs and duplicate-loaders list nothing and say why" {
    RH_OFFLINE_ESP="$RH_ESP" RH_OFFLINE_ROOT="" esp clean --esp "$RH_ESP" --category orphan-vendor-dirs,duplicate-loaders --json </dev/null
    printf '%s' "$output" | jq -e '[.findings[] | select(.id == "esp.clean.category_skipped")] | length == 2' >/dev/null
    printf '%s' "$output" | jq -e '[.findings[] | select(.id == "esp.clean.no_stale")] | length == 1' >/dev/null
}

@test "duplicate-loaders lists the copy in a directory nothing names, and keeps the copy a boot entry names" {
    list=$(preview --category duplicate-loaders)
    [ "$list" = "EFI/old-shim/shimx64.efi" ]
}

@test "duplicate-loaders never lists a copy in BOOT or LamBoot, though those are byte-identical to the shim too" {
    list=$(preview --category duplicate-loaders)
    [[ "$list" != *"EFI/BOOT"* && "$list" != *"EFI/LamBoot"* && "$list" != *"EFI/debian"* ]]
}

@test "duplicate-loaders lists nothing when no copy is kept by a boot entry or BOOT or LamBoot" {
    rm -rf "$RH_ESP/EFI/BOOT" "$RH_ESP/EFI/LamBoot"
    export STUB_EFIBOOTMGR='BootCurrent: 0009\nBootOrder: 0009\nBoot0009* other\tHD(1,GPT,x)/File(\\EFI\\elsewhere\\x.efi)'
    list=$(preview --category duplicate-loaders)
    [ -z "$list" ]
}

@test "empty-dirs lists empty directories under EFI, including one holding only empty ones, and never EFI, BOOT or Linux" {
    mkdir -p "$RH_ESP/EFI/BOOT/emptykid"
    rm -rf "$RH_ESP/EFI/Linux"/*
    list=$(preview --category empty-dirs)
    [[ "$list" == *"EFI/empty1/sub"* && "$list" == *"EFI/empty1"* ]]
    [[ "$list" != *"EFI/BOOT"* && "$list" != *"EFI/Linux"* ]]
    [ "$(printf '%s\n' "$list" | grep -c '^EFI$')" -eq 0 ]
}

@test "empty-dirs applied removes the empty directories, deepest first, and no directory with a file in it" {
    esp clean --esp "$RH_ESP" --category empty-dirs --apply --yes </dev/null
    [ "$status" -eq 0 ]
    [ ! -e "$RH_ESP/EFI/empty1" ]
    [ -d "$RH_ESP/EFI/Linux" ]
    [ -f "$RH_ESP/EFI/orphan/orphan.efi" ]
}

@test "--exclude takes a category out of all, and the running kernel's UKI is in no listing" {
    list=$(preview --category all --exclude orphan-vendor-dirs,empty-dirs)
    [[ "$list" == *"dead.conf"* && "$list" == *"old-shim/shimx64.efi"* ]]
    [[ "$list" != *"EFI/orphan"* && "$list" != *"empty1"* ]]
    list_all=$(preview --category all --include-bak)
    [[ "$list_all" != *"linux-${RUNNING}.efi"* && "$list_all" != *"linux-1.2.3-old.efi"* ]]
}

@test "each removal is backed up first, so the doctor's restore can replay it" {
    esp clean --esp "$RH_ESP" --category dead-bls,orphan-vendor-dirs --exclude duplicate-loaders --apply --yes --json </dev/null
    [ "$status" -eq 0 ]
    dir=$(printf '%s' "$output" | jq -r '.backup_dir')
    [ -f "$dir/files$RH_ESP/loader/entries/dead.conf" ]
    [ -f "$dir/files$RH_ESP/EFI/orphan/orphan.efi" ]
}

@test "--dry-run with a new category removes nothing" {
    before=$(rh_tree "$RH_ESP")
    esp clean --esp "$RH_ESP" --category all --apply --yes --dry-run </dev/null
    [ "$status" -eq 0 ]
    [ "$before" = "$(rh_tree "$RH_ESP")" ]
}

@test "the doctor's form, clean --apply --yes, leaves every new category's targets alone" {
    printf 'T\n' > "$RH_ESP/EFI/LamBoot/x.efi.lamboot-tmp.1"
    esp clean --esp "$RH_ESP" --apply --yes </dev/null
    [ "$status" -eq 0 ]
    [ ! -e "$RH_ESP/EFI/LamBoot/x.efi.lamboot-tmp.1" ]
    [ -f "$RH_ESP/loader/entries/dead.conf" ]
    [ -d "$RH_ESP/EFI/orphan" ]
    [ -d "$RH_ESP/EFI/empty1" ]
    [ -f "$RH_ESP/EFI/old-shim/shimx64.efi" ]
}

@test "esp check counts only the default categories, so check and a plain clean agree" {
    esp check --esp "$RH_ESP" --json </dev/null
    printf '%s' "$output" | jq -e '[.findings[] | select(.id | startswith("esp.stale."))] | map(.id) | index("esp.stale.none") != null' >/dev/null
}
