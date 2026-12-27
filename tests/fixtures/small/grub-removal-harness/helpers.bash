# shellcheck shell=bash
# Shared setup for the GRUB-removal engine tests (tests/migrate-remove-grub.bats
# and tests/grub-removal-*.bats). Load with: load fixtures/small/grub-removal-harness/helpers
#
# Nothing here touches the real system and nothing needs root. The engine's
# path, state, timeout and root seams are honored only when it does NOT run as
# root; here they point into BATS_TEST_TMPDIR. efibootmgr, the package managers,
# systemctl, lsblk, findmnt and lamboot-inspect are stubs on PATH that log every
# call to $STUB_LOG (a call that changes state starts with MUTATE).

GRT_REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
GRT_HARNESS="$GRT_REPO/tests/fixtures/small/grub-removal-harness"
GRT_FIX="$GRT_REPO/tests/fixtures/small/esp-two-distros"
GRT_OS="$GRT_REPO/tests/fixtures/small/grub-removal-os"
GRT_GUID=d6c9cd10-8cc7-4904-a071-ad94798cb9ad

bats_require_minimum_version 1.5.0

grt_setup() {
    T="$BATS_TEST_TMPDIR"
    export LAMBOOT_LIB_DIR="$GRT_REPO/lib"
    export TMPDIR="$T/tmp" XDG_RUNTIME_DIR="$T/xdg"
    export LAMBOOT_LOCK_FILE="$T/lamboot-tools.lock"
    export LAMBOOT_BACKUP_ROOT="$T/backups"
    export LAMBOOT_EFIVARS_DIR="$T/efivars"
    export LAMBOOT_STRICT_JSON=1
    export LAMBOOT_GRUB_ROOT="$T/root"
    export LAMBOOT_GRUB_STATE_DIR="$T/state"
    export LAMBOOT_GRUB_FAKE_ROOT=1
    export LAMBOOT_GRUB_BOOT_ID_FILE="$T/boot_id"
    export LAMBOOT_GRUB_TIMEOUT=20
    export LAMBOOT_GRUB_INSPECT="$T/stubs/lamboot-inspect"
    export STUB_LOG="$T/stub-calls.log" STUB_NVRAM="$T/nvram" STUB_PKGS="$T/pkgs" STUB_STATE="$T/stubstate"
    ESP="$T/esp"
    mkdir -p "$TMPDIR" "$XDG_RUNTIME_DIR" "$LAMBOOT_BACKUP_ROOT" "$LAMBOOT_EFIVARS_DIR" "$STUB_NVRAM/entries" \
        "$LAMBOOT_GRUB_ROOT/etc/systemd/system" "$LAMBOOT_GRUB_ROOT/run/systemd/system" "$LAMBOOT_GRUB_ROOT/etc/local.d" \
        "$STUB_STATE" "$T/stubs" "$T/bin"
    chmod 0700 "$XDG_RUNTIME_DIR" "$LAMBOOT_BACKUP_ROOT"
    : > "$STUB_LOG"
    export LAMBOOT_EFIVARS_DIR="$T/efivars"
    mkdir -p "$LAMBOOT_EFIVARS_DIR"
    printf '%s\n' bootBeforeArming > "$LAMBOOT_GRUB_BOOT_ID_FILE"

    cp -a "$GRT_FIX/esp" "$ESP"
    # lamboot-install puts LamBoot beside its shim under the name shim loads.
    cp "$ESP/EFI/LamBoot/lambootx64.efi" "$ESP/EFI/LamBoot/grubx64.efi"
    grt_write_manifest
    grt_nvram_load "$GRT_FIX/efibootmgr-v.txt"
    printf '%s /dev/vda 1\n' "$GRT_GUID" > "$STUB_NVRAM/parts"
    grt_os debian
    grt_pkgs_debian
    # The machine is running on GRUB (Boot0003) until a test reboots it into LamBoot.
    printf '%s\n' 0003 > "$STUB_NVRAM/current"

    cp "$GRT_HARNESS/efibootmgr-stub" "$T/stubs/efibootmgr"
    local n
    for n in apt-get dpkg-query dpkg rpm dnf zypper pacman; do ln -s "$GRT_HARNESS/pkg-stub" "$T/stubs/$n"; done
    for n in systemctl lsblk findmnt lamboot-inspect mokutil bootctl sgdisk wipefs sfdisk parted; do ln -s "$GRT_HARNESS/misc-stub" "$T/stubs/$n"; done
    printf '#!/bin/bash\nexit 0\n' > "$T/bin/lamboot-migrate"; chmod +x "$T/bin/lamboot-migrate"
    PATH="$T/stubs:$PATH"
    GRT_TOOL="$T/bin/lamboot-migrate"
}

# The install manifest lamboot-install writes: "sha256:HASH  REL" per file.
grt_write_manifest() {
    local f
    {
        printf '# LamBoot Install Manifest\n# Version: 0.17.1\n'
        for f in lambootx64.efi shimx64.efi policy.toml; do
            printf 'sha256:%s  EFI/LamBoot/%s\n' "$(sha256sum "$ESP/EFI/LamBoot/$f" | cut -d' ' -f1)" "$f"
        done
    } > "$ESP/EFI/LamBoot/.install-manifest"
}

