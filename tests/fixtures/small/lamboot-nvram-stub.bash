#!/usr/bin/env bash
# A firmware that keeps what efibootmgr and LamBoot write, and LamBoot's own
# registration: at every start it makes an entry labeled LamBoot for its own
# binary, first in BootOrder, unless some entry already has that label
# (lamboot-core boot_entry.rs, ensure_named_boot_entry, 0.17.1).

NVS_UUID=aaaaaaaa-1111-2222-3333-444444444444
NVS_DIRECT='\EFI\LamBoot\lambootx64.efi'
NVS_SHIM='\EFI\LamBoot\shimx64.efi'

# nvs_setup: an efibootmgr over that store. STUB_NVRAM_REFUSE lists what the
# firmware refuses: create, delete, order.
nvs_setup() {
    export NVS="$BATS_TEST_TMPDIR/nvram" NVS_UUID
    mkdir -p "$NVS"
    : > "$NVS/order"
    # Another harness's stub may be a link, which writing would follow.
    rm -f "$BATS_TEST_TMPDIR/stubs/efibootmgr"
    cat > "$BATS_TEST_TMPDIR/stubs/efibootmgr" <<'STUB'
#!/bin/bash
printf 'efibootmgr %s\n' "$*" >> "$STUB_LOG"
order() { cat "$NVS/order"; }
free_number() { local n; for n in 0 1 2 3 4 5 6 7 8 9; do [[ -e "$NVS/Boot000$n" ]] || { printf '000%s' "$n"; return; }; done; }
refused() { [[ " ${STUB_NVRAM_REFUSE:-} " == *" $1 "* ]]; }
num="" action=list label="" loader="" neworder=""
while [[ $# -gt 0 ]]; do
    case "$1" in
        --create) action=create ;;
        --delete-bootnum) action=delete ;;
        --bootorder) action=order; neworder="$2"; shift ;;
        --bootnext) action=next; neworder="$2"; shift ;;
        --bootnum) num="$2"; shift ;;
        --label) label="$2"; shift ;;
        --loader) loader="$2"; shift ;;
        --disk|--part) shift ;;
    esac
    shift
done
case "$action" in
    create)
        refused create && { echo 'efibootmgr: Could not prepare Boot variable: No space left on device' >&2; exit 1; }
        [[ -n "$num" ]] || num=$(free_number)
        [[ ! -e "$NVS/Boot$num" ]] || { echo "efibootmgr: Cannot create Boot$num: already exists." >&2; exit 1; }
        for other in "$NVS"/Boot????; do
            ! grep -qF " $label"$'\t' "$other" 2>/dev/null || echo "efibootmgr: ** Warning ** : ${other##*/} has same label $label" >&2
        done
        printf 'Boot%s* %s\tHD(1,GPT,%s,0x800,0x100000)/File(%s)\n' "$num" "$label" "$NVS_UUID" "$loader" > "$NVS/Boot$num"
        o=$(order); printf '%s' "$num${o:+,$o}" > "$NVS/order" ;;
    delete)
        refused delete && exit 1
        [[ -e "$NVS/Boot$num" ]] || exit 1
        rm "$NVS/Boot$num"
        o=",$(order),"; o="${o/,$num,/,}"; o="${o#,}"; printf '%s' "${o%,}" > "$NVS/order" ;;
    order)
        refused order && exit 1
        printf '%s' "$neworder" > "$NVS/order" ;;
    next)
        refused next && exit 1
        printf '%s' "$neworder" > "$NVS/next" ;;
    list)
        [[ ! -s "$NVS/next" ]] || printf 'BootNext: %s\n' "$(cat "$NVS/next")"
        printf 'BootCurrent: 0000\nBootOrder: %s\n' "$(order)"
        cat "$NVS"/Boot???? 2>/dev/null ;;
esac
exit 0
STUB
    chmod +x "$BATS_TEST_TMPDIR/stubs/efibootmgr"
}

# nvs_add NUM LABEL LOADER [PARTUUID]: an entry at the end of BootOrder.
nvs_add() {
    local o
    printf 'Boot%s* %s\tHD(1,GPT,%s,0x800,0x100000)/File(%s)\n' "$1" "$2" "${4:-$NVS_UUID}" "$3" > "$NVS/Boot$1"
    o=$(cat "$NVS/order")
    printf '%s' "${o:+$o,}$1" > "$NVS/order"
}

# nvs_lamboot_starts: what LamBoot does to the firmware each time it starts.
nvs_lamboot_starts() {
    ! grep -qE $'^Boot[0-9A-F]{4}\\*? LamBoot\t' "$NVS"/Boot???? 2>/dev/null || return 0
    "$BATS_TEST_TMPDIR/stubs/efibootmgr" --create --label LamBoot --loader "$NVS_DIRECT"
}

# nvs_entries: "NUM loader" of the entries labeled LamBoot, in BootOrder.
nvs_entries() {
    local n line
    for n in $(tr ',' ' ' < "$NVS/order"); do
        line=$(cat "$NVS/Boot$n")
        [[ "$line" == *" LamBoot"$'\t'* ]] || continue
        line="${line##*File(}"
        printf '%s %s\n' "$n" "${line%)}"
    done
}
nvs_order() { cat "$NVS/order"; }

# nvs_guard: what lamboot-bootorder-guard.service does once a boot (0.17.1): with
# its settings there, the entry labeled LamBoot goes to the front of BootOrder.
nvs_guard() {
    local num rest
    [[ -e "$LAMBOOT_ETC_ROOT/etc/lamboot/bootorder-guard.conf" ]] || return 0
    num=$(nvs_entries | awk 'NR == 1 { print $1 }')
    [[ -n "$num" ]] || return 0
    rest=",$(nvs_order),"
    rest="${rest/,$num,/,}"
    rest="${rest#,}"
    printf '%s' "$num${rest:+,${rest%,}}" > "$NVS/order"
}

# nvs_boot [miss|enroll]: one start. BootNext is used once, else the first of
# BootOrder. LamBoot's shim entry under Secure Boot (STUB_SB) without the
# certificate (STUB_MOK_ENROLLED) starts nothing, unless MokManager has a
# request (NVS/moknew), whose screen is missed or confirmed. A system that came
# up runs the guard. NVS_BOOTED is the entry it came up from, or "none".
nvs_boot() {
    local n
    if [[ -s "$NVS/next" ]]; then n=$(cat "$NVS/next"); rm "$NVS/next"; else n=$(nvs_order); n="${n%%,*}"; fi
    NVS_BOOTED="$n" NVS_MOKMANAGER=0
    if [[ "${STUB_SB:-}" == enabled && -z "${STUB_MOK_ENROLLED:-}" ]] \
        && grep -qF 'File(\EFI\LamBoot\' "$NVS/Boot$n"; then
        if [[ -e "$NVS/moknew" ]]; then
            NVS_MOKMANAGER=1
            rm "$NVS/moknew"
            [[ "${1:-miss}" != enroll ]] || export STUB_MOK_ENROLLED='CN=LamBoot Release Signing'
        fi
        NVS_BOOTED=none
        return 0
    fi
    nvs_guard
}
