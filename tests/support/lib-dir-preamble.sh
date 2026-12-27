# lamboot-lib-dir-preamble: paste this block at the top of every tool, in place
# of the bare `source ".../lamboot-toolkit-lib.sh"` line. It refuses to source
# the library from a directory another user can write: as root (sudo -E, a
# service that keeps the environment, doctor's --preserve-env) a hostile
# LAMBOOT_LIB_DIR would otherwise be code execution as root. The function below
# is the same text as lamboot_path_trusted in lib/lamboot-toolkit-lib.sh;
# tests/lib-trust.bats fails when the two differ.

lamboot_path_trusted() {
    local p="${1:-}" mode="${2:-}" real cur st owner perms
    [[ -n "$p" ]] || return 1
    if [[ -z "$mode" ]]; then
        if [[ $EUID -eq 0 ]]; then mode=strict; else mode=lenient; fi
    fi
    real=$(realpath -e -- "$p" 2>/dev/null) || return 1
    cur="$real"
    while :; do
        st=$(stat -c '%u %a' -- "$cur" 2>/dev/null) || return 1
        owner=${st% *}
        perms=$(( 8#${st#* } ))
        if [[ "$mode" == strict ]]; then
            [[ "$owner" == 0 ]] || return 1
        else
            [[ "$owner" == 0 || "$owner" == "$EUID" ]] || return 1
        fi
        if (( perms & 2 )) || { [[ "$mode" == strict ]] && (( perms & 16 )); }; then
            if [[ "$cur" == "$real" ]] || (( ! (perms & 512) )); then
                return 1
            fi
        fi
        [[ "$cur" == / ]] && break
        cur=$(dirname -- "$cur")
    done
    return 0
}

# lamboot_require_trusted_lib_dir DIR ["$@"]: exit status 0 when DIR is safe to
# load from. Otherwise it says why on stderr and returns 1; when the tool's own
# arguments are passed after DIR and one of them is --json (before a bare --), it
# also prints a one-finding JSON envelope with exit code 7 on stdout, so a
# program reading --json gets a document and not silence (LABN-10). It can't use
# the library it is checking, so the envelope is built by hand.
lamboot_require_trusted_lib_dir() {
    local dir="$1" msg esc host stamp rid w want_json=0
    shift
    lamboot_path_trusted "$dir" && return 0
    msg="refusing to load the library from $dir: the directory or a file in it is missing or writable by other users"
    printf '%s: %s\n' "${0##*/}" "$msg" >&2
    for w in "$@"; do
        [[ "$w" == "--" ]] && break
        [[ "$w" == "--json" ]] && want_json=1
    done
    (( want_json )) || return 1
    esc="${msg//\\/\\\\}"; esc="${esc//\"/\\\"}"; esc="${esc//[[:cntrl:]]/?}"
    host=""
    [[ -r /proc/sys/kernel/hostname ]] && read -r host < /proc/sys/kernel/hostname
    host="${host//[^A-Za-z0-9._-]/}"; : "${host:=unknown}"
    TZ=UTC printf -v stamp '%(%Y-%m-%dT%H:%M:%SZ)T' -1
    TZ=UTC printf -v rid '%(%Y-%m-%dT%H-%M-%S)T-%06x' -1 $(( (RANDOM * 32768 + RANDOM) & 16777215 ))
    printf '{"schema_version":"v1","tool":"%s","version":"unknown","toolkit_version":"unknown","timestamp":"%s","host":"%s","run_id":"%s","command":"%s","dry_run":false,"exit_code":7,"summary":{"status":"error","findings_total":1,"findings_by_severity":{"critical":0,"error":1,"warning":0,"info":0}},"findings":[{"id":"toolkit.library_untrusted","category":"toolkit","severity":"error","status":"fail","title":"The shared library was not loaded","message":"%s","context":{},"remediation":{}}],"actions_taken":[],"backup_dir":null}\n' \
        "${0##*/}" "$stamp" "$host" "$rid" "${0##*/}" "$esc"
    return 1
}

# Usage in a tool:
#
#   _lamboot_lib_dir="${LAMBOOT_LIB_DIR:-/usr/lib/lamboot-tools}"
#   lamboot_require_trusted_lib_dir "$_lamboot_lib_dir" "$@" || exit 7
#   source "$_lamboot_lib_dir/lamboot-toolkit-lib.sh"
#   source "$_lamboot_lib_dir/lamboot-toolkit-help.sh"