# grt_nvram_load FILE: load the stub's firmware state from `efibootmgr -v` text.
grt_nvram_load() {
    local line num
    rm -rf "$STUB_NVRAM/entries"; mkdir -p "$STUB_NVRAM/entries"
    while IFS= read -r line; do
        case "$line" in
            BootCurrent:*) printf '%s\n' "${line#BootCurrent: }" > "$STUB_NVRAM/current" ;;
            Timeout:*) line="${line#Timeout: }"; printf '%s\n' "${line% seconds}" > "$STUB_NVRAM/timeout" ;;
            BootOrder:*) printf '%s\n' "${line#BootOrder: }" > "$STUB_NVRAM/order" ;;
            Boot[0-9A-F][0-9A-F][0-9A-F][0-9A-F]*) num="${line:4:4}"; printf '%s\n' "$line" > "$STUB_NVRAM/entries/$num" ;;
        esac
    done < "$1"
}

# grt_nvram_add NUM LABEL LOADER [GUID]: one more entry, appended to BootOrder.
grt_nvram_add() {
    printf 'Boot%s* %s\tHD(1,GPT,%s,0x800,0x1e8000)/%s\n' "$1" "$2" "${4:-$GRT_GUID}" "$3" > "$STUB_NVRAM/entries/$1"
    printf '%s,%s\n' "$(cat "$STUB_NVRAM/order")" "$1" > "$STUB_NVRAM/order"
}

grt_os() { cp "$GRT_OS/$1" "$LAMBOOT_GRUB_ROOT/etc/os-release"; }

grt_pkgs_debian() {
    printf '%s\n' 'grub-efi-amd64 2.12-9' 'grub-efi-amd64-signed 1+2.12+9' 'grub-efi-amd64-bin 2.12-9' 'grub-common 2.12-9' \
        'grub2-common 2.12-9' 'shim-signed 1.51' 'shim-signed-common 1.51' 'efibootmgr 18' 'mokutil 0.7' > "$STUB_PKGS"
}

# grt_efivar NAME GUID BYTE: a one-byte NV variable (attribute word 07 00 00 00).
grt_efivar() { printf '\x07\x00\x00\x00%b' "\\x$(printf '%02x' "$3")" > "$LAMBOOT_EFIVARS_DIR/$1-$2"; }
grt_lamboot_var() { grt_efivar "$1" 4c414d42-4f4f-5400-0000-000000000001 "$2"; }

# grt_bli NAME ATTR TEXT: a Boot Loader Interface variable, in UTF-16LE.
grt_bli() {
    local f="$LAMBOOT_EFIVARS_DIR/$1-4a67b082-0a4c-41cf-b6c7-440b29bb8c4f" c
    printf "\\x$2\\x00\\x00\\x00" > "$f"
    while IFS= read -r -n1 c; do printf '%s\0' "$c" >> "$f"; done <<< "$3"
    printf '\0\0' >> "$f"
}
# LamBoot writes LoaderInfo non-volatile (07): it outlives the boot.
grt_loaderinfo() { grt_bli LoaderInfo 07 "$1"; }
# The per-boot variable, volatile (06).
grt_loaderimage() { grt_bli LoaderImageIdentifier 06 "${1:-\\EFI\\LamBoot\\lambootx64.efi}"; }

# The next boot: it went through LamBoot and finished well, so every proof holds.
grt_boot_ok() {
    grt_loaderinfo "LamBoot 0.17.1"
    grt_loaderimage
    grt_lamboot_var LamBootState 2
    grt_lamboot_var LamBootCrashCount 0
    printf '%s\n' 0005 > "$STUB_NVRAM/current"
    printf 'bootAfterReboot\n' > "$LAMBOOT_GRUB_BOOT_ID_FILE"
}

# grt_call FUNCTION ARGS...: the engine function as the top-level shell, stdin closed.
grt_call() { run --separate-stderr bash "$GRT_HARNESS/call.sh" "$@" < /dev/null; }
# grt_call_typed TEXT FUNCTION ARGS...: the same with TEXT typed on stdin.
grt_call_typed() {
    local text="$1"; shift
    run --separate-stderr bash -c 'printf "%s\n" "$1" | bash "$2" "${@:3}"' _ "$text" "$GRT_HARNESS/call.sh" "$@"
}

grt_arm() { grt_call grub_removal_arm "$ESP" "$GRT_TOOL"; }

# Every file of a tree with its hash, sorted: compared before and after.
grt_tree_sums() { ( cd "$1" && find . -type f -print0 | LC_ALL=C sort -z | xargs -0 sha256sum ); }
grt_tree_list() { ( cd "$1" && find . | LC_ALL=C sort ); }

grt_mutations() { grep -c '^MUTATE ' "$STUB_LOG" || true; }
grt_nvram_has() { [[ -f "$STUB_NVRAM/entries/${1^^}" ]]; }
grt_require_jq() { lbt_need jq; }
grt_json_ok() { jq -e . "$1" >/dev/null; }
grt_armed_file() { printf '%s\n' "$LAMBOOT_GRUB_STATE_DIR/remove-grub.armed.json"; }
grt_attempt_file() { printf '%s\n' "$LAMBOOT_GRUB_STATE_DIR/remove-grub.attempt.json"; }
# The newest REMOVAL.json under the backup root.
grt_removal_file() { find "$LAMBOOT_BACKUP_ROOT" -name REMOVAL.json | LC_ALL=C sort | tail -n 1; }
