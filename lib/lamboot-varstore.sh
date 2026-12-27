#!/bin/bash
# lamboot-varstore.sh — the one adapter for virt-fw-vars on an OVMF_VARS image
#
# Tools that read or edit a VM's variable store file (repair --offline, backup
# --vars-file, the OVMF builder) each carried their own virt-fw-vars command
# lines, and two of them guessed option spellings that don't exist. The command
# lines live here, once. Load it through the trusted loader:
#
#     source_lib_file lamboot-varstore.sh
#
# The adapter works on a FILE: a regular file holding an edk2 variable store.
# It refuses live firmware variables (/sys, efivarfs), device nodes and
# symlinks, and never calls virt-fw-vars with --inplace. Reads print clean
# output (virt-fw-vars' log lines and Python tracebacks are dropped). A write
# goes to a temporary file next to FILE, is re-read, and replaces FILE only if
# it parses; it needs a backup made by backup_before_mutation first.
#
# Needs lamboot-toolkit-lib.sh to be loaded.

# SHA-256 of each file this adapter last wrote, by real path.
declare -gA _VARSTORE_WRITTEN=()

# varstore_require: exit 7 naming the package when virt-fw-vars is missing.
varstore_require() {
    require_tool virt-fw-vars "install virt-firmware (provides virt-fw-vars)"
}

