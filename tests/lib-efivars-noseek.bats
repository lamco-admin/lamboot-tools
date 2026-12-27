#!/usr/bin/env bats
# Every read of a firmware variable is one stream from the start, because
# efivarfs can't seek on some kernels.

load support/helpers
load support/noseek-efivars

GUID=4a67b082-0a4c-41cf-b6c7-440b29bb8c4f
VGUID=4c414d42-4f4f-5400-0000-000000000001

setup() {
    lbt_isolate_env
    EV="$BATS_TEST_TMPDIR/efivars"
    mkdir -p "$EV"
    export LAMBOOT_EFIVARS_DIR="$EV"
    lbt_load_lib
    lbt_noseek_efivars
}

# text_var NAME ATTR TEXT: an efivarfs file holding TEXT as UCS-2.
text_var() {
    local f="$EV/$1-$GUID" t="$3" i
    printf "\\x0$2\\x00\\x00\\x00" > "$f"
    for (( i = 0; i < ${#t}; i++ )); do printf '%s\0' "${t:i:1}" >> "$f"; done
    printf '\0\0' >> "$f"
}

@test "LoaderInfo and LoaderImageIdentifier are read where the variable files can't seek" {
    text_var LoaderInfo 7 'LamBoot 0.17.1'
    text_var LoaderImageIdentifier 6 '\EFI\LamBoot\lambootx64.efi'
    lamboot_booted_this_boot "$EV" || { echo "$LAMBOOT_BOOT_WHY"; return 1; }
    [ "$LAMBOOT_BOOT_LOADER" = "LamBoot 0.17.1" ]
}

@test "a one-byte variable and LamBootVersion are read where the variable files can't seek" {
    printf '\x07\x00\x00\x00\x02' > "$EV/LamBootState-$VGUID"
    printf '\x07\x00\x00\x00\x01\x11\x00\x00' > "$EV/LamBootVersion-$VGUID"
    [ "$(lamboot_efivar_u8 LamBootState)" = 2 ]
    [ "$(lamboot_running_version)" = 0.17.1 ]
}
