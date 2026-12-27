# shellcheck shell=bash
# A stand-in for lamboot-install that answers as the real one does: it puts
# LamBoot on the ESP with its install manifest, stages its first-boot service on
# a system without efivarfs unless --no-efi-entry, and ends with exit 2 when
# something is left to do. STUB_LBI picks how this run goes:
#   (unset)       installs; defers the entry to the first boot (exit 2, silent)
#                 unless --no-efi-entry was given or the firmware is UEFI
#   deferred      defers and stages whatever it is asked (exit 2, no warning)
#   bios-refuses  refuses a BIOS-booted system unless --force (exit 1)
#   partial       installs and prints STUB_LBI_WARN (exit 2)
#   missing       exit 2 with the loader not there

lbi_stub_write() {
    cat > "$1" <<'LBI'
#!/bin/bash
printf '%s\n' "lamboot-install $*" >> "$STUB_LOG"
root="$LAMBOOT_ETC_ROOT"
esp="${STUB_LBI_ESP:-$root/boot/efi}"
dist="$root/usr/share/lamboot/EFI/LamBoot"
mode="${STUB_LBI:-}"
if [[ "$mode" == bios-refuses && " $* " != *" --force "* ]]; then
    printf 'ERROR: This system is BIOS/legacy-booted; LamBoot is a UEFI-only bootloader.\n' >&2
    exit 1
fi
src="$dist/lambootx64.efi"; [[ " $* " == *" --signed "* ]] && src="$dist/lambootx64-signed.efi"
mkdir -p "$esp/EFI/LamBoot"
if [[ "$mode" == missing ]]; then
    rm -f "$esp/EFI/LamBoot/lambootx64.efi"
elif [[ -f "$src" ]]; then
    cp "$src" "$esp/EFI/LamBoot/lambootx64.efi"
fi
{
    printf '# LamBoot Install Manifest\n'
    printf 'sha256:0  EFI/LamBoot/lambootx64.efi\n'
} > "$esp/EFI/LamBoot/.install-manifest"
deferred=0
if [[ "$mode" == deferred ]] || [[ "${MIG_FIRMWARE:-}" == bios && " $* " != *" --no-efi-entry "* ]]; then
    deferred=1
    mkdir -p "$root/etc/lamboot" "$root/usr/lib/systemd/system" "$root/etc/systemd/system/multi-user.target.wants"
    printf '#!/bin/bash\n# lamboot first-boot NVRAM setup\n' > "$root/etc/lamboot/first-boot-nvram.sh"
    printf '[Unit]\n' > "$root/usr/lib/systemd/system/lamboot-first-boot.service"
    ln -sf /usr/lib/systemd/system/lamboot-first-boot.service \
        "$root/etc/systemd/system/multi-user.target.wants/lamboot-first-boot.service"
fi
# As find_lamboot_entry matches: the description is exactly LamBoot.
if [[ " $* " == *" --update "* && " $* " != *" --no-efi-entry "* ]] \
    && ! efibootmgr | grep -qE $'^Boot[0-9A-Fa-f]{4}[* ] LamBoot(\t|$)'; then
    efibootmgr --create --label LamBoot --loader '\EFI\LamBoot\lambootx64.efi'
fi
# With STUB_LBI_NVRAM, what 0.17.1 does to the firmware, the default and the
# BootOrder guard.
if [[ -n "${STUB_LBI_NVRAM:-}" && " $* " != *" --no-efi-entry "* ]]; then
    marker="$root/etc/lamboot/no-make-default" guard="$root/etc/lamboot/bootorder-guard.conf"
    mkdir -p "$root/etc/lamboot"
    default=1
    case " $* " in
        *" --set-default "*) rm -f "$marker" ;;
        *" --no-make-default "*) default=0; : > "$marker" ;;
        *) [[ ! -e "$marker" ]] || default=0 ;;
    esac
    before=$(efibootmgr | awk '$1 == "BootOrder:" { print $2 }')
    num=$(efibootmgr | awk -F'\t' '$1 ~ /^Boot[0-9A-F]+\*? LamBoot$/ { print substr($1, 5, 4); exit }')
    if [[ -z "$num" ]]; then
        loader='\EFI\LamBoot\lambootx64.efi'
        [[ ! -f "$esp/EFI/LamBoot/shimx64.efi" ]] || loader='\EFI\LamBoot\shimx64.efi'
        efibootmgr --create --label LamBoot --loader "$loader"
        num=$(efibootmgr | awk '$1 == "BootOrder:" { split($2, a, ","); print a[1] }')
        [[ $default -eq 1 ]] || efibootmgr --bootorder "$before,$num"
    fi
    if [[ $default -eq 1 ]]; then
        order=$(efibootmgr | awk '$1 == "BootOrder:" { print $2 }')
        rest=",$order,"; rest="${rest/,$num,/,}"; rest="${rest#,}"
        efibootmgr --bootorder "$num${rest:+,${rest%,}}"
        : > "$guard"
    else
        rm -f "$guard"
    fi
fi
case "$mode" in
    partial) printf '%b\n' "$STUB_LBI_WARN" >&2; exit 2 ;;
    missing) exit 2 ;;
esac
[[ $deferred -eq 0 ]] || exit 2
exit 0
LBI
    chmod +x "$1"
}

# lbi_sign FILE: gives a fake PE a certificate table, so it counts as signed.
lbi_sign() { printf '\x10' | dd of="$1" bs=1 seek=300 conv=notrunc status=none; }