# varstore_valid FILE: exit 0 only for a regular file, not a symlink, outside
# /proc, /sys and /dev, that virt-fw-vars reads as a variable store.
varstore_valid() {
    local f="${1:-}" real
    [[ -n "$f" && -f "$f" && ! -L "$f" ]] || return 1
    real=$(realpath -e -- "$f" 2>/dev/null) || return 1
    case "$real" in /proc/*|/sys/*|/dev/*) return 1 ;; esac
    command -v virt-fw-vars >/dev/null 2>&1 || return 1
    virt-fw-vars --input "$f" --print >/dev/null 2>&1
}

# varstore_print FILE: the variables as virt-fw-vars --print shows them, on
# stdout. Exit 1 and no output for an invalid file.
varstore_print() {
    varstore_valid "$1" || return 1
    virt-fw-vars --input "$1" --print 2>/dev/null
}

# varstore_boot_order FILE: BootOrder as comma-separated numbers (0000,0001);
# empty line when no order is set. Exit 1 for an invalid file.
varstore_boot_order() {
    local out line
    out=$(varstore_print "$1") || return 1
    line=$(printf '%s\n' "$out" | awk -F'boot order: ' '/^BootOrder[[:space:]]*:/ { print $2; exit }')
    line="${line//, /,}"
    printf '%s\n' "${line// /}"
}

# varstore_boot_entries FILE: one line per Boot#### entry: number, title and
# file path, separated by tabs. Exit 1 for an invalid file.
varstore_boot_entries() {
    local out
    out=$(varstore_print "$1") || return 1
    printf '%s\n' "$out" | awk '
        /^Boot[0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f][[:space:]]*:[[:space:]]*boot entry:/ {
            num = substr($1, 5, 4)
            t = $0; sub(/^[^"]*title="/, "", t); sub(/" devpath=.*$/, "", t)
            # A full device path reads Partition(nr=1)/FilePath(\EFI\...), and
            # optional data follows it on the same line.
            d = $0; sub(/^.*" devpath=/, "", d); sub(/ optdata=[0-9a-fA-F]*[[:space:]]*$/, "", d)
            if (d !~ /FilePath\(/) d = ""
            sub(/^.*FilePath\(/, "", d); sub(/\)[[:space:]]*$/, "", d)
            printf "%s\t%s\t%s\n", num, t, d
        }'
}

# varstore_variable FILE NAME GUID: the data of one variable as lowercase hex
# on stdout (no attribute word), so a snapshot can record SecureBoot, SetupMode
# or a LamBoot variable of a VM that isn't running. GUID is matched without
# regard to case. Exit 1 and no output for an invalid file, a name or GUID of
# the wrong shape, or a variable the store doesn't hold.
varstore_variable() {
    local f="${1:-}" name="${2:-}" guid="${3:-}"
    [[ "$name" =~ ^[A-Za-z][A-Za-z0-9_-]{0,63}$ ]] || return 1
    [[ "$guid" =~ ^[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}$ ]] || return 1
    varstore_valid "$f" || return 1
    command -v python3 >/dev/null 2>&1 || return 1
    # The dump goes through a pipe, so no temporary file is needed and the
    # function is safe inside a command substitution.
    virt-fw-vars --input "$f" --output-json /dev/stdout 2>/dev/null | python3 -I -c '
import json, sys
name, guid = sys.argv[1], sys.argv[2].lower()
try:
    doc = json.load(sys.stdin)
    for v in doc.get("variables", []):
        if v.get("name") == name and str(v.get("guid", "")).lower() == guid:
            data = str(v.get("data", "")).lower()
            if all(c in "0123456789abcdef" for c in data):
                print(data)
                sys.exit(0)
except (OSError, ValueError):
    pass
sys.exit(1)' "$name" "$guid"
}

# _varstore_entry_json NUMBER TITLE PATH: the --set-json document for one boot
# entry: an active EFI_LOAD_OPTION whose device path is the file PATH (slashes
# become backslashes) and whose description is TITLE (1 to 100 characters, no
# control characters). Exit 1 and no output when TITLE or PATH is unusable.
_varstore_entry_json() {
    command -v python3 >/dev/null 2>&1 || return 1
    python3 -I -c '
import json, struct, sys
num, title, path, raw = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4]
if not (1 <= len(title) <= 100) or any(ord(c) < 32 or ord(c) == 127 for c in title):
    sys.exit(1)
if not path or path[0] not in "/\\" or any(ord(c) < 32 or ord(c) == 127 for c in path):
    sys.exit(1)
dp = path.replace("/", "\\").encode("utf-16-le") + b"\x00\x00"
node = b"\x04\x04" + struct.pack("<H", 4 + len(dp)) + dp + b"\x7f\xff\x04\x00"
data = bytes.fromhex(raw) if raw else struct.pack("<IH", 1, len(node)) + title.encode("utf-16-le") + b"\x00\x00" + node
print(json.dumps({"version": 2, "variables": [{"name": "Boot" + num.upper(),
      "guid": "8be4df61-93ca-11d2-aa0d-00e098032b8c", "attr": 7, "data": data.hex()}]}))' "$1" "$2" "$3" "${4:-}"
}

# _varstore_retitle_json OLD.json NEW.json TITLE: the --set-json document that
# gives TITLE to the one Boot#### variable NEW.json has and OLD.json lacks (the
# entry virt-fw-vars just appended). Exit 1 when there isn't exactly one.
_varstore_retitle_json() {
    command -v python3 >/dev/null 2>&1 || return 1
    python3 -I -c '
import json, struct, sys
title = sys.argv[3]
if not (1 <= len(title) <= 100) or any(ord(c) < 32 or ord(c) == 127 for c in title):
    sys.exit(1)
old = {v["name"] for v in json.load(open(sys.argv[1]))["variables"]}
new = [v for v in json.load(open(sys.argv[2]))["variables"]
       if v["name"] not in old and v["name"].startswith("Boot") and len(v["name"]) == 8]
if len(new) != 1:
    sys.exit(1)
raw = bytes.fromhex(new[0]["data"])
attrs, fplen = struct.unpack_from("<IH", raw)
i = 6
while raw[i:i + 2] != b"\x00\x00":
    i += 2
rest = raw[i + 2:]
new[0]["data"] = (struct.pack("<IH", attrs, fplen) + title.encode("utf-16-le") + b"\x00\x00" + rest).hex()
print(json.dumps({"version": 2, "variables": [new[0]]}))' "$1" "$2" "$3"
}

# _varstore_check_op OP ARG...: refuse an operation or argument the adapter
# won't pass to virt-fw-vars. Exit 1 with the reason as a warning.
_varstore_check_op() {
    local op="$1"; shift
    case "$op" in
        append-boot-filepath)
            if [[ $# -lt 1 || $# -gt 2 ]] || [[ -z "$1" || "$1" == -* || "$1" == *$'\n'* || "$1" != /* ]]; then
                warn "varstore_modify: '$(terminal_safe "${1:-}")' is not a usable boot file path"
                return 1
            fi
            if [[ $# -eq 2 ]] && [[ -z "$2" || ${#2} -gt 100 || "$2" == *[[:cntrl:]]* ]]; then
                warn "varstore_modify: '$(terminal_safe "$2")' is not a usable boot entry title (1 to 100 characters, no control characters)"
                return 1
            fi ;;
        add-boot-entry)
            if [[ $# -lt 3 || $# -gt 4 ]] || [[ ! "$1" =~ ^[0-9A-Fa-f]{4}$ ]]; then
                warn "varstore_modify: add-boot-entry needs a four-digit hex number, a title and a path"
                return 1
            fi
            if [[ -z "$2" || ${#2} -gt 100 || "$2" == *[[:cntrl:]]* ]]; then
                warn "varstore_modify: '$(terminal_safe "$2")' is not a usable boot entry title (1 to 100 characters, no control characters)"
                return 1
            fi
            if [[ -z "$3" || "$3" == *[[:cntrl:]]* || ( "$3" != /* && "$3" != \\* ) ]]; then
                warn "varstore_modify: '$(terminal_safe "$3")' is not a usable boot file path"
                return 1
            fi
            if [[ $# -eq 4 && ! "$4" =~ ^([0-9a-f]{2}){8,}$ ]]; then
                warn "varstore_modify: the saved load option of Boot$1 is not a hex string"
                return 1
            fi ;;
        set-boot-order)
            if [[ $# -ne 1 || ! "$1" =~ ^[0-9A-Fa-f]{4}(,[0-9A-Fa-f]{4})*$ ]]; then
                warn "varstore_modify: '$(terminal_safe "${1:-}")' is not a boot order (like 0001,0000)"
                return 1
            fi ;;
        set-timeout)
            if [[ $# -ne 1 || ! "$1" =~ ^[0-9]{1,5}$ ]] || (( 10#$1 > 65535 )); then
                warn "varstore_modify: '$(terminal_safe "${1:-}")' is not a timeout in seconds (0 to 65535)"
                return 1
            fi ;;
        *) warn "varstore_modify: operation '$(terminal_safe "$op")' is not supported"; return 1 ;;
    esac
}

# _varstore_apply FILE OP ARG...: run one checked operation on FILE through a
# temporary file next to it, and replace FILE only when the result parses.
# Exit 1 and FILE untouched on any failure. No backup logic here.
_varstore_apply() {
    local f="$1" op="$2"; shift 2
    local tmp="$f.lamboot-new" ok=1 n hex="" guid="8be4df61-93ca-11d2-aa0d-00e098032b8c"
    local -a order_arr=()
    if [[ "$op" == "set-boot-order" ]]; then
        local entries entry
        entries=$(varstore_boot_entries "$f" | cut -f1)
        IFS=',' read -ra order_arr <<< "${1^^}"
        for entry in "${order_arr[@]}"; do
            grep -qxF -- "$entry" <<< "${entries^^}" || { warn "varstore_modify: Boot$entry is not an entry in $(terminal_safe "$f")"; return 1; }
        done
    fi
    if [[ "$op" == "add-boot-entry" ]]; then
        entries=$(varstore_boot_entries "$f" | cut -f1)
        if grep -qxF -- "${1^^}" <<< "${entries^^}"; then
            warn "varstore_modify: Boot${1^^} is already an entry in $(terminal_safe "$f")"
            return 1
        fi
    fi
    rm -f -- "$tmp" "$tmp.json" "$tmp.old.json" "$tmp.new.json"
    case "$op" in
        append-boot-filepath)
            ( umask 077; virt-fw-vars --input "$f" --append-boot-filepath "$1" --output "$tmp" >/dev/null 2>&1 ) || ok=0
            if (( ok )) && [[ $# -eq 2 ]]; then
                # virt-fw-vars has no title option: read the entry it added
                # back and give it the title through a variable dump.
                virt-fw-vars --input "$f" --output-json "$tmp.old.json" >/dev/null 2>&1 || ok=0
                (( ok )) && { virt-fw-vars --input "$tmp" --output-json "$tmp.new.json" >/dev/null 2>&1 || ok=0; }
                (( ok )) && { _varstore_retitle_json "$tmp.old.json" "$tmp.new.json" "$2" > "$tmp.json" || ok=0; }
                (( ok )) && { ( umask 077; virt-fw-vars --input "$tmp" --set-json "$tmp.json" --output "$tmp.titled" >/dev/null 2>&1 ) && mv -f -- "$tmp.titled" "$tmp" || ok=0; }
            fi ;;
        add-boot-entry)
            _varstore_entry_json "$1" "$2" "$3" "${4:-}" > "$tmp.json" || ok=0
            (( ok )) && { ( umask 077; virt-fw-vars --input "$f" --set-json "$tmp.json" --output "$tmp" >/dev/null 2>&1 ) || ok=0; } ;;
        set-boot-order)
            # Each entry number is stored as a little-endian 16-bit value.
            for n in "${order_arr[@]}"; do hex+="${n:2:2}${n:0:2}"; done
            printf '{"version":2,"variables":[{"name":"BootOrder","guid":"%s","attr":7,"data":"%s"}]}\n' "$guid" "${hex,,}" > "$tmp.json" || ok=0
            (( ok )) && { ( umask 077; virt-fw-vars --input "$f" --set-json "$tmp.json" --output "$tmp" >/dev/null 2>&1 ) || ok=0; } ;;
        set-timeout)
            printf -v hex '%02x%02x' $(( 10#$1 & 255 )) $(( 10#$1 >> 8 ))
            printf '{"version":2,"variables":[{"name":"Timeout","guid":"%s","attr":7,"data":"%s"}]}\n' "$guid" "$hex" > "$tmp.json" || ok=0
            (( ok )) && { ( umask 077; virt-fw-vars --input "$f" --set-json "$tmp.json" --output "$tmp" >/dev/null 2>&1 ) || ok=0; } ;;
    esac
    rm -f -- "$tmp.json" "$tmp.old.json" "$tmp.new.json" "$tmp.titled"
    if (( ! ok )) || ! varstore_valid "$tmp"; then
        rm -f -- "$tmp"
        warn "varstore_modify: virt-fw-vars did not produce a valid store; $(terminal_safe "$f") is unchanged"
        return 1
    fi
    chmod --reference="$f" -- "$tmp" 2>/dev/null || true
    mv -f -- "$tmp" "$f" || { rm -f -- "$tmp"; return 1; }
}

# varstore_modify [--in-place] FILE OPERATION ARG...: change FILE. --in-place
# writes a regular file where it is instead of renaming a new one over it (a
# VM's volume kept as a file), the way a device is written. The operations are
#   append-boot-filepath PATH [TITLE]
#                               add a boot entry for PATH (an absolute path
#                               inside the ESP, no newline, not starting "-"),
#                               at the end of BootOrder; TITLE (1 to 100
#                               characters) replaces virt-fw-vars' own title
#   add-boot-entry NUMBER TITLE PATH [LOADOPTION-HEX]
#                               add Boot<NUMBER> (four hex digits, not in use)
#                               with TITLE and the file PATH, and leave
#                               BootOrder alone: a restore of an entry with its
#                               original number and label (set-boot-order puts
#                               it in the order afterwards)
#   set-boot-order LIST         BootOrder = LIST (0001,0000), every number
#                               already a Boot#### entry in FILE
#   set-timeout SECONDS         Timeout = SECONDS (0 to 65535)
# Anything else is exit 1. FILE is a regular file, or a block device: a
# device (a zvol holding a VM's variables) is copied out, changed, written back
# in place and compared, and its backup must have been made with
# backup_before_mutation --device. Needs LAMBOOT_BACKUP_REF from
# backup_before_mutation, holding an unchanged copy of FILE; without that it
# exits 4 (EXIT_UNSAFE). Under --dry-run it says what it would do. Exit 0 done,
# 1 invalid input or virt-fw-vars failed (FILE untouched).
varstore_modify() {
    local in_place=0
    if [[ "${1:-}" == --in-place ]]; then in_place=1; shift; fi
    local f="${1:-}" op="${2:-}" real stored now_sum
    shift 2 2>/dev/null || shift $#
    _varstore_check_op "$op" "$@" || return 1
    local is_dev=0
    _lamboot_is_block "$f" && is_dev=1
    if (( is_dev )); then
        [[ -e "$f" ]] || { warn "varstore_modify: $(terminal_safe "$f") is not a variable store device"; return 1; }
    else
        varstore_valid "$f" || { warn "varstore_modify: $(terminal_safe "$f") is not a variable store file"; return 1; }
    fi
    if [[ $LAMBOOT_DRY_RUN -eq 1 ]]; then
        printf 'DRY-RUN: would %s %s in %s\n' "$op" "$*" "$f" >&2
        return 0
    fi
    real=$(realpath -e -- "$f")
    stored="$LAMBOOT_BACKUP_REF/files$real"
    # The file must be what the backup holds, or what this adapter wrote itself
    # in this run (a tool may chain several operations on one file).
    if [[ -z "$LAMBOOT_BACKUP_REF" || ! -f "$stored" ]]; then
        die_unsafe "no backup of $f, so it was not changed (call backup_before_mutation on it first)"
    fi
    now_sum=$(sha256sum < "$f")
    if ! cmp -s -- "$f" "$stored" && [[ "${_VARSTORE_WRITTEN[$real]:-}" != "$now_sum" ]]; then
        die_unsafe "$f changed since its backup was made, so it was not changed"
    fi
    if (( ! is_dev && ! in_place )); then
        _varstore_apply "$f" "$op" "$@" || return 1
        _VARSTORE_WRITTEN[$real]=$(sha256sum < "$f")
        return 0
    fi
    local work size
    size=$(stat -c %s -- "$stored") || return 1
    make_temp_file work varstore-device || { warn "varstore_modify: can't make a private temporary file"; return 1; }
    head -c "$size" -- "$f" > "$work" 2>/dev/null \
        || { rm -f -- "$work"; warn "varstore_modify: can't read $(terminal_safe "$f")"; return 1; }
    if ! _varstore_apply "$work" "$op" "$@"; then
        rm -f -- "$work"
        return 1
    fi
    # The store is written over the start of the device and nothing else: a
    # device bigger than the store keeps its tail, and a result bigger than the
    # device is refused before a byte is written.
    local new_size dev_size
    new_size=$(stat -c %s -- "$work")
    if (( is_dev )); then
        dev_size=$(_lamboot_device_size "$f") || dev_size=0
    else
        dev_size=$(stat -c %s -- "$f") || dev_size=0
    fi
    if (( new_size > dev_size )); then
        rm -f -- "$work"
        warn "varstore_modify: the changed store ($new_size bytes) doesn't fit $(terminal_safe "$f") ($dev_size bytes); it is unchanged"
        return 1
    fi
    if ! dd if="$work" of="$f" bs=1M conv=notrunc,fsync status=none 2>/dev/null \
       || ! cmp -s -n "$new_size" -- "$work" "$f"; then
        rm -f -- "$work"
        die_unsafe "writing $f failed or did not read back; restore it from the backup in $LAMBOOT_BACKUP_REF"
    fi
    rm -f -- "$work"
    _VARSTORE_WRITTEN[$real]=$(sha256sum < "$f")
}

# varstore_add_db INPUT GUID CERT [OUTPUT]: enroll the PEM certificate CERT in
# db, owned by GUID (the --add-db of virt-fw-vars). With OUTPUT the result is a
# new store built from INPUT, a template that is only read (a symlink is fine),
# and OUTPUT is replaced only when the result parses: the OVMF_VARS builder.
# Without OUTPUT it changes INPUT in place under the rules of varstore_modify
# (a current backup from backup_before_mutation first; exit 4 without one).
# Never --inplace. Exit 1, nothing written, for a bad GUID or certificate or a
# virt-fw-vars failure.
varstore_add_db() {
    local in="${1:-}" guid="${2:-}" cert="${3:-}" out="${4:-}" tmp real_in real_out target
    [[ "$guid" =~ ^[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}$ ]] \
        || { warn "varstore_add_db: '$(terminal_safe "$guid")' is not a GUID"; return 1; }
    [[ -f "$cert" && -r "$cert" ]] || { warn "varstore_add_db: certificate $(terminal_safe "$cert") is not a readable file"; return 1; }
    [[ "$cert" != -* && "$in" != -* && "$out" != -* ]] || { warn "varstore_add_db: a path can't start with a dash"; return 1; }
    real_in=$(realpath -e -- "$in" 2>/dev/null) || { warn "varstore_add_db: $(terminal_safe "$in") doesn't exist"; return 1; }
    case "$real_in" in /proc/*|/sys/*|/dev/*) warn "varstore_add_db: $(terminal_safe "$in") is not a variable store file"; return 1 ;; esac
    if [[ ! -f "$real_in" ]] || ! virt-fw-vars --input "$real_in" --print >/dev/null 2>&1; then
        warn "varstore_add_db: $(terminal_safe "$in") is not a variable store virt-fw-vars can read"
        return 1
    fi
    if [[ -z "$out" ]]; then
        [[ -f "$in" && ! -L "$in" ]] || { warn "varstore_add_db: $(terminal_safe "$in") is not a variable store file"; return 1; }
        target="$in"
        if [[ $LAMBOOT_DRY_RUN -eq 1 ]]; then
            printf 'DRY-RUN: would add %s to db of %s\n' "$cert" "$in" >&2
            return 0
        fi
        real_out="$real_in"
        local stored="$LAMBOOT_BACKUP_REF/files$real_out"
        if [[ -z "$LAMBOOT_BACKUP_REF" || ! -f "$stored" ]]; then
            die_unsafe "no backup of $in, so it was not changed (call backup_before_mutation on it first)"
        fi
        if ! cmp -s -- "$in" "$stored" && [[ "${_VARSTORE_WRITTEN[$real_out]:-}" != "$(sha256sum < "$in")" ]]; then
            die_unsafe "$in changed since its backup was made, so it was not changed"
        fi
    else
        target="$out"
        [[ -d "$(dirname -- "$out")" ]] || { warn "varstore_add_db: the directory for $(terminal_safe "$out") doesn't exist"; return 1; }
        if [[ -L "$out" ]]; then
            warn "varstore_add_db: $(terminal_safe "$out") is a symlink"
            return 1
        fi
        if [[ $LAMBOOT_DRY_RUN -eq 1 ]]; then
            printf 'DRY-RUN: would build %s from %s with %s in db (owner %s)\n' "$out" "$in" "$cert" "$guid" >&2
            return 0
        fi
    fi
    tmp="$(dirname -- "$target")/.$(basename -- "$target").lamboot-new.$$"
    rm -f -- "$tmp"
    if ! ( umask 077; virt-fw-vars --input "$real_in" --output "$tmp" --add-db "$guid" "$cert" >/dev/null 2>&1 ) \
       || ! varstore_valid "$tmp"; then
        rm -f -- "$tmp"
        warn "varstore_add_db: virt-fw-vars did not produce a valid store; $(terminal_safe "$target") is unchanged"
        return 1
    fi
    if [[ -e "$target" ]]; then chmod --reference="$target" -- "$tmp" 2>/dev/null || true; else chmod 0644 -- "$tmp"; fi
    mv -f -- "$tmp" "$target" || { rm -f -- "$tmp"; return 1; }
    if [[ -z "$out" ]]; then _VARSTORE_WRITTEN[$real_out]=$(sha256sum < "$target"); fi
}
