#!/bin/bash
# lamboot-toolkit-lib.sh — shared library for lamboot-tools
#
# shellcheck disable=SC2034  # constants and option state here are read by the tools that source this file
#
# Canonical source of truth for common operations across every tool.
# Sourced at startup by every tool:
#
#     source /usr/lib/lamboot-tools/lamboot-toolkit-lib.sh
#
# Or, in inlined-build form, concatenated at top of each tool.
#
# Governed by SPEC-LAMBOOT-TOOLKIT-V1.md §6.1. Changes to function signatures
# or semantics require spec amendment.

# The tools rely on bash 4 features (associative arrays, ${var^^}, mapfile), and
# lamboot-migrate and lamboot-pve-fleet on name references, which 4.3 brought.
# Refuse early and clearly instead of failing on a syntax error halfway through.
if [[ -z "${BASH_VERSINFO:-}" ]] || (( BASH_VERSINFO[0] * 100 + BASH_VERSINFO[1] < 403 )); then
    printf '%s: bash 4.3 or newer is required (found %s)\n' "${0##*/}" "${BASH_VERSION:-unknown}" >&2
    exit 7
fi

# ────────────────────────────────────────────────────────────────────────────
# Versioning — single source of truth for the toolkit version
# ────────────────────────────────────────────────────────────────────────────

readonly LAMBOOT_TOOLKIT_VERSION="0.10.1"
readonly LAMBOOT_TOOLKIT_SCHEMA_VERSION="v1"

# ────────────────────────────────────────────────────────────────────────────
# Exit codes — identical across every tool (spec §4.4)
# ────────────────────────────────────────────────────────────────────────────

readonly EXIT_OK=0
readonly EXIT_ERROR=1
readonly EXIT_PARTIAL=2
readonly EXIT_NOOP=3
readonly EXIT_UNSAFE=4
readonly EXIT_ABORT=5
readonly EXIT_NOT_APPLICABLE=6
readonly EXIT_PREREQUISITE=7
# 8: another run holds the lock (reserved by lamboot-install as EXIT_BUSY).
readonly EXIT_BUSY=8
# 127: the shared library could not be loaded; a shell convention, set by the
# tool's own guard because no library function exists yet at that point.
readonly EXIT_MISSING_LIB=127
# A usage error (unknown option, option without its value) is EXIT_ERROR, 1.

# ────────────────────────────────────────────────────────────────────────────
# State populated by parse_common_flags() — tools read these
# ────────────────────────────────────────────────────────────────────────────

LAMBOOT_DRY_RUN=0
LAMBOOT_VERBOSE=0
LAMBOOT_QUIET=0
LAMBOOT_JSON=0
LAMBOOT_NO_COLOR=0
LAMBOOT_YES=0
# 1 only when --yes itself was given (--auto sets LAMBOOT_YES too): what
# confirm_explicit listens to.
LAMBOOT_YES_EXPLICIT=0
LAMBOOT_FORCE=0
LAMBOOT_AUTO=0
LAMBOOT_SUGGEST_NEXT=0
# How much of each finding's remediation the human printer shows: 0 none (the
# default), 1 warning and worse that still need action, 2 every finding that
# has one (--with-remediation).
LAMBOOT_REMEDIATION_LEVEL=0

# Set by lamboot_declare_readonly in a tool that changes nothing.
LAMBOOT_READONLY_TOOL=0

LAMBOOT_TOOL_NAME="${LAMBOOT_TOOL_NAME:-unknown-tool}"
LAMBOOT_TOOL_VERSION="${LAMBOOT_TOOL_VERSION:-0.0.0}"

# The tool's own arguments, captured while the library is sourced from the
# tool's top level (a bare `source` keeps the caller's positional parameters).
LAMBOOT_ARGV=("$@")

# Run ID correlates log lines, backup dirs, and JSON output from one invocation
LAMBOOT_RUN_ID=""

# JSON accumulator state
LAMBOOT_JSON_FINDINGS=""
LAMBOOT_FINDING_RECORDS=()
# One record per finding, same order as LAMBOOT_FINDING_RECORDS: id, severity,
# status, command, risk, summary, doc_url, argv (0x1F between fields, 0x1E
# between argv words). Read by suggest_next_command and print_findings_human.
LAMBOOT_FINDING_ADVICE=()
# --fail-on and --min-severity: a tool that offers them sets these (empty is the
# old behavior: error and worse fail the run, and every finding is listed).
# LAMBOOT_FINDINGS_HIDDEN_IDX holds the record index of each finding that
# LAMBOOT_MIN_SEVERITY kept out of the list.
LAMBOOT_FAIL_ON=""
LAMBOOT_MIN_SEVERITY=""
LAMBOOT_FINDINGS_HIDDEN_IDX=()
LAMBOOT_JSON_ACTIONS=""
LAMBOOT_JSON_BACKUP_DIR=""
# --backup-dir DIR: where this run's backups go (set by the option loops).
LAMBOOT_BACKUP_DIR_OPT=""
# The directory backup_before_mutation filled; the value for backup_ref.
LAMBOOT_BACKUP_REF=""

# _lamboot_init_state VAR DEFAULT: give VAR its starting value, except that a
# value the tool already set in its own shell (not exported) before sourcing
# this library stays. An exported variable came from the environment, and an
# inherited LAMBOOT_OFFLINE_ACTIVE or LAMBOOT_OFFLINE_ROOT must never make a
# run believe an image is attached, so that one is reset as it always was.
_lamboot_init_state() {
    local decl attrs
    if decl=$(declare -p "$1" 2>/dev/null); then
        read -r _ attrs _ <<< "$decl"
        [[ "$attrs" == *x* ]] || return 0
    fi
    printf -v "$1" '%s' "$2"
}

# Offline mode state — set by offline_setup(), torn down by offline_teardown()
_lamboot_init_state LAMBOOT_OFFLINE_DISK ""
_lamboot_init_state LAMBOOT_EFIVARS_PRIVATE_DIR ""
_lamboot_init_state LAMBOOT_OFFLINE_LOOP_DEV ""
_lamboot_init_state LAMBOOT_OFFLINE_NBD_DEV ""
_lamboot_init_state LAMBOOT_OFFLINE_OWN_LOOP ""
_lamboot_init_state LAMBOOT_OFFLINE_ROOT ""
_lamboot_init_state LAMBOOT_OFFLINE_ESP ""
# The devices the offline ESP and root were mounted from (partition nodes), for
# a tool that needs the root's UUID or the ESP's device without asking findmnt.
_lamboot_init_state LAMBOOT_OFFLINE_ESP_DEV ""
_lamboot_init_state LAMBOOT_OFFLINE_ROOT_DEV ""
# Why offline_setup found no root filesystem, for the checks that then skip.
_lamboot_init_state LAMBOOT_OFFLINE_NO_ROOT ""
_lamboot_init_state LAMBOOT_OFFLINE_ACTIVE 0
_lamboot_init_state LAMBOOT_OFFLINE_MOUNT_BASE ""
# ro, rw, rw-esp or inspect: how offline_setup attached the image.
_lamboot_init_state LAMBOOT_OFFLINE_MODE ""
# 1 when --dry-run made offline_setup print its plan instead of attaching.
_lamboot_init_state LAMBOOT_OFFLINE_PLANNED 0
# The capcheck bridge reads LAMBOOT_OFFLINE_MOUNT to audit the offline root
# instead of the host; offline_setup is the one place that knows it.
_lamboot_init_state LAMBOOT_OFFLINE_MOUNT ""

# ────────────────────────────────────────────────────────────────────────────
# ANSI color — disabled on non-TTY stdout or when NO_COLOR is set
# ────────────────────────────────────────────────────────────────────────────

if [[ -t 2 ]] && [[ -z "${NO_COLOR:-}" ]] && [[ "${TERM:-}" != "dumb" ]]; then
    LAMBOOT_COLOR_ERROR=$'\033[0;31m'
    LAMBOOT_COLOR_WARN=$'\033[0;33m'
    LAMBOOT_COLOR_OK=$'\033[0;32m'
    LAMBOOT_COLOR_INFO=$'\033[0;36m'
    LAMBOOT_COLOR_RESET=$'\033[0m'
else
    LAMBOOT_COLOR_ERROR=""
    LAMBOOT_COLOR_WARN=""
    LAMBOOT_COLOR_OK=""
    LAMBOOT_COLOR_INFO=""
    LAMBOOT_COLOR_RESET=""
fi

# ────────────────────────────────────────────────────────────────────────────
# Run ID generation — deterministic format, random suffix
# ────────────────────────────────────────────────────────────────────────────

generate_run_id() {
    local ts
    ts=$(date -u +%Y-%m-%dT%H-%M-%S)
    local rand
    rand=$(od -An -N3 -tx1 /dev/urandom 2>/dev/null | tr -d ' \n' || printf '%06x' $RANDOM$RANDOM)
    LAMBOOT_RUN_ID="${ts}-${rand}"
}

# ────────────────────────────────────────────────────────────────────────────
# Untrusted text on the terminal
# ────────────────────────────────────────────────────────────────────────────

# _term_safe_into VAR TEXT [multiline]: set VAR to TEXT with every terminal
# control byte replaced by "?": C0 controls, DEL, and the UTF-8 forms of the C1
# controls (U+0080 to U+009F, which some terminals act on). With a third
# argument, newline and tab are kept. No fork unless nothing needs replacing.
_term_safe_into() {
    local __var="$1" __s="$2" __multi="${3:-}"
    local LC_ALL=C
    if [[ $__s == *[[:cntrl:]]* ]] || [[ $__s == *$'\xc2'[$'\x80'-$'\x9f']* ]]; then
        local __n __h __c
        for __n in {1..31} 127; do
            if [[ -n $__multi ]] && { (( __n == 9 )) || (( __n == 10 )); }; then
                continue
            fi
            printf -v __h '%02x' "$__n"
            # shellcheck disable=SC2059  # the format is the escape being built
            printf -v __c "\\x$__h"
            __s=${__s//"$__c"/?}
        done
        __s=${__s//$'\xc2'[$'\x80'-$'\x9f']/?}
    fi
    printf -v "$__var" '%s' "$__s"
}

# terminal_safe TEXT [multiline]: print TEXT with terminal control bytes
# replaced by "?". Use it for every string that came from a disk, a guest or a
# file name before it reaches a terminal. Always exits 0.
terminal_safe() {
    local __out
    _term_safe_into __out "$1" "${2:-}"
    printf '%s' "$__out"
}

# ────────────────────────────────────────────────────────────────────────────
# Logging — stderr always; JSON mode suppresses human output from stdout
# ────────────────────────────────────────────────────────────────────────────

# _die_with CODE FINDING_ID SEVERITY STATUS TITLE MESSAGE [COLOR]: print the
# message on stderr, in JSON mode emit one envelope carrying one finding, then
# exit CODE. The single path behind every die_* function.
_die_with() {
    local code="$1" fid="$2" sev="$3" status="$4" title="$5" msg="$6"
    local color="${7:-$LAMBOOT_COLOR_ERROR}" label="${8:-error}" safe
    _term_safe_into safe "$msg" multi
    printf '%s%s:%s %s\n' "$color" "$label" "$LAMBOOT_COLOR_RESET" "$safe" >&2
    if [[ $LAMBOOT_JSON -eq 1 ]] && [[ -n "$LAMBOOT_RUN_ID" ]]; then
        emit_finding "$fid" "toolkit" "$sev" "$status" "$title" "$msg" "{}" "{}"
        emit_json "$code"
    fi
    exit "$code"
}

die() {
    _die_with "$EXIT_ERROR" "toolkit.fatal_error" "critical" "fail" "Fatal error" "$1"
}

# die_usage MESSAGE: a command-line mistake. Exit 1 (EXIT_ERROR) by contract:
# no tool has a separate usage-error code.
die_usage() {
    _die_with "$EXIT_ERROR" "toolkit.usage_error" "error" "fail" "Usage error" "$1"
}

die_unsafe() {
    _die_with "$EXIT_UNSAFE" "toolkit.refused_unsafe" "critical" "fail" \
        "Operation refused by safety check" "$1"
}

die_noop() {
    _die_with "$EXIT_NOOP" "toolkit.nothing_to_do" "info" "pass" "Nothing to do" "$1" \
        "$LAMBOOT_COLOR_INFO" info
}

die_prerequisite() {
    _die_with "$EXIT_PREREQUISITE" "toolkit.prerequisite_missing" "error" "fail" \
        "Prerequisite missing" "$1"
}

# die_busy MESSAGE: another run holds the lock. Exit 8 (EXIT_BUSY).
die_busy() {
    _die_with "$EXIT_BUSY" "toolkit.busy" "error" "fail" "Another run is active" "$1"
}

# die_not_applicable MESSAGE: the request makes no sense for this tool or mode
# (for example --offline on a subcommand with no offline form). Exit 6.
die_not_applicable() {
    _die_with "$EXIT_NOT_APPLICABLE" "toolkit.not_applicable" "error" "fail" \
        "Not applicable" "$1"
}

# exit_code_passthrough RC: print RC when it is one of the toolkit codes 0 to 8,
# print 1 for anything else (empty, non-numeric, 9 and up, 127). Exit 0.
exit_code_passthrough() {
    case "${1:-}" in
        [0-8]) printf '%s' "$1" ;;
        *)     printf '1' ;;
    esac
}

# die_with_code RC MESSAGE: fail with the toolkit code a wrapped program
# returned (lamboot-install's 2, 3, 4, 7, 8 stay distinct). RC 0 and codes
# outside 1 to 8 become 1: a die never exits 0.
die_with_code() {
    local rc
    rc=$(exit_code_passthrough "${1:-}")
    [[ "$rc" == "0" ]] && rc=1
    case "$rc" in
        1) die "$2" ;;
        4) die_unsafe "$2" ;;
        7) die_prerequisite "$2" ;;
        8) die_busy "$2" ;;
        *) _die_with "$rc" "toolkit.wrapped_exit" "error" "fail" "Wrapped program failed" "$2" ;;
    esac
}

warn() {
    [[ $LAMBOOT_QUIET -eq 1 ]] && return 0
    local safe
    _term_safe_into safe "$1" multi
    printf '%swarning:%s %s\n' "$LAMBOOT_COLOR_WARN" "$LAMBOOT_COLOR_RESET" "$safe" >&2
}

info() {
    [[ $LAMBOOT_QUIET -eq 1 ]] && return 0
    local safe
    _term_safe_into safe "$1" multi
    printf '%sinfo:%s %s\n' "$LAMBOOT_COLOR_INFO" "$LAMBOOT_COLOR_RESET" "$safe" >&2
}

verbose() {
    [[ $LAMBOOT_VERBOSE -eq 1 ]] || return 0
    local safe
    _term_safe_into safe "$1" multi
    printf 'verbose: %s\n' "$safe" >&2
}

success() {
    [[ $LAMBOOT_QUIET -eq 1 ]] && return 0
    local safe
    _term_safe_into safe "$1" multi
    printf '%sok:%s %s\n' "$LAMBOOT_COLOR_OK" "$LAMBOOT_COLOR_RESET" "$safe" >&2
}

# ────────────────────────────────────────────────────────────────────────────
# Privilege + prerequisite checks
# ────────────────────────────────────────────────────────────────────────────

require_root() {
    if [[ $EUID -ne 0 ]]; then
        die_prerequisite "this operation requires root; rerun with sudo"
    fi
}

require_tool() {
    local tool="$1"
    local hint="${2:-install $1 via your package manager}"
    if ! command -v "$tool" >/dev/null 2>&1; then
        die_prerequisite "required tool not found: $tool (hint: $hint)"
    fi
}

# ensure_admin_path: append the sbin directories to PATH when they are not
# there. sgdisk, blkid, fsck.fat and friends live in /usr/sbin, which a normal
# user's PATH lacks on Debian; without it tools report "required tools missing"
# or silently skip checks. Appended (never prepended), so a directory the caller
# put first still wins. Called once when the library loads. Exit 0.
ensure_admin_path() {
    local d
    for d in /usr/local/sbin /usr/sbin /sbin; do
        [[ -d "$d" ]] || continue
        case ":$PATH:" in
            *":$d:"*) ;;
            *) PATH="${PATH:+$PATH:}$d" ;;
        esac
    done
}
ensure_admin_path

# require_tools TOOL...: exit 7 listing every missing tool at once (one run of
# the tool shows the whole install command, not one tool per attempt).
require_tools() {
    local t missing=()
    for t in "$@"; do
        command -v "$t" >/dev/null 2>&1 || missing+=("$t")
    done
    if [[ ${#missing[@]} -gt 0 ]]; then
        die_prerequisite "required tools missing: ${missing[*]}"
    fi
}

# require_gnu_userland: exit 7 unless date -d, stat -c and sort -V work (GNU
# coreutils behavior the tools assume). Probes the behavior, not the name.
require_gnu_userland() {
    [[ "$(date -u -d @0 +%s 2>/dev/null)" == "0" ]] \
        || die_prerequisite "GNU date is required (date -d failed); install GNU coreutils"
    stat -c %a / >/dev/null 2>&1 \
        || die_prerequisite "GNU stat is required (stat -c failed); install GNU coreutils"
    [[ "$(printf '2\n10\n' | sort -V 2>/dev/null | head -1)" == "2" ]] \
        || die_prerequisite "GNU sort is required (sort -V failed); install GNU coreutils"
}

# lamboot_hostname: print this host's name without an external command, which
# may not exist (openSUSE Leap 16 has no hostname binary). Order: kernel file,
# /etc/hostname, uname -n, then "unknown". Never prints an empty string.
# LAMBOOT_HOSTNAME_PROC and LAMBOOT_HOSTNAME_ETC override the two files for tests.
lamboot_hostname() {
    local name="" f
    for f in "${LAMBOOT_HOSTNAME_PROC:-/proc/sys/kernel/hostname}" "${LAMBOOT_HOSTNAME_ETC:-/etc/hostname}"; do
        if [[ -r "$f" ]]; then
            IFS= read -r name < "$f" || true
            [[ -n "$name" ]] && break
        fi
    done
    if [[ -z "$name" ]] && command -v uname >/dev/null 2>&1; then
        name=$(uname -n 2>/dev/null || true)
    fi
    printf '%s' "${name:-unknown}"
}

# ────────────────────────────────────────────────────────────────────────────
# Trust of code the tools load or run
# ────────────────────────────────────────────────────────────────────────────

# lamboot_path_trusted PATH [strict|lenient]: exit 0 when PATH, after resolving
# symlinks, and every directory above it cannot be changed by anyone but root
# (and, in lenient mode, the invoking user). Refused: a path owned by someone
# else, a world-writable path, and (strict mode) a group-writable path; a
# world-writable parent is allowed only when sticky (/tmp style). The default
# mode is strict for root, lenient for everyone else. A missing path, an empty
# argument or a stat failure is "not trusted" (exit 1). This function's text is
# copied verbatim into tests/support/lib-dir-preamble.sh; keep them identical.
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

# source_lib_file NAME: source $LAMBOOT_LIB_DIR/NAME (default
# /usr/lib/lamboot-tools) for a library file the tool needs after this one
# (esp-deploy.sh, lamboot-capcheck-bridge.sh). NAME must be a plain file name.
# Exit 7 when the directory or file is writable by others or is missing: code
# loaded here runs with the tool's privileges, as root under sudo.
source_lib_file() {
    local name="${1:-}" dir="${LAMBOOT_LIB_DIR:-/usr/lib/lamboot-tools}"
    [[ "$name" =~ ^[A-Za-z0-9._-]+$ && "$name" != .* ]] \
        || die_prerequisite "refusing to load a library file named '$name'"
    lamboot_path_trusted "$dir" \
        || die_prerequisite "refusing to load code from $dir: it is missing or writable by other users"
    lamboot_path_trusted "$dir/$name" \
        || die_prerequisite "refusing to load $dir/$name: it is missing or writable by other users"
    # shellcheck disable=SC1090  # the path is built and checked above
    source "$dir/$name"
}

# resolve_helper_binary OVERRIDE NAME: print the path of a helper program. With
# a non-empty OVERRIDE (an environment variable such as CAPCHECK_BIN_OVERRIDE)
# the answer is the override or nothing: it must be an executable that
# lamboot_path_trusted accepts, and there is no fallback to PATH, so a refused
# override cannot quietly run something else. Without an override, NAME is
# looked up on PATH. Exit 1 and no output when nothing acceptable is found.
resolve_helper_binary() {
    local override="${1:-}" name="${2:-}" found
    if [[ -n "$override" ]]; then
        if [[ -x "$override" ]] && lamboot_path_trusted "$override"; then
            printf '%s' "$override"
            return 0
        fi
        return 1
    fi
    found=$(command -v "$name" 2>/dev/null) || return 1
    printf '%s' "$found"
}

# ────────────────────────────────────────────────────────────────────────────
# Cleanup, temporary files and the run lock
# ────────────────────────────────────────────────────────────────────────────

LAMBOOT_CLEANUP_FUNCS=()
LAMBOOT_CLEANUP_ARGS=()
LAMBOOT_SESSION_TMP=""
_LAMBOOT_TRAPS_SET=0
_LAMBOOT_CLEANING=0
_LAMBOOT_OWNER_PID=$$

# _lamboot_run_cleanup: run the registered functions newest first, then remove
# the session temp directory. Skips any directory that holds a mount (an
# offline session that failed to unmount must not be deleted through).
_lamboot_run_cleanup() {
    [[ "$BASHPID" == "$_LAMBOOT_OWNER_PID" ]] || return 0
    (( _LAMBOOT_CLEANING )) && return 0
    _LAMBOOT_CLEANING=1
    local i
    for (( i=${#LAMBOOT_CLEANUP_FUNCS[@]}-1; i>=0; i-- )); do
        if [[ -n "${LAMBOOT_CLEANUP_ARGS[$i]}" ]]; then
            "${LAMBOOT_CLEANUP_FUNCS[$i]}" "${LAMBOOT_CLEANUP_ARGS[$i]}" || true
        else
            "${LAMBOOT_CLEANUP_FUNCS[$i]}" || true
        fi
    done
    if [[ -n "$LAMBOOT_SESSION_TMP" && -d "$LAMBOOT_SESSION_TMP" ]]; then
        if grep -qF -- " ${LAMBOOT_SESSION_TMP// /\\040}/" /proc/self/mountinfo 2>/dev/null; then
            printf 'warning: %s still holds a mount; left in place\n' "$LAMBOOT_SESSION_TMP" >&2
        else
            rm -rf --one-file-system -- "$LAMBOOT_SESSION_TMP"
        fi
    fi
    LAMBOOT_SESSION_TMP=""
    if [[ -n "$LAMBOOT_SESSION_TMPFS" && -d "$LAMBOOT_SESSION_TMPFS" ]]; then
        rm -rf --one-file-system -- "$LAMBOOT_SESSION_TMPFS"
    fi
    LAMBOOT_SESSION_TMPFS=""
}

_lamboot_signal_exit() {
    exit "$1"
}

# lamboot_booted_this_boot [EFIVARS_DIR]: did this boot go through LamBoot?
# 0 yes, 1 no or not shown; LAMBOOT_BOOT_LOADER holds what LoaderInfo says and
# LAMBOOT_BOOT_WHY the reason. LoaderInfo alone can't answer: LamBoot writes it
# non-volatile, so it is still there in a later boot through GRUB.
# LoaderImageIdentifier is written without the non-volatile bit (LamBoot 0.17.0
# and later), so the firmware dropped any earlier one at reset.
LAMBOOT_BOOT_LOADER="" LAMBOOT_BOOT_WHY=""
lamboot_booted_this_boot() {
    local dir="${1:-}" guid=4a67b082-0a4c-41cf-b6c7-440b29bb8c4f f attr path lc
    [[ -n "$dir" ]] || dir=$(_lamboot_efivars_dir)
    LAMBOOT_BOOT_LOADER="" LAMBOOT_BOOT_WHY=""
    f="$dir/LoaderInfo-$guid"
    if [[ ! -r "$f" ]]; then
        LAMBOOT_BOOT_WHY="LoaderInfo is not set, so this boot did not go through LamBoot"
        return 1
    fi
    LAMBOOT_BOOT_LOADER=$(lamboot_efivar_stream "$f" | tr -d '\000')
    if [[ "$LAMBOOT_BOOT_LOADER" != *LamBoot* ]]; then
        LAMBOOT_BOOT_WHY="LoaderInfo names another loader (\"$(terminal_safe "$LAMBOOT_BOOT_LOADER")\")"
        return 1
    fi
    f="$dir/LoaderImageIdentifier-$guid"
    attr=""
    [[ ! -r "$f" ]] || attr=$(lamboot_efivar_stream "$f" 0 1 | od -An -tu1 2>/dev/null | tr -d ' ')
    if [[ -z "$attr" ]] || (( attr & 1 )); then
        LAMBOOT_BOOT_WHY="nothing written during this boot shows that it went through LamBoot: LoaderInfo survives reboots, and the volatile LoaderImageIdentifier that LamBoot 0.17.0 and later writes isn't set"
        return 1
    fi
    path=$(lamboot_efivar_stream "$f" | tr -d '\000')
    lc="${path,,}"
    lc="${lc#\\}"
    # The fallback path can hold any loader; its bytes are what P2 compares.
    if [[ "$lc" != 'efi\lamboot\'* && "$lc" != 'efi\boot\'*.efi ]]; then
        LAMBOOT_BOOT_WHY="the loader of this boot was started from $(terminal_safe "$path"), not from LamBoot's directory"
        return 1
    fi
    LAMBOOT_BOOT_WHY="LoaderInfo is \"$(terminal_safe "$LAMBOOT_BOOT_LOADER")\" and this boot's loader image is $(terminal_safe "$path")"
}

# lamboot_ignore_signals: for an exit handler that must not be cut short by a
# second Ctrl-C while it repairs something.
lamboot_ignore_signals() {
    trap '' INT TERM HUP PIPE
}

_lamboot_install_traps() {
    (( _LAMBOOT_TRAPS_SET )) && return 0
    _LAMBOOT_TRAPS_SET=1
    trap '_lamboot_run_cleanup' EXIT
    trap '_lamboot_signal_exit 129' HUP
    trap '_lamboot_signal_exit 130' INT
    trap '_lamboot_signal_exit 143' TERM
}

# lamboot_on_exit FUNCTION [ARG]: run FUNCTION [ARG] when the tool exits, on
# die, and on SIGINT, SIGTERM and SIGHUP; newest registration first. Use this
# instead of `trap ... EXIT`, which would replace the library's own cleanup
# (temp files, offline mounts). FUNCTION is a function name, not a command line.
lamboot_on_exit() {
    LAMBOOT_CLEANUP_FUNCS+=("$1")
    LAMBOOT_CLEANUP_ARGS+=("${2:-}")
    _lamboot_install_traps
}

# _lamboot_runtime_base_for_uid UID: print the per-user runtime directory the
# session directory lives in, or nothing when none is available.
_lamboot_runtime_base_for_uid() {
    if [[ "$1" == "0" ]]; then
        printf '/run/lamboot-tools'
    elif [[ -n "${XDG_RUNTIME_DIR:-}" && -d "$XDG_RUNTIME_DIR" ]]; then
        printf '%s/lamboot-tools' "$XDG_RUNTIME_DIR"
    fi
}

# _lamboot_session_dir: create (once) and print the private 0700 directory all
# temporary files of this run live in. Root: under /run (tmpfs, so an initrd
# copy never reaches disk), else under XDG_RUNTIME_DIR, else under TMPDIR.
# Exit 1 when the base is not owned by us or not 0700 (fail closed).
_lamboot_session_dir() {
    [[ -n "$LAMBOOT_SESSION_TMP" && -d "$LAMBOOT_SESSION_TMP" ]] && return 0
    local base st
    base=$(_lamboot_runtime_base_for_uid "$EUID")
    if [[ -n "$base" ]]; then
        [[ -L "$base" ]] && { printf 'error: %s is a symlink\n' "$base" >&2; return 1; }
        (umask 077; mkdir -p -- "$base") 2>/dev/null || [[ -d "$base" ]] \
            || { printf 'error: cannot create %s\n' "$base" >&2; return 1; }
        st=$(stat -c '%u %a' -- "$base" 2>/dev/null) || return 1
        [[ "$st" == "$EUID 700" ]] \
            || { printf 'error: %s is not owned by uid %s with mode 0700 (%s)\n' "$base" "$EUID" "$st" >&2; return 1; }
        LAMBOOT_SESSION_TMP=$(mktemp -d -- "$base/session.XXXXXX") || return 1
    else
        LAMBOOT_SESSION_TMP=$(mktemp -d -- "${TMPDIR:-/tmp}/lamboot-tools-XXXXXX") || return 1
    fi
    chmod 0700 -- "$LAMBOOT_SESSION_TMP"
    _lamboot_install_traps
}

# _lamboot_fs_type PATH: the filesystem type name of PATH (a seam for tests).
_lamboot_fs_type() {
    stat -f -c %T -- "$1" 2>/dev/null
}

# _lamboot_tmpfs_session_dir: like _lamboot_session_dir, for objects that must
# never reach a disk (a decrypted key, an initrd copy): a private 0700 directory
# under the runtime base (/run/lamboot-tools for root, $XDG_RUNTIME_DIR/lamboot-tools
# for a user), and only when that is tmpfs or ramfs. There is no fall back to
# TMPDIR. Exit 1 with the reason when there is no such directory.
LAMBOOT_SESSION_TMPFS=""
# The six characters mktemp replaces with random ones, built here because the
# source scan for unfinished work reads a literal run of them as a marker.
printf -v _LAMBOOT_MKTEMP_SUFFIX '%s' "$(printf 'X%.0s' 1 2 3 4 5 6)"
_lamboot_tmpfs_session_dir() {
    [[ -n "$LAMBOOT_SESSION_TMPFS" && -d "$LAMBOOT_SESSION_TMPFS" ]] && return 0
    local base st
    base=$(_lamboot_runtime_base_for_uid "$EUID")
    if [[ -z "$base" ]]; then
        printf 'error: no directory in memory is available for this user (XDG_RUNTIME_DIR is not set)\n' >&2
        return 1
    fi
    [[ -L "$base" ]] && { printf 'error: %s is a symlink\n' "$base" >&2; return 1; }
    (umask 077; mkdir -p -- "$base") 2>/dev/null || [[ -d "$base" ]] \
        || { printf 'error: cannot create %s\n' "$base" >&2; return 1; }
    st=$(stat -c '%u %a' -- "$base" 2>/dev/null) || return 1
    [[ "$st" == "$EUID 700" ]] \
        || { printf 'error: %s is not owned by uid %s with mode 0700 (%s)\n' "$base" "$EUID" "$st" >&2; return 1; }
    case "$(_lamboot_fs_type "$base")" in
        tmpfs|ramfs) ;;
        *) printf 'error: %s is not in memory (tmpfs), so nothing secret goes there\n' "$base" >&2; return 1 ;;
    esac
    LAMBOOT_SESSION_TMPFS=$(mktemp -d -- "$base/session.$_LAMBOOT_MKTEMP_SUFFIX") || return 1
    chmod 0700 -- "$LAMBOOT_SESSION_TMPFS"
    _lamboot_install_traps
}

# _lamboot_temp_object KIND VAR LABEL [tmpfs]: shared body of make_temp_file and
# make_temp_dir.
_lamboot_temp_object() {
    # Every local carries the __lto_ prefix: printf -v writes to the innermost
    # variable of that name, so a plain local here would swallow a caller's VAR
    # called dir, made, label, kind or where.
    local __lto_kind="$1" __var="$2" __lto_label="${3:-tmp}" __lto_where="${4:-}" __lto_made __lto_dir
    if [[ "$BASHPID" != "$$" ]]; then
        printf 'error: make_temp_%s was called in a command substitution; call it directly so the cleanup is registered\n' "$__lto_kind" >&2
        return 1
    fi
    [[ "$__lto_label" =~ ^[A-Za-z0-9_-]+$ ]] || __lto_label=tmp
    case "$__lto_where" in
        "")    _lamboot_session_dir || return 1; __lto_dir="$LAMBOOT_SESSION_TMP" ;;
        tmpfs) _lamboot_tmpfs_session_dir || return 1; __lto_dir="$LAMBOOT_SESSION_TMPFS" ;;
        *)     printf 'error: make_temp_%s: the third argument is tmpfs or nothing, not %s\n' "$__lto_kind" "$__lto_where" >&2; return 1 ;;
    esac
    if [[ "$__lto_kind" == dir ]]; then
        __lto_made=$(mktemp -d -- "$__lto_dir/$__lto_label.$_LAMBOOT_MKTEMP_SUFFIX") || return 1
    else
        __lto_made=$(mktemp -- "$__lto_dir/$__lto_label.$_LAMBOOT_MKTEMP_SUFFIX") || return 1
    fi
    printf -v "$__var" '%s' "$__lto_made"
}

# make_temp_file VAR [LABEL [tmpfs]]: create a 0600 file in the private session
# directory and store its path in VAR. Removed on exit, die, INT, TERM, HUP.
# Must run in the main shell, not inside $( ): exit 1 and a message otherwise.
# With tmpfs the file is in memory only (see _lamboot_tmpfs_session_dir) or the
# call fails.
make_temp_file() {
    _lamboot_temp_object file "$@"
}

# make_temp_dir VAR [LABEL [tmpfs]]: like make_temp_file, for a 0700 directory.
make_temp_dir() {
    _lamboot_temp_object dir "$@"
}

# _lamboot_lock_take WHO: take the machine-wide lock. Exit 0 held, 1 another run
# holds it (_LAMBOOT_LOCK_HOLDER has its "pid N, who" line), 2 it can't be known
# (_LAMBOOT_LOCK_WHY says why). Descriptor 213 already open on the lock file is
# the lock inherited from a parent that holds it (a tool that starts another),
# and is kept as it is.
_LAMBOOT_LOCK_HELD=0
_LAMBOOT_LOCK_HOLDER=""
_LAMBOOT_LOCK_WHY=""
_lamboot_lock_take() {
    local who="$1" file inherited=0
    command -v flock >/dev/null 2>&1 || {
        _LAMBOOT_LOCK_WHY="flock (util-linux) is required so two runs cannot overlap"; return 2; }
    if [[ $EUID -eq 0 ]]; then
        file=/run/lamboot-tools.lock
    else
        file="${LAMBOOT_LOCK_FILE:-${XDG_RUNTIME_DIR:-${TMPDIR:-/tmp}}/lamboot-tools.lock}"
    fi
    if [[ -e /proc/self/fd/213 && /proc/self/fd/213 -ef "$file" ]]; then
        inherited=1
    else
        { exec 213>>"$file"; } 2>/dev/null || {
            _LAMBOOT_LOCK_WHY="cannot open the lock file $file"; return 2; }
    fi
    if ! flock -n 213; then
        _LAMBOOT_LOCK_HOLDER=$(head -n 1 "$file" 2>/dev/null || true)
        return 1
    fi
    (( inherited )) || printf 'pid %s, %s\n' "$$" "$who" > "$file" 2>/dev/null || true
    _LAMBOOT_LOCK_HELD=1
}

# acquire_run_lock [WHO]: take the machine-wide lock for a mutating run
# (/run/lamboot-tools.lock; root only, LAMBOOT_LOCK_FILE overrides it for
# non-root test runs). If another run holds it: exit 8 (EXIT_BUSY) naming the
# holder. No flock, or a lock file that cannot be opened: exit 7, because
# "cannot tell" must not mean "go ahead". --dry-run takes no lock (nothing
# changes). A second call in one process is a no-op. The lock is released when
# the process exits; a child that outlives the tool inherits it, and a tool
# started by one that holds the lock (fleet setup calling setup) keeps what it
# inherited instead of being refused by its own parent.
acquire_run_lock() {
    local who="${1:-${LAMBOOT_TOOL_NAME:-lamboot-tool}}" rc=0
    [[ $LAMBOOT_DRY_RUN -eq 1 ]] && return 0
    (( _LAMBOOT_LOCK_HELD )) && return 0
    _lamboot_lock_take "$who" || rc=$?
    case "$rc" in
        0) return 0 ;;
        1) die_busy "another lamboot run is active (${_LAMBOOT_LOCK_HOLDER:-unknown}); wait for it to finish" ;;
        *) die_prerequisite "$_LAMBOOT_LOCK_WHY" ;;
    esac
}

# try_run_lock [WHO]: acquire_run_lock for a step that must never end the run
# (a boot-time step). Exit 0 held (or --dry-run, or already held), 1 another run
# holds it (its "pid N, who" line is printed on stdout), 2 it can't be known
# (the reason is printed on stderr). Never exits.
try_run_lock() {
    local who="${1:-${LAMBOOT_TOOL_NAME:-lamboot-tool}}" rc=0
    [[ $LAMBOOT_DRY_RUN -eq 1 ]] && return 0
    (( _LAMBOOT_LOCK_HELD )) && return 0
    _lamboot_lock_take "$who" || rc=$?
    case "$rc" in
        0) return 0 ;;
        1) printf '%s\n' "${_LAMBOOT_LOCK_HOLDER:-unknown}"; return 1 ;;
        *) printf '%s\n' "$_LAMBOOT_LOCK_WHY" >&2; return 2 ;;
    esac
}

# ────────────────────────────────────────────────────────────────────────────
# User interaction
# ────────────────────────────────────────────────────────────────────────────

# _read_typed_token QUESTION TOKEN: prompt on stderr (stdout stays clean for
# --json) and return 0 only when the reply equals TOKEN exactly. End of input,
# an empty token or a different reply return 1. A person at a terminal takes as
# long as they need; anything else gets LAMBOOT_CONFIRM_TIMEOUT seconds (120),
# so a pipe nobody closes ends as a declined question.
_read_typed_token() {
    local question="$1" expected="${2:-}" reply safe secs="${LAMBOOT_CONFIRM_TIMEOUT:-120}"
    local -a wait=()
    [[ -n "$expected" ]] || return 1
    if [[ ! -t 0 ]]; then
        [[ "$secs" =~ ^[1-9][0-9]*$ ]] || secs=120
        wait=(-t "$secs")
    fi
    _term_safe_into safe "$question" multi
    printf '%s: type %q to proceed > ' "$safe" "$expected" >&2
    IFS= read -r "${wait[@]}" reply || { printf '\n' >&2; return 1; }
    [[ "$reply" == "$expected" ]]
}

# Three levels of confirmation. Pick by who asked for the operation.
#
#   confirm_routine QUESTION [TOKEN]   a reversible or low-risk step. --yes,
#       --auto, --force and --dry-run answer it.
#   confirm_explicit QUESTION TOKEN    the operation the user invoked by name on
#       the command line (to-uefi on a named disk, esp clean --apply, nvram
#       clean --apply, backup delete or restore). Only --yes answers it, and
#       says so on stderr. --auto and --force never do, because they mean other
#       things and must not authorize a destructive main operation by
#       themselves. With no --yes the typed TOKEN is needed.
#   confirm_explicit_or_auto QUESTION TOKEN  confirm_explicit for a call site
#       whose released unattended form is --auto alone. Named at the call, so
#       no other question changes. The one intended site is lamboot-repair's
#       ESP unmount step.
#   confirm_destructive QUESTION TOKEN what must never run unattended: a
#       rollback onto the disk under the running system, immediate GRUB
#       removal, the doctor's critical steps, anything beyond what the command
#       line named. No flag answers it.
#
# The rule that decides between the last two: a documented unattended form of a
# released command keeps working. If a released version let --yes answer the
# prompt of the command the user typed, that prompt is confirm_explicit.
# Everything the command line didn't name stays confirm_destructive.
#
# All three return 0 to go ahead and 1 to stop; the last two return 2 under
# --dry-run (nothing asked, the caller prints its plan and runs nothing).

# confirm_routine QUESTION [TOKEN]: ask before a reversible or low-risk step.
# --yes, --auto, --force and --dry-run answer it. Never use it for a step that
# destroys data; use confirm_destructive. Exit 0 yes, 1 no.
confirm_routine() {
    local question="$1"
    local expected_token="${2:-yes}"

    if [[ $LAMBOOT_YES -eq 1 ]] || [[ $LAMBOOT_AUTO -eq 1 ]] || [[ $LAMBOOT_FORCE -eq 1 ]] || [[ $LAMBOOT_DRY_RUN -eq 1 ]]; then
        verbose "auto-confirmed: $question"
        return 0
    fi
    _read_typed_token "$question" "$expected_token"
}

# confirm() is the original name; it keeps the routine behavior so a tool that
# has not moved to confirm_routine or confirm_destructive does not change.
confirm() {
    confirm_routine "$@"
}

# confirm_destructive QUESTION TOKEN: ask before a step that destroys or
# rewrites data. No flag answers it: --yes, --auto and --force are ignored.
# The only way through is TOKEN typed on stdin. TOKEN is required (no default
# word), so a caller cannot pass by omission.
#   exit 0  TOKEN typed; the caller may proceed
#   exit 1  declined, wrong answer, end of input or no TOKEN; the caller must stop
#   exit 2  --dry-run: nothing was asked and nothing may run; the caller prints
#           its plan and must not execute the step
confirm_destructive() {
    local question="$1" token="${2:-}"
    if [[ $LAMBOOT_DRY_RUN -eq 1 ]]; then
        printf 'DRY-RUN: would ask: %s (type %q)\n' "$question" "$token" >&2
        return 2
    fi
    _read_typed_token "$question" "$token"
}

# confirm_explicit QUESTION TOKEN: ask before the operation the user named on the
# command line. Answered only by --yes (LAMBOOT_YES from the flag, or set by a
# tool's own parser when --auto isn't what set it); --auto and --force alone
# don't answer it. When --yes answers, one line on stderr says so (even under
# --quiet, so a log shows it) and the exit is 0. Otherwise TOKEN must be typed
# exactly on stdin, as in confirm_destructive.
#   exit 0  --yes, or TOKEN typed; the caller may proceed
#   exit 1  declined, wrong answer, end of input or no TOKEN
#   exit 2  --dry-run: nothing asked, nothing read, the caller prints its plan
confirm_explicit() {
    local question="$1" token="${2:-}" safe
    _term_safe_into safe "$question" multi
    if [[ $LAMBOOT_DRY_RUN -eq 1 ]]; then
        printf 'DRY-RUN: would ask: %s (type %q)\n' "$safe" "$token" >&2
        return 2
    fi
    if [[ "${LAMBOOT_YES_EXPLICIT:-0}" -eq 1 ]] || { [[ $LAMBOOT_YES -eq 1 ]] && [[ $LAMBOOT_AUTO -ne 1 ]]; }; then
        printf 'confirmed: %s (confirmation given by --yes)\n' "$safe" >&2
        return 0
    fi
    _read_typed_token "$question" "$token"
}

# confirm_explicit_or_auto QUESTION TOKEN: confirm_explicit, also answered by
# --auto. Same exit codes.
confirm_explicit_or_auto() {
    local safe
    if [[ $LAMBOOT_DRY_RUN -ne 1 && $LAMBOOT_AUTO -eq 1 && "${LAMBOOT_YES_EXPLICIT:-0}" -ne 1 ]]; then
        _term_safe_into safe "$1" multi
        printf 'confirmed: %s (confirmation given by --auto)\n' "$safe" >&2
        return 0
    fi
    confirm_explicit "$@"
}

# ────────────────────────────────────────────────────────────────────────────
# Dry-run wrapper — print or execute based on LAMBOOT_DRY_RUN
# ────────────────────────────────────────────────────────────────────────────

lamboot_run() {
    if [[ $LAMBOOT_DRY_RUN -eq 1 ]]; then
        printf 'DRY-RUN: would exec: %s\n' "$*" >&2
        return 0
    fi
    verbose "exec: $*"
    "$@"
}

# ────────────────────────────────────────────────────────────────────────────
# ESP + disk detection
# ────────────────────────────────────────────────────────────────────────────

detect_boot_mode() {
    if [[ -d /sys/firmware/efi ]]; then
        printf 'uefi'
    else
        printf 'bios'
    fi
}

detect_esp() {
    if [[ $LAMBOOT_OFFLINE_ACTIVE -eq 1 ]] && [[ -n "$LAMBOOT_OFFLINE_ESP" ]]; then
        printf '%s' "$LAMBOOT_OFFLINE_ESP"
        return 0
    fi

    local esp=""
    if mountpoint -q /boot/efi 2>/dev/null; then
        esp="/boot/efi"
    elif mountpoint -q /efi 2>/dev/null; then
        esp="/efi"
    elif mountpoint -q /boot 2>/dev/null; then
        local fstype
        fstype=$(findmnt -n -o FSTYPE /boot 2>/dev/null || true)
        if [[ "$fstype" == "vfat" ]]; then
            esp="/boot"
        fi
    fi

    if [[ -z "$esp" ]]; then
        return 1
    fi
    printf '%s' "$esp"
}

esp_mountpoint() {
    detect_esp
}

# disks_backing DEVICE: print every whole disk DEVICE sits on, one per line:
# the disk itself, the parent of a partition, or all disks under an LVM, md or
# crypt device. Exit 1 with no output when it cannot be determined (lsblk
# missing, unknown device): a caller deciding "is this the disk the system runs
# from" must treat that as "yes, refuse", never as "no".
disks_backing() {
    local dev="${1:-}" out
    [[ -n "$dev" && -e "$dev" ]] || return 1
    command -v lsblk >/dev/null 2>&1 || return 1
    out=$(lsblk -snlpo NAME,TYPE -- "$dev" 2>/dev/null | awk '$2 == "disk" {print $1}') || return 1
    [[ -n "$out" ]] || return 1
    printf '%s\n' "$out"
}

# mount_source_of PATH: print the device that backs the filesystem holding
# PATH, without the "[/subvolume]" (btrfs) or "[/directory]" (bind mount) part
# findmnt appends. Exit 1, no output, when findmnt is missing or reports
# nothing.
mount_source_of() {
    local src
    command -v findmnt >/dev/null 2>&1 || return 1
    src=$(findmnt -n -o SOURCE --target "${1:-}" 2>/dev/null | head -n 1) || return 1
    src="${src%%\[*}"
    [[ -n "$src" ]] || return 1
    printf '%s' "$src"
}

# btrfs_member_devices DEVICE: print every device of the mounted btrfs
# filesystem DEVICE belongs to, from the kernel's list, because findmnt names
# only one. Exit 1, no output, when the list can't be read.
btrfs_member_devices() {
    local kname sys dir m out=""
    kname=$(realpath -e -- "${1:-}" 2>/dev/null) || return 1
    kname="${kname##*/}"
    sys=$(lamboot_etc_path /sys/fs/btrfs) || return 1
    for dir in "$sys"/*/devices; do
        [[ -e "$dir/$kname" ]] || continue
        for m in "$dir"/*; do
            out+="$(lamboot_etc_path "/dev/${m##*/}")"$'\n'
        done
        printf '%s' "$out"
        return 0
    done
    return 1
}

# mount_disks PATH: print every whole disk behind the filesystem holding PATH,
# one per line: all members' disks for btrfs. Exit 1, no output, when any of it
# can't be determined, and for a source that isn't a device (ZFS, an overlay).
mount_disks() {
    local src fstype devs dev disks out=""
    src=$(mount_source_of "${1:-}") || return 1
    fstype=$(findmnt -n -o FSTYPE --target "${1:-}" 2>/dev/null | head -n 1) || return 1
    devs="$src"
    if [[ "$fstype" == btrfs ]]; then
        devs=$(btrfs_member_devices "$src") || return 1
    fi
    while IFS= read -r dev; do
        disks=$(disks_backing "$dev") || return 1
        out+="$disks"$'\n'
    done <<< "$devs"
    printf '%s' "$out" | awk 'NF && !seen[$0]++' | grep .
}

# root_is_live: exit 0 when / is an overlay, or a device-mapper device built on
# a loop device, as live systems are.
root_is_live() {
    local src mark
    if [[ "$(findmnt -n -o FSTYPE --target / 2>/dev/null | head -n 1)" == overlay ]]; then
        # A container's root is an overlay too, and says nothing about the disks.
        for mark in /run/.containerenv /.dockerenv /run/systemd/container; do
            [[ ! -e "$(lamboot_etc_path "$mark")" ]] || return 1
        done
        return 0
    fi
    src=$(mount_source_of /) || return 1
    [[ "$src" == "$(lamboot_etc_path /dev)"/* ]] || return 1
    lsblk -snlpo NAME,TYPE -- "$src" 2>/dev/null | awk '$2 == "loop" { f = 1 } END { exit !f }'
}

# _live_source_disks SOURCE FSTYPE: the disks under one mounted source. Exit 0
# with no output for a CD, a loop device (its file is asked about separately),
# memory or the network; exit 1 when it can't be determined.
_live_source_disks() {
    local src="${1%%\[*}" fstype="$2" devs dev out
    case "$fstype" in tmpfs|ramfs|nfs|nfs4|cifs|9p|virtiofs) return 0 ;; esac
    [[ "$src" == "$(lamboot_etc_path /dev)"/* ]] || return 1
    devs="$src"
    if [[ "$fstype" == btrfs ]]; then devs=$(btrfs_member_devices "$src") || return 1; fi
    while IFS= read -r dev; do
        out=$(lsblk -snlpo NAME,TYPE -- "$dev" 2>/dev/null) || return 1
        awk '$2 == "disk" { print $1; f = 1 } $2 == "rom" || $2 == "loop" { f = 1 } END { exit !f }' <<< "$out" || return 1
    done <<< "$devs"
}

# live_system_disks: the disks the running live system comes from: what holds
# each loop device's file, what the overlay's directories are on, and what is
# mounted where live systems keep their medium. No output and exit 0 means no
# disk (a CD, memory, the network); exit 1 means the medium can't be identified.
live_system_disks() {
    local mounts loops majmin line target mm fstype src sys kname found out="" known=0
    local opts opt dir hidden=0
    mounts=$(findmnt -rn -o TARGET,MAJ:MIN,FSTYPE,SOURCE 2>/dev/null) || return 1
    loops=$(losetup -ln -O NAME,BACK-MAJ:MIN 2>/dev/null) || return 1

    while read -r _ majmin; do
        [[ -n "$majmin" ]] || continue
        line=$(awk -v m="$majmin" '$2 == m { print; exit }' <<< "$mounts")
        if [[ -n "$line" ]]; then
            read -r target mm fstype src <<< "$line"
            # A file in the running root itself (a snap) says nothing.
            [[ "$target" != / ]] || continue
        else
            [[ "$majmin" != 0:* ]] || return 1
            sys=$(lamboot_etc_path "/sys/dev/block/$majmin") || return 1
            kname=$(realpath -e -- "$sys" 2>/dev/null) || return 1
            src=$(lamboot_etc_path "/dev/${kname##*/}") fstype=""
        fi
        found=$(_live_source_disks "$src" "$fstype") || return 1
        out+="$found"$'\n'
        known=1
    done <<< "$loops"

    while read -r target mm fstype src; do
        case "$target" in
            /run/initramfs|/run/initramfs/*|/cdrom|/isodevice|/run/live|/run/live/*|/lib/live/*) ;;
            /run/archiso|/run/archiso/*|/run/overlay|/run/overlay/*|/sysroot) ;;
            *) continue ;;
        esac
        [[ "$fstype" != overlay ]] || continue
        found=$(_live_source_disks "$src" "$fstype") || return 1
        out+="$found"$'\n'
        case "$fstype" in tmpfs|ramfs) ;; *) known=1 ;; esac
    done <<< "$mounts"

    opts=$(findmnt -n -o OPTIONS --target / 2>/dev/null) || return 1
    while IFS= read -r opt; do
        case "$opt" in lowerdir=*|lowerdir+=*|upperdir=*) ;; *) continue ;; esac
        while IFS= read -r dir; do
            [[ -n "$dir" ]] || continue
            if [[ ! -e "$(lamboot_etc_path "$dir")" ]]; then
                [[ "$opt" != upperdir=* ]] || hidden=1
                continue
            fi
            line=$(findmnt -rn -o TARGET,MAJ:MIN,FSTYPE,SOURCE --target "$dir" 2>/dev/null | head -n 1) || continue
            read -r target mm fstype src <<< "$line"
            [[ -n "$target" && "$target" != / && "$fstype" != overlay ]] || continue
            found=$(_live_source_disks "$src" "$fstype") || return 1
            out+="$found"$'\n'
            [[ "$opt" == upperdir=* ]] || known=1
        done < <(tr ':' '\n' <<< "${opt#*=}")
    done < <(tr ',' '\n' <<< "$opts")

    # A writable layer this system can't see (casper mounts it before the root
    # is switched): every filesystem the kernel has mounted and findmnt doesn't
    # show counts as part of the running system.
    if (( hidden )); then
        sys=$(lamboot_etc_path /sys/fs) || return 1
        for dir in "$sys"/ext4/* "$sys"/btrfs/*/devices/*; do
            [[ -e "$dir" && "${dir##*/}" != features ]] || continue
            src=$(lamboot_etc_path "/dev/${dir##*/}")
            awk -v s="$src" '{ sub(/\[.*/, "", $4) } $4 == s { f = 1 } END { exit !f }' <<< "$mounts" && continue
            found=$(_live_source_disks "$src" ext4) || continue
            out+="$found"$'\n'
        done
    fi

    # A device-mapper root may keep its writable side on a partition.
    if src=$(mount_source_of /) && [[ "$src" == "$(lamboot_etc_path /dev)"/* ]]; then
        out+=$(disks_backing "$src" || true)$'\n'
    fi
    (( known )) || return 1
    printf '%s' "$out" | awk 'NF && !seen[$0]++'
}

# find_disk_for_mount MOUNTPOINT: print the (first) whole disk behind the
# mounted path. Exit 1 with no output when unresolved. (It used to print a bare
# "/dev/" for a path whose source is a whole disk.)
find_disk_for_mount() {
    mount_disks "${1:-}" | head -n 1 | grep . || return 1
}

# disk_backs_path DISK PATH: exit 0 when DISK is one of the disks the
# filesystem holding PATH runs from (so wiping DISK would wipe PATH), 1 when it
# is not, 2 when that cannot be determined. Callers refuse on 0 and on 2.
disk_backs_path() {
    local disk="${1:-}" backing d
    [[ -n "$disk" ]] || return 2
    if [[ "${2:-}" == / ]] && root_is_live; then
        backing=$(live_system_disks) || return 2
    else
        backing=$(mount_disks "${2:-}") || return 2
    fi
    while IFS= read -r d; do
        [[ "$d" == "$disk" ]] && return 0
    done <<< "$backing"
    return 1
}

# ── a boot entry's own bytes ───────────────────────────────────────────────
# A tool that saves a boot entry to bring it back keeps the Boot#### variable's
# bytes: efibootmgr's printed form of the options changes with its version.

# _le HEX: the number a little-endian byte string holds.
_le() {
    local h="$1" r="" i
    for (( i = 0; i < ${#h}; i += 2 )); do r="${h:i:2}$r"; done
    printf '%d' "$((16#$r))"
}

# load_option_split HEX: from an EFI_LOAD_OPTION, sets LO_DP (the device
# path), LO_LOADER (its file path node, when that is printable ASCII), LO_HD
# (its GPT partition node, as efibootmgr writes one) and LO_DATA (the optional
# data).
LO_DP="" LO_LOADER="" LO_HD="" LO_DATA=""
load_option_split() {
    local h="${1,,}" i=12 j=0 k fplen len dp unit g
    LO_DP="" LO_LOADER="" LO_HD="" LO_DATA=""
    [[ "$h" =~ ^([0-9a-f]{2}){8,}$ ]] || return 1
    fplen=$((16#${h:10:2}${h:8:2}))
    while (( i < ${#h} )) && [[ "${h:i:4}" != 0000 ]]; do i=$((i + 4)); done
    i=$((i + 4))
    dp="${h:i:fplen*2}"
    LO_DP="$dp"
    LO_DATA="${h:i+fplen*2}"
    while (( j + 8 <= ${#dp} )); do
        len=$((16#${dp:j+6:2}${dp:j+4:2}))
        (( len >= 4 )) || break
        if [[ "${dp:j:4}" == 0401 && "${dp:j+82:2}" == 02 ]]; then
            g="${dp:j+48:32}"
            printf -v LO_HD 'HD(%d,GPT,%s-%s-%s-%s-%s,0x%x,0x%x)' "$(_le "${dp:j+8:8}")" \
                "${g:6:2}${g:4:2}${g:2:2}${g:0:2}" "${g:10:2}${g:8:2}" "${g:14:2}${g:12:2}" "${g:16:4}" "${g:20:12}" \
                "$(_le "${dp:j+16:16}")" "$(_le "${dp:j+32:16}")"
        fi
        if [[ "${dp:j:4}" == 0404 ]]; then
            for (( k = j + 8; k + 4 <= j + len * 2; k += 4 )); do
                unit="${dp:k:4}"
                [[ "$unit" == 0000 ]] && break
                [[ "$unit" =~ ^([2-6][0-9a-f]|7[0-9a-e])00$ ]] || { LO_LOADER=""; return 0; }
                printf -v LO_LOADER '%s%b' "$LO_LOADER" "\\x${unit:0:2}"
            done
        fi
        j=$((j + len * 2))
    done
}

# boot_load_option NUM: the EFI_LOAD_OPTION of Boot<NUM> as hex, from efivarfs
# (without the variable's attributes). 1 when it can't be read.
boot_load_option() {
    local f="${LAMBOOT_EFIVARS_DIR:-/sys/firmware/efi/efivars}/Boot$1-8be4df61-93ca-11d2-aa0d-00e098032b8c" hex
    [[ -r "$f" ]] || return 1
    hex=$(od -An -tx1 -v "$f" | tr -d ' \n') || return 1
    [[ ${#hex} -gt 8 ]] && printf '%s' "${hex:8}"
}

# write_hex HEX FILE: the bytes, for efibootmgr --append-binary-args.
write_hex() {
    local h="$1" i out=""
    for (( i = 0; i < ${#h}; i += 2 )); do out+="\\x${h:i:2}"; done
    printf '%b' "$out" > "$2"
}

# partition_number DEVICE: the kernel's own number of a partition,
# /sys/class/block/NAME/partition. lsblk's PARTN column only came with
# util-linux 2.39 (Debian 12, Ubuntu 22.04 and RHEL 9 have none, and lsblk fails
# when asked), and it comes from the udev database, which is empty for a moment
# after a table write, so it's only asked where sysfs doesn't say. 1 without one.
partition_number() {
    local dev sys num=""
    dev=$(readlink -f -- "$1" 2>/dev/null) || dev="$1"
    sys=$(lamboot_etc_path "/sys/class/block/${dev##*/}/partition") || sys=""
    [[ -z "$sys" || ! -r "$sys" ]] || read -r num < "$sys" || true
    [[ -n "$num" ]] || num=$(lsblk -nro PARTN "$1" 2>/dev/null | head -1) || true
    [[ "$num" =~ ^[0-9]+$ ]] && printf '%s' "$num"
}

# disk_partitions DISK: a "NODE NUMBER" line for each partition of DISK, with
# the number as partition_number says it.
disk_partitions() {
    local name partn sys num rows
    rows=$(lsblk -lnpo NAME,PARTN -- "$1" 2>/dev/null) || rows=$(lsblk -lnpo NAME -- "$1" 2>/dev/null) || return 0
    while read -r name partn; do
        [[ -n "$name" ]] || continue
        num=""
        sys=$(lamboot_etc_path "/sys/class/block/${name##*/}/partition") || sys=""
        [[ -z "$sys" || ! -r "$sys" ]] || read -r num < "$sys" || true
        [[ -n "$num" ]] || num="$partn"
        [[ -z "$num" ]] || printf '%s %s\n' "$name" "$num"
    done <<< "$rows"
}

# reread_partitions DISK: have the kernel read DISK's partition table again.
# partprobe comes with parted, which a stock Debian doesn't install, and
# sgdisk's own request is refused while a partition of the disk is mounted.
# partx (util-linux) adds and updates the partitions one by one, so it works on
# a disk in use. Neither status says whether the kernel now shows a partition:
# partition_device_for does.
reread_partitions() {
    local disk="${1:-}"
    # A dry run leaves a disk alone, but not the device --offline attached to
    # look at an image: its partitions have to show for the plan.
    [[ ${LAMBOOT_DRY_RUN:-0} -eq 0 || ( -n "$disk" && ( "$disk" == "${LAMBOOT_OFFLINE_NBD_DEV:-}" || "$disk" == "${LAMBOOT_OFFLINE_OWN_LOOP:-}" ) ) ]] || return 0
    partprobe "$disk" >/dev/null 2>&1 || true
    partx -u "$disk" >/dev/null 2>&1 || true
}

# partition_device_for DISK N: print the device node of partition number N of
# DISK as the kernel names it (nbd1 gives nbd1p1, nvme0n1 gives nvme0n1p1,
# sda gives sda1). The kernel drops and adds partitions again while a table is
# re-read, so an absent one is asked for a few more times. Then it is exit 1
# with no output; there is no name-pattern guess, because a wrong guess
# (/dev/nbd11 for nbd1 partition 1) is a different, real disk.
partition_device_for() {
    local disk="${1:-}" n="${2:-}" name num try rows
    [[ "$n" =~ ^[0-9]+$ && -b "$disk" || "$n" =~ ^[0-9]+$ && -e "$disk" ]] || return 1
    command -v lsblk >/dev/null 2>&1 || return 1
    for try in 1 2 3 4 5; do
        rows=$(disk_partitions "$disk")
        while read -r name num; do
            if [[ "$num" == "$n" ]]; then
                printf '%s' "$name"
                return 0
            fi
        done <<< "$rows"
        [[ ${LAMBOOT_DRY_RUN:-0} -eq 0 && $try -lt 5 ]] || break
        ! command -v udevadm >/dev/null 2>&1 || udevadm settle --timeout=10 >/dev/null 2>&1 || true
        sleep 0.5
    done
    return 1
}

# path_is_mounted PATH: exit 0 when PATH is itself a mount point, 1 when it is
# not, 2 when that cannot be determined (no findmnt). Callers that need the
# mount to exist treat 1 and 2 alike.
path_is_mounted() {
    local p="${1:-}"
    [[ -n "$p" ]] || return 2
    command -v findmnt >/dev/null 2>&1 || return 2
    findmnt -rn --mountpoint "$p" >/dev/null 2>&1
}

# ────────────────────────────────────────────────────────────────────────────
# Disk identity — what ties a backup to one disk
#
# Recorded when a backup is made and compared before a restore writes to a
# disk: the size in bytes, the serial, the WWN and the MBR disk signature
# (bytes 440 to 443). An element that is absent on either side (a VM disk with
# no serial, an all-zero signature) says nothing either way; two disks only
# count as the same when at least one element is present on both sides and
# matches, and none contradicts.
# ────────────────────────────────────────────────────────────────────────────

# disk_size_bytes DISK: the size in bytes. Exit 1, no output, when it can't be read.
disk_size_bytes() {
    local n
    command -v lsblk >/dev/null 2>&1 || return 1
    n=$(lsblk -bdnr -o SIZE -- "${1:-}" 2>/dev/null | head -n 1) || return 1
    n="${n//[[:space:]]/}"
    [[ "$n" =~ ^[0-9]+$ && "$n" -gt 0 ]] || return 1
    printf '%s' "$n"
}

# disk_lsblk_field DISK COLUMN: one lsblk column of the whole disk with
# whitespace and anything outside [A-Za-z0-9._:-] removed (the value ends up in
# a line-oriented file). Empty is a valid answer; exit 1 means lsblk failed.
disk_lsblk_field() {
    local v rc=0
    command -v lsblk >/dev/null 2>&1 || return 1
    if ! v=$(lsblk -dnr -o "${2:-}" -- "${1:-}" 2>/dev/null | head -n 1); then
        # util-linux 2.32 (RHEL 8) has no PTTYPE column. blkid's exit 2 is "no
        # table", and also "no such disk", which lsblk is asked about first.
        [[ "${2:-}" == PTTYPE ]] && command -v blkid >/dev/null 2>&1 \
            && lsblk -dnr -o TYPE -- "${1:-}" >/dev/null 2>&1 || return 1
        v=$(blkid -p -o value -s PTTYPE -- "${1:-}" 2>/dev/null) || rc=$?
        (( rc == 0 || rc == 2 )) || return 1
    fi
    printf '%s' "${v//[^A-Za-z0-9._:-]/}"
}

# disk_mbr_signature DISK: the 4-byte MBR disk signature as eight hex digits.
disk_mbr_signature() {
    local hex
    hex=$(od -An -tx1 -j440 -N4 -- "${1:-}" 2>/dev/null | tr -d ' \n') || return 1
    [[ "$hex" =~ ^[0-9a-f]{8}$ ]] || return 1
    printf '%s' "$hex"
}

# _disk_identity_read DISK: set _DI_SIZE, _DI_SERIAL, _DI_WWN and _DI_SIGNATURE.
# Exit 1 with the reason on stderr when the size or the first sector can't be
# read: a disk that can't be told apart is not recorded as if it could.
_disk_identity_read() {
    local disk="$1"
    _DI_SIZE=$(disk_size_bytes "$disk") || { printf "can't read the size of %s\n" "$disk" >&2; return 1; }
    _DI_SERIAL=$(disk_lsblk_field "$disk" SERIAL) || _DI_SERIAL=""
    _DI_WWN=$(disk_lsblk_field "$disk" WWN) || _DI_WWN=""
    _DI_SIGNATURE=$(disk_mbr_signature "$disk") || { printf "can't read the first sector of %s\n" "$disk" >&2; return 1; }
}

# disk_gpt_guid DISK: the GPT disk identifier, lower case; exit 1 when it can't
# be read. awk reads to the end: one that stops at its line can end sgdisk with
# SIGPIPE while it still writes, and pipefail makes that a failure.
disk_gpt_guid() {
    local g
    g=$(sgdisk -p "${1:-}" 2>/dev/null | awk -F': ' '/^Disk identifier \(GUID\)/ && !n++ { print tolower($2) }') || return 1
    [[ "$g" =~ ^[0-9a-f-]{16,}$ ]] || return 1
    printf '%s' "$g"
}

# disk_identity_json DISK: the identity as one JSON object,
# {"device","size_bytes","serial","wwn","signature"}. Exit 1 when it can't be read.
disk_identity_json() {
    local _DI_SIZE _DI_SERIAL _DI_WWN _DI_SIGNATURE
    _disk_identity_read "${1:-}" || return 1
    printf '{"device":"%s","size_bytes":%s,"serial":"%s","wwn":"%s","signature":"%s"}' \
        "$(json_escape "$1")" "$_DI_SIZE" "$_DI_SERIAL" "$_DI_WWN" "$_DI_SIGNATURE"
}

# disk_identity_write DISK FILE KIND: write the identity as the line-oriented
# sidecar lamboot-migrate keeps ("format 1", "kind K", "disk D", "size_bytes N",
# "serial S", "wwn W", "signature HEX"). Exit 1 when the identity can't be read.
disk_identity_write() {
    local disk="${1:-}" file="${2:-}" kind="${3:-}"
    local _DI_SIZE _DI_SERIAL _DI_WWN _DI_SIGNATURE
    _disk_identity_read "$disk" || return 1
    printf 'format 1\nkind %s\ndisk %s\nsize_bytes %s\nserial %s\nwwn %s\nsignature %s\n' \
        "$kind" "$disk" "$_DI_SIZE" "$_DI_SERIAL" "$_DI_WWN" "$_DI_SIGNATURE" > "$file"
}

# _disk_identity_want RECORD: set _DI_WSIZE, _DI_WSERIAL, _DI_WWWN and
# _DI_WSIG from RECORD, a sidecar written by disk_identity_write or a
# MANIFEST.json with a "disk" element. Exit 1 when it holds no usable size.
_disk_identity_want() {
    local rec="$1" text obj k v
    _DI_WSIZE=""; _DI_WSERIAL=""; _DI_WWWN=""; _DI_WSIG=""
    [[ -f "$rec" && -r "$rec" ]] || return 1
    if [[ "$(head -c 1 -- "$rec" 2>/dev/null)" == "{" ]]; then
        text=$(cat -- "$rec") || return 1
        [[ "$text" =~ \"disk\":[[:space:]]*\{([^\}]*)\} ]] || return 1
        obj="${BASH_REMATCH[1]}"
        [[ "$obj" =~ \"size_bytes\":([0-9]+) ]] && _DI_WSIZE="${BASH_REMATCH[1]}"
        _json_string_field "$obj" serial _DI_WSERIAL
        _json_string_field "$obj" wwn _DI_WWWN
        _json_string_field "$obj" signature _DI_WSIG
    else
        while read -r k v; do
            case "$k" in
                size_bytes) _DI_WSIZE="$v" ;;
                serial)     _DI_WSERIAL="$v" ;;
                wwn)        _DI_WWWN="$v" ;;
                signature)  _DI_WSIG="$v" ;;
            esac
        done < "$rec"
    fi
    [[ "$_DI_WSIZE" =~ ^[0-9]+$ ]]
}

# disk_identity_compare RECORD DISK [GPT_RECORD]: is DISK the disk RECORD was made from?
# Prints the reason on stdout. Exit 0 same disk (the size is equal, at least one
# of serial, WWN and signature is present on both sides and matches, none
# differs); 1 not the same disk; 2 can't be determined (record unreadable or
# without a size, or DISK's size or an element RECORD holds can't be read);
# 3 neutral (nothing but the size could be compared). A caller that is about to
# write to DISK proceeds only on 0. GPT_RECORD is the "guid X" sidecar a
# conversion writes (post-conversion.txt): on a disk that is GPT now it counts as
# an element, and when it matches, a changed MBR signature is not a difference,
# because the conversion may rewrite it.
disk_identity_compare() {
    local rec="${1:-}" disk="${2:-}" gpt_rec="${3:-}" have matches=0 differs=() guid_matched=0 wguid="" k v
    local _DI_WSIZE _DI_WSERIAL _DI_WWWN _DI_WSIG
    if ! _disk_identity_want "$rec"; then
        printf "the identity record %s is missing, unreadable or holds no disk size\n" "$rec"
        return 2
    fi
    if ! have=$(disk_size_bytes "$disk"); then
        printf "can't read the size of %s\n" "$disk"
        return 2
    fi
    if [[ "$have" != "$_DI_WSIZE" ]]; then
        printf '%s is %s bytes but the record was made from a disk of %s bytes\n' "$disk" "$have" "$_DI_WSIZE"
        return 1
    fi
    if [[ -n "$_DI_WSERIAL" ]]; then
        if ! have=$(disk_lsblk_field "$disk" SERIAL); then printf "can't read the serial of %s\n" "$disk"; return 2; fi
        if [[ -z "$have" ]]; then :
        elif [[ "$have" == "$_DI_WSERIAL" ]]; then matches=$((matches + 1))
        else differs+=("serial $have, the record has $_DI_WSERIAL"); fi
    fi
    if [[ -n "$_DI_WWWN" ]]; then
        if ! have=$(disk_lsblk_field "$disk" WWN); then printf "can't read the WWN of %s\n" "$disk"; return 2; fi
        if [[ -z "$have" ]]; then :
        elif [[ "$have" == "$_DI_WWWN" ]]; then matches=$((matches + 1))
        else differs+=("WWN $have, the record has $_DI_WWWN"); fi
    fi
    if [[ -f "$gpt_rec" && "$(disk_lsblk_field "$disk" PTTYPE)" == gpt ]]; then
        while read -r k v; do [[ "$k" == guid ]] && wguid="${v,,}"; done < "$gpt_rec"
        if [[ -n "$wguid" ]]; then
            if ! have=$(disk_gpt_guid "$disk"); then printf "can't read the GPT identifier of %s\n" "$disk"; return 2; fi
            if [[ "$have" == "$wguid" ]]; then matches=$((matches + 1)); guid_matched=1
            else differs+=("GPT identifier $have, the record has $wguid"); fi
        fi
    fi
    if [[ -n "$_DI_WSIG" && "$_DI_WSIG" != "00000000" ]]; then
        if ! have=$(disk_mbr_signature "$disk"); then printf "can't read the first sector of %s\n" "$disk"; return 2; fi
        if [[ "$have" == "00000000" ]]; then :
        elif [[ "$have" == "$_DI_WSIG" ]]; then matches=$((matches + 1))
        elif (( ! guid_matched )); then differs+=("MBR signature $have, the record has $_DI_WSIG"); fi
    fi
    if (( ${#differs[@]} )); then
        printf "%s isn't the disk the record was made from: %s\n" "$disk" "${differs[*]}"
        return 1
    fi
    if (( matches == 0 )); then
        printf 'nothing on %s (serial, WWN or MBR signature) is present on both sides, so it can'\''t be shown to be the same disk\n' "$disk"
        return 3
    fi
    printf '%s matches the record (%d element(s) agree)\n' "$disk" "$matches"
}


detect_distro() {
    if [[ -f /etc/os-release ]]; then
        local id
        # shellcheck disable=SC1091  # dynamic source of well-known file
        id=$(. /etc/os-release && printf '%s' "${ID:-unknown}")
        printf '%s' "$id"
    else
        printf 'unknown'
    fi
}

detect_distro_version() {
    if [[ -f /etc/os-release ]]; then
        local ver
        # shellcheck disable=SC1091
        ver=$(. /etc/os-release && printf '%s' "${VERSION_ID:-unknown}")
        printf '%s' "$ver"
    else
        printf 'unknown'
    fi
}

# esp_find_limine ESP: print Limine's program on ESP or, without one that can be
# told, its configuration file; exit 1 when neither is there. The program has no
# fixed name or folder. The places of limine.conf are the ones Limine reads;
# limine.cfg is what versions before 8 used.
esp_find_limine() {
    local esp="$1" f
    for f in "$esp"/EFI/*/*.[eE][fF][iI]; do
        case "${f##*/}" in [bB][oO][oO][tT]*|[lL][iI][mM][iI][nN][eE]*) ;; *) continue ;; esac
        [[ -f "$f" ]] && grep -aqF 'limine:config:' -- "$f" 2>/dev/null || continue
        printf '%s\n' "$f"
        return 0
    done
    for f in "$esp"/EFI/*/limine.conf "$esp"/{boot/limine,boot,limine,.}/limine.conf "$esp/EFI/limine/limine.cfg"; do
        [[ -f "$f" ]] || continue
        printf '%s\n' "${f/\/.\//\/}"
        return 0
    done
    return 1
}

list_bootloaders() {
    local esp
    esp=$(detect_esp) || return 1

    local found=()

    [[ -f "$esp/EFI/LamBoot/lambootx64.efi" ]] && found+=("lamboot")
    [[ -d "$esp/EFI/systemd" ]] && found+=("systemd-boot")
    [[ -d "$esp/EFI/refind" ]] && found+=("refind")

    for grub_variant in "$esp"/EFI/{grub,GRUB,ubuntu,debian,fedora,redhat,centos,rocky,opensuse,arch,endeavouros,manjaro}; do
        if [[ -d "$grub_variant" ]]; then
            found+=("grub")
            break
        fi
    done

    [[ -f "$esp/EFI/Microsoft/Boot/bootmgfw.efi" ]] && found+=("windows-boot-manager")
    esp_find_limine "$esp" >/dev/null && found+=("limine")

    if [[ ${#found[@]} -eq 0 ]]; then
        printf 'none\n'
    else
        printf '%s\n' "${found[@]}"
    fi
}

# ────────────────────────────────────────────────────────────────────────────
# Backup discipline
# ────────────────────────────────────────────────────────────────────────────

# _lamboot_backup_root: the directory backups live in. An explicit --backup-dir
# (an absolute, existing directory that nobody else can write) wins. Otherwise
# root always uses /var/backups; the LAMBOOT_BACKUP_ROOT override exists for
# non-root test runs and is ignored for root, so an inherited variable cannot
# redirect a root run. Prints nothing and exits 1 for an unusable --backup-dir.
_lamboot_backup_root() {
    if [[ -n "$LAMBOOT_BACKUP_DIR_OPT" ]]; then
        local mode=lenient
        [[ $EUID -eq 0 ]] && mode=strict
        [[ "$LAMBOOT_BACKUP_DIR_OPT" == /* && -d "$LAMBOOT_BACKUP_DIR_OPT" ]] || return 1
        lamboot_path_trusted "$LAMBOOT_BACKUP_DIR_OPT" "$mode" || return 1
        printf '%s' "${LAMBOOT_BACKUP_DIR_OPT%/}"
    elif [[ $EUID -eq 0 ]]; then
        printf '/var/backups'
    else
        printf '%s' "${LAMBOOT_BACKUP_ROOT:-/var/backups}"
    fi
}

# backup_root_dir: print the directory run directories (lamboot-TOOL-RUNID) live
# in: --backup-dir when one was given, else /var/backups (LAMBOOT_BACKUP_ROOT
# for a non-root run). Does not create it. Exit 1, no output, for an unusable
# --backup-dir.
backup_root_dir() {
    _lamboot_backup_root
}

# backup_store_dir: print the directory label snapshots live in:
# <backup root>/lamboot (/var/backups/lamboot), or the --backup-dir itself.
# Does not create it. Exit 1 for an unusable --backup-dir.
backup_store_dir() {
    local root
    root=$(_lamboot_backup_root) || return 1
    if [[ -n "$LAMBOOT_BACKUP_DIR_OPT" ]]; then
        printf '%s' "$root"
    else
        printf '%s/lamboot' "$root"
    fi
}

# backup_arg_is_path ARG: exit 0 when a command-line argument names a file
# (it holds a slash or ends in .json), 1 when it is a label.
backup_arg_is_path() {
    [[ -n "${1:-}" && ( "$1" == */* || "$1" == *.json ) ]]
}

# backup_label_path LABEL: print <store>/<label>.json. A label starts with a
# letter or digit, then letters, digits, "." "_" "-", up to 100 characters;
# anything else (a slash, "..", a leading dot, a .json suffix) is exit 1 with
# no output, so a label can't name a file outside the store.
backup_label_path() {
    local label="${1:-}" store
    [[ "$label" =~ ^[A-Za-z0-9][A-Za-z0-9._-]{0,99}$ ]] || return 1
    [[ "$label" == *.json || "$label" == *..* ]] && return 1
    store=$(backup_store_dir) || return 1
    printf '%s/%s.json' "$store" "$label"
}

# backup_label_path_new LABEL: like backup_label_path for a snapshot about to
# be written. Exit 4 (EXIT_UNSAFE) when the label already exists: a snapshot is
# never silently overwritten.
backup_label_path_new() {
    local path
    path=$(backup_label_path "${1:-}") || return 1
    if [[ -e "$path" || -L "$path" ]]; then
        printf 'error: a backup labeled %s already exists: %s\n' "$(terminal_safe "$1")" "$(terminal_safe "$path")" >&2
        return "$EXIT_UNSAFE"
    fi
    printf '%s' "$path"
}

# validate_run_id ID: exit 0 only for the shape generate_run_id makes
# (UTC time with dashes, then 6 lowercase hex digits). Anything else, including
# an empty value, a path or a trailing newline, exits 1. Use it before an id
# from a command line or a file becomes part of a path.
validate_run_id() {
    [[ "${1:-}" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}-[0-9]{2}-[0-9]{2}-[0-9a-f]{6}$ ]]
}

# backup_dir_validate DIR: exit 0 only when DIR is a real directory (not a
# symlink) directly under the backup root, named lamboot-<tool>-<run id>, owned
# by the invoking user, with no group or other permissions. Use it before a
# restore or rollback reads or writes from a backup directory a person named.
backup_dir_validate() {
    local dir="${1:-}" root st mode
    [[ -n "$dir" ]] || return 1
    root=$(_lamboot_backup_root)
    [[ ! -L "$dir" && -d "$dir" ]] || return 1
    [[ "$(dirname -- "$dir")" == "$root" ]] || return 1
    [[ "$(basename -- "$dir")" =~ ^lamboot-[a-z0-9][a-z0-9-]*-[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}-[0-9]{2}-[0-9]{2}-[0-9a-f]{6}$ ]] || return 1
    st=$(stat -c '%u %a' -- "$dir" 2>/dev/null) || return 1
    [[ "${st% *}" == "$EUID" ]] || return 1
    mode=$(( 8#${st#* } ))
    (( (mode & 63) == 0 ))
}

# lamboot_command_line: the tool's own command line as captured when the
# library loaded, with the value after a secret-looking flag (pass, secret,
# token, key-password) replaced by ***.
lamboot_command_line() {
    local out="${0##*/}" w redact=0
    for w in "${LAMBOOT_ARGV[@]}"; do
        if (( redact )); then out+=" ***"; redact=0; continue; fi
        case "$w" in
            --*pass*=*|--*secret*=*|--*token*=*) out+=" ${w%%=*}=***" ;;
            --*pass*|--*secret*|--*token*) out+=" $w"; redact=1 ;;
            *) out+=" $w" ;;
        esac
    done
    printf '%s' "$out"
}

# _redact_url_into VAR TEXT: VAR gets TEXT with the secrets of a URL replaced
# by ***: the whole value for a Slack or Discord webhook (the path is the
# secret), else the userinfo and the value of every query parameter.
_redact_url_into() {
    local __var="$1" t="$2" scheme rest auth tail frag="" path q part parts joined="" sep=""
    case "$t" in
        *hooks.slack.com/services/*|*discord.com/api/webhooks/*|*discordapp.com/api/webhooks/*)
            printf -v "$__var" '%s' '***'; return 0 ;;
    esac
    if [[ "$t" != *://* ]]; then
        printf -v "$__var" '%s' "$t"; return 0
    fi
    scheme="${t%%://*}://"
    rest="${t#*://}"
    auth="${rest%%[/?#]*}"
    tail="${rest:${#auth}}"
    [[ "$auth" == *@* ]] && auth="***@${auth##*@}"
    if [[ "$tail" == *'#'* ]]; then
        frag="#${tail#*#}"
        tail="${tail%%#*}"
    fi
    if [[ "$tail" == *'?'* ]]; then
        path="${tail%%\?*}"
        q="${tail#*\?}"
        IFS='&' read -r -a parts <<< "$q"
        for part in ${parts[@]+"${parts[@]}"}; do
            if [[ "$part" == *=* ]]; then part="${part%%=*}=***"; fi
            joined+="$sep$part"
            sep='&'
        done
        tail="$path?$joined"
    fi
    printf -v "$__var" '%s' "$scheme$auth$tail$frag"
}

# _redact_secret_into VAR TEXT: VAR gets TEXT when it only names where a secret
# comes from (env:NAME, file:PATH, fd:N, prompt), else ***.
_redact_secret_into() {
    local __var="$1" t="$2"
    case "$t" in
        env:*|file:*|fd:*|prompt) printf -v "$__var" '%s' "$t" ;;
        *) printf -v "$__var" '%s' '***' ;;
    esac
}

# redact_argv_line WORD...: print the words as the "command" a record shows:
# joined by single spaces, a word that a shell would split quoted in single
# quotes, and every secret replaced by ***: the value of --passphrase,
# --password, --token, --secret and any option ending in one of those (both
# "--opt value" and "--opt=value"; env:, file:, fd: and prompt sources stay),
# the userinfo and query values of a URL, and a whole Slack or Discord webhook.
# After a bare "--" only URLs are redacted. A record for reading, never for
# eval. Exit 0.
redact_argv_line() {
    local out="" w shown name lower want_secret=0 after_dd=0 sep=""
    local secret_re='^--([a-z0-9-]+-)?(passphrase|password|token|secret)$'
    for w in "$@"; do
        shown="$w"
        if (( want_secret )); then
            want_secret=0
            _redact_secret_into shown "$w"
        elif (( after_dd )); then
            _redact_url_into shown "$w"
        elif [[ "$w" == "--" ]]; then
            after_dd=1
        elif [[ "$w" == --* ]]; then
            name="${w%%=*}"
            lower="${name,,}"
            if [[ "$lower" =~ $secret_re ]]; then
                if [[ "$w" == *=* ]]; then
                    _redact_secret_into shown "${w#*=}"
                    shown="$name=$shown"
                else
                    want_secret=1
                fi
            elif [[ "$w" == *=* ]]; then
                _redact_url_into shown "${w#*=}"
                shown="$name=$shown"
            fi
        else
            _redact_url_into shown "$w"
        fi
        if [[ -z "$shown" || "$shown" == *[[:space:]\'\"\\\$\`\;\&\|\<\>\(\)\{\}]* \
              || "$shown" == \#* || "$shown" == *[[:cntrl:]]* ]]; then
            shown="'${shown//\'/\'\\\'\'}'"
        fi
        out+="$sep$shown"
        sep=" "
    done
    printf '%s' "$out"
}

# lamboot_command_record: the running tool's own command line for a record
# (the envelope "command" field, the backup manifest): its name and the
# arguments it was started with, through redact_argv_line.
lamboot_command_record() {
    redact_argv_line "${0##*/}" ${LAMBOOT_ARGV[@]+"${LAMBOOT_ARGV[@]}"}
}

# What the manifest says about the backup beyond its files: a kind word
# (to-uefi) and the identity of the disk it was made from, set by
# _backup_dir_make so every later rewrite of the manifest keeps them.
_LAMBOOT_BACKUP_KIND=""
_LAMBOOT_BACKUP_DISK_JSON=""
# The tool name the run directory was made for. Every later rewrite of the
# manifest keeps it, whatever tool name a joining call passes.
_LAMBOOT_BACKUP_TOOL=""

# _backup_manifest_write DIR TOOL [FILES_JSON ABSENT_JSON]: write DIR's
# MANIFEST.json (through a temporary file, so it is never half written). The
# command is the redacted real command line.
_backup_manifest_write() {
    local dir="$1" tool="${_LAMBOOT_BACKUP_TOOL:-$2}" files="${3:-}" absent="${4:-}" tmp
    tmp="$dir/MANIFEST.json.new"
    {
        printf '{\n  "schema_version": "%s",\n  "tool": "%s",\n  "tool_version": "%s",\n  "toolkit_version": "%s",\n  "run_id": "%s",\n  "timestamp": "%s",\n  "host": "%s",\n  "command": "%s"' \
            "$(json_escape "$LAMBOOT_TOOLKIT_SCHEMA_VERSION")" "$(json_escape "$tool")" \
            "$(json_escape "$LAMBOOT_TOOL_VERSION")" "$(json_escape "$LAMBOOT_TOOLKIT_VERSION")" \
            "$(json_escape "$LAMBOOT_RUN_ID")" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
            "$(json_escape "$(lamboot_hostname)")" "$(json_escape "$(lamboot_command_record)")"
        if [[ -n "$_LAMBOOT_BACKUP_KIND" ]]; then
            printf ',\n  "kind": "%s"' "$(json_escape "$_LAMBOOT_BACKUP_KIND")"
        fi
        if [[ -n "$_LAMBOOT_BACKUP_DISK_JSON" ]]; then
            printf ',\n  "disk": %s' "$_LAMBOOT_BACKUP_DISK_JSON"
        fi
        if [[ -n "$files" || -n "$absent" ]]; then
            printf ',\n  "files": [%s],\n  "absent": [%s]' "$files" "$absent"
        fi
        printf '\n}\n'
    } > "$tmp" && mv -f -- "$tmp" "$dir/MANIFEST.json"
}

# _backup_dir_make TOOL [KIND [DISK]]: create (0700 from the first instant) this
# run's backup directory <root>/lamboot-TOOL-RUNID with its MANIFEST.json, in
# the calling shell. KIND (a word like to-uefi) and DISK (a device or image whose
# identity is recorded) go into the manifest as "kind" and "disk". Sets
# _LAMBOOT_BACKUP_MADE and LAMBOOT_JSON_BACKUP_DIR. Returns 1 with the reason in
# _LAMBOOT_BACKUP_ERR instead of dying. Under --dry-run it only names the path.
_LAMBOOT_BACKUP_MADE=""
_LAMBOOT_BACKUP_ERR=""
_backup_dir_make() {
    local tool="$1" kind="${2:-}" disk="${3:-}" root dir
    if [[ ! "$tool" =~ ^[a-z0-9][a-z0-9-]*$ ]]; then
        _LAMBOOT_BACKUP_ERR="backup_dir_new: bad tool name '$tool'"; return 1
    fi
    if [[ "$tool" == lamboot-* ]]; then
        _LAMBOOT_BACKUP_ERR="backup_dir_new: bad tool name '$tool' (the directory name already starts with lamboot-; give '${tool#lamboot-}')"; return 1
    fi
    if [[ -n "$kind" && ! "$kind" =~ ^[a-z0-9][a-z0-9-]*$ ]]; then
        _LAMBOOT_BACKUP_ERR="backup_dir_new: bad kind '$kind'"; return 1
    fi
    [[ -n "$LAMBOOT_RUN_ID" ]] || generate_run_id
    if ! validate_run_id "$LAMBOOT_RUN_ID"; then
        _LAMBOOT_BACKUP_ERR="backup_dir_new: refusing run id '$LAMBOOT_RUN_ID'"; return 1
    fi
    if ! root=$(_lamboot_backup_root); then
        _LAMBOOT_BACKUP_ERR="the --backup-dir '$LAMBOOT_BACKUP_DIR_OPT' is not an absolute path to an existing directory that only its owner can write"
        return 1
    fi
    dir="$root/lamboot-${tool}-${LAMBOOT_RUN_ID}"

    if [[ $LAMBOOT_DRY_RUN -eq 1 ]]; then
        printf 'DRY-RUN: would create backup dir: %s\n' "$dir" >&2
        LAMBOOT_JSON_BACKUP_DIR="$dir"
        _LAMBOOT_BACKUP_MADE="$dir"
        return 0
    fi

    if ! mkdir -p -- "$root"; then
        _LAMBOOT_BACKUP_ERR="failed to create backup root: $root"; return 1
    fi
    if [[ ! -d "$dir" ]] && ! mkdir -m 0700 -- "$dir"; then
        _LAMBOOT_BACKUP_ERR="failed to create backup dir: $dir"; return 1
    fi
    if ! backup_dir_validate "$dir"; then
        _LAMBOOT_BACKUP_ERR="backup dir $dir exists but is not a private directory owned by this user"; return 1
    fi
    _LAMBOOT_BACKUP_TOOL="$tool"
    if [[ -n "$kind" ]]; then _LAMBOOT_BACKUP_KIND="$kind"; fi
    if [[ -n "$disk" ]]; then
        if ! _LAMBOOT_BACKUP_DISK_JSON=$(disk_identity_json "$disk" 2>/dev/null); then
            _LAMBOOT_BACKUP_ERR="can't read the identity of $disk (its size and first sector), so the backup couldn't be tied to it"
            rmdir -- "$dir" 2>/dev/null
            return 1
        fi
    fi
    if ! _backup_manifest_write "$dir" "$tool"; then
        _LAMBOOT_BACKUP_ERR="failed to write $dir/MANIFEST.json"; return 1
    fi
    LAMBOOT_JSON_BACKUP_DIR="$dir"
    _LAMBOOT_BACKUP_MADE="$dir"
}

# backup_dir_new TOOL [KIND [DISK]]: create (0700 from the first instant) and
# print this run's backup directory <root>/lamboot-TOOL-RUNID with a
# MANIFEST.json. Dies when TOOL or the run id has an unexpected shape or the
# directory exists with the wrong owner or mode. KIND and DISK add a "kind" and
# the disk's identity ("disk": device, size_bytes, serial, wwn, signature) to
# the manifest, for disk_identity_compare before a restore; a DISK whose
# identity can't be read dies. Under --dry-run it only prints the path. In a
# command substitution it can't set LAMBOOT_JSON_BACKUP_DIR for the caller;
# backup_before_mutation does.
backup_dir_new() {
    _backup_dir_make "$1" "${2:-}" "${3:-}" || die "$_LAMBOOT_BACKUP_ERR"
    printf '%s' "$_LAMBOOT_BACKUP_MADE"
}

# checksums_match DIR [LIST]: every file named in DIR/LIST (SHA256SUMS) has its
# SHA-256. A line whose name holds a backslash or a newline is written escaped,
# with a leading backslash. The sha256sum of uutils (Ubuntu 26.04) writes such
# lines and then calls them improperly formatted, so they are checked here.
checksums_match() (
    cd -- "$1" 2>/dev/null || exit 1
    list="${2:-SHA256SUMS}"
    if ! grep -q '^\\' -- "$list" 2>/dev/null; then
        sha256sum --check --strict --quiet -- "$list" >/dev/null 2>&1
        exit
    fi
    if grep -qv '^\\' -- "$list"; then
        grep -v '^\\' -- "$list" | sha256sum --check --strict --quiet >/dev/null 2>&1 || exit 1
    fi
    while IFS= read -r line; do
        [[ "$line" =~ ^\\([0-9a-f]{64})\ [\ *](([^\\]|\\[\\nr])+)$ ]] || exit 1
        want="${BASH_REMATCH[1]}"
        printf -v name '%b' "${BASH_REMATCH[2]}"
        [[ -f "$name" ]] || exit 1
        have=$(sha256sum < "$name" 2>/dev/null) || exit 1
        [[ "${have%% *}" == "$want" ]] || exit 1
    done < <(grep '^\\' -- "$list")
)

# backup_dir_verify DIR: exit 0 only for a valid backup directory that holds
# SUCCESS.flag, a MANIFEST.json, and whose SHA256SUMS list (when it has one)
# matches every stored file byte for byte.
backup_dir_verify() {
    local dir="${1:-}"
    backup_dir_validate "$dir" || return 1
    [[ -f "$dir/SUCCESS.flag" && -f "$dir/MANIFEST.json" ]] || return 1
    if [[ -f "$dir/SHA256SUMS" ]]; then
        checksums_match "$dir" || return 1
    fi
    return 0
}

_LAMBOOT_BACKUP_FILES=""
_LAMBOOT_BACKUP_ABSENT=""
# Newline-separated paths already saved in this run: a path asked for again
# keeps its first copy, because the backup is of the state before the first change.
_LAMBOOT_BACKUP_SEEN=""

# _backup_sums_line DIGEST NAME: one line of SHA256SUMS. A name holding a
# newline or a backslash is written the way sha256sum itself writes it (a
# leading backslash, then the name with \\ and \n escaped), which
# checksums_match and GNU's `sha256sum --check` read back.
_backup_sums_line() {
    local digest="$1" name="$2"
    if [[ "$name" == *$'\n'* || "$name" == *\\* ]]; then
        name="${name//\\/\\\\}"
        name="${name//$'\n'/\\n}"
        printf '\\%s  %s' "$digest" "$name"
    else
        printf '%s  %s' "$digest" "$name"
    fi
}

# _backup_fail DIR_CREATED_NOW MESSAGE: remove a backup directory this call
# made and refuse the run with exit 4.
_backup_fail() {
    local created="$1" msg="$2"
    if [[ "$created" == "1" && -n "$_LAMBOOT_BACKUP_MADE" ]] && backup_dir_validate "$_LAMBOOT_BACKUP_MADE"; then
        # A copied read-only directory would stop its own removal.
        chmod -R u+rwX -- "$_LAMBOOT_BACKUP_MADE" 2>/dev/null || true
        rm -rf --one-file-system -- "$_LAMBOOT_BACKUP_MADE"
        LAMBOOT_JSON_BACKUP_DIR=""
        LAMBOOT_BACKUP_REF=""
    fi
    die_unsafe "no backup was made, so nothing was changed: $msg"
}

# backup_before_mutation TOOL [--nvram] [--kind KIND] [--disk DISK] [--device DEV] PATH...: the one call a mutating tool
# makes before its first change, after require_root and acquire_run_lock.
# Creates this run's directory (backup_dir_new's, honoring --backup-dir), copies
# each PATH (a file, a directory tree or a symlink; absolute) to files/<path>,
# lists their SHA-256 sums in SHA256SUMS, re-reads and compares every copy with
# its source, rewrites MANIFEST.json with the real (redacted) command, the
# files and the paths that don't exist yet, and only then writes SUCCESS.flag.
# --nvram also stores `efibootmgr -v` as nvram-efibootmgr.txt. --kind and
# --disk put a kind word and a disk identity in the manifest (backup_dir_new).
# --device DEV saves a block device of up to 64 MiB (a VM's variable store on a
# zvol) as an image, under its real name, in files/.
#
# It sets LAMBOOT_BACKUP_REF and LAMBOOT_JSON_BACKUP_DIR to the directory, for
# every actions_taken[].backup_ref and the envelope backup_dir; call it in the
# tool's own shell, not in a command substitution (refused, exit 1). It never
# returns an error: when the backup can't be written and verified it removes the
# half-made directory and exits 4 (EXIT_UNSAFE), so the change never starts.
# Under --dry-run it prints what it would save and creates nothing. A second
# call in the same run, with any tool name, adds to the same directory (and
# keeps the first call's tool name in the manifest).
#
# Calling pattern: backup_before_mutation (like make_temp_file) must run in the
# tool's main shell, not in $( ) or a pipeline, because it sets the variables the
# caller reads afterwards. A caller that wants the directory reads
# LAMBOOT_BACKUP_REF after the call, never from command substitution.
backup_before_mutation() {
    local tool="${1:-}"
    shift || die_usage "backup_before_mutation needs a tool name"
    [[ "$BASHPID" == "$$" ]] || die "backup_before_mutation: don't call it inside a command substitution (the backup path would be lost)"
    local want_nvram=0 paths=() a kind="" disk=""
    local -A is_device=()
    while [[ $# -gt 0 ]]; do
        a="$1"
        case "$a" in
            --nvram) want_nvram=1 ;;
            --kind)  need_value "$@"; kind="$2"; shift ;;
            --disk)  need_value "$@"; disk="$2"; shift ;;
            --device)
                need_value "$@"
                [[ "$2" == /* ]] || die_usage "backup_before_mutation: '$2' is not an absolute path"
                # A block device is saved as an image under its real name, the
                # name varstore_modify looks it up by.
                a=$(realpath -e -- "$2" 2>/dev/null) || a="$2"
                is_device["$a"]=1
                paths+=("$a")
                shift ;;
            *)       paths+=("$a") ;;
        esac
        shift
    done
    for a in ${paths[@]+"${paths[@]}"}; do
        [[ "$a" == /* ]] || die_usage "backup_before_mutation: '$a' is not an absolute path"
    done

    local first=0
    [[ -z "$LAMBOOT_BACKUP_REF" ]] && first=1
    if (( ! first )) && [[ $LAMBOOT_DRY_RUN -ne 1 ]] && backup_dir_validate "$LAMBOOT_BACKUP_REF"; then
        # One directory per run: a second call, with this tool's name or another
        # one's, adds to the directory the first call made (or backup_adopt took).
        if [[ ! "$tool" =~ ^[a-z0-9][a-z0-9-]*$ || "$tool" == lamboot-* ]]; then
            die_usage "backup_dir_new: bad tool name '$tool'"
        fi
        _LAMBOOT_BACKUP_MADE="$LAMBOOT_BACKUP_REF"
        [[ -z "$_LAMBOOT_BACKUP_KIND" && -n "$kind" ]] && _LAMBOOT_BACKUP_KIND="$kind"
        if [[ -z "$_LAMBOOT_BACKUP_DISK_JSON" && -n "$disk" ]]; then
            _LAMBOOT_BACKUP_DISK_JSON=$(disk_identity_json "$disk" 2>/dev/null) \
                || _backup_fail 0 "can't read the identity of $disk, so the backup couldn't be tied to it"
        fi
    else
        _backup_dir_make "$tool" "$kind" "$disk" || { [[ "$_LAMBOOT_BACKUP_ERR" == *"bad tool name"* || "$_LAMBOOT_BACKUP_ERR" == *"bad kind"* ]] && die_usage "$_LAMBOOT_BACKUP_ERR"; _backup_fail 0 "$_LAMBOOT_BACKUP_ERR"; }
    fi
    local dir="$_LAMBOOT_BACKUP_MADE"

    if [[ $LAMBOOT_DRY_RUN -eq 1 ]]; then
        for a in ${paths[@]+"${paths[@]}"}; do
            printf 'DRY-RUN: would back up %s -> %s/files%s\n' "$a" "$dir" "$a" >&2
        done
        (( want_nvram )) && printf 'DRY-RUN: would store the NVRAM listing in %s/nvram-efibootmgr.txt\n' "$dir" >&2
        LAMBOOT_BACKUP_REF="$dir"
        return 0
    fi

    local p src_sum copy_sum f rel i
    local -a parents=()
    local sums="" files_json="$_LAMBOOT_BACKUP_FILES" absent_json="$_LAMBOOT_BACKUP_ABSENT"
    [[ -f "$dir/SHA256SUMS" ]] && sums=$(cat "$dir/SHA256SUMS")
    [[ -d "$dir/files" ]] || mkdir -m 0700 -- "$dir/files" || _backup_fail "$first" "can't create $dir/files"
    for p in ${paths[@]+"${paths[@]}"}; do
        [[ $'\n'"$_LAMBOOT_BACKUP_SEEN"$'\n' == *$'\n'"$p"$'\n'* ]] && continue
        _LAMBOOT_BACKUP_SEEN+="${_LAMBOOT_BACKUP_SEEN:+$'\n'}$p"
        if [[ ! -e "$p" && ! -L "$p" ]]; then
            absent_json+="${absent_json:+,}\"$(json_escape "$p")\""
            continue
        fi
        if [[ ! -f "$p" && ! -d "$p" && ! -L "$p" && -z "${is_device[$p]:-}" ]]; then
            _backup_fail "$first" "$(terminal_safe "$p") is not a file, directory or symlink"
        fi
        # The directories above p are made here, writable, and given their
        # source modes at the end: cp -a --parents would copy a read-only
        # parent's mode first and then fail to put the next file into it.
        local anc="${p%/*}"
        local -a chain=()
        while [[ -n "$anc" && ! -d "$dir/files$anc" ]]; do
            chain+=("$anc")
            anc="${anc%/*}"
        done
        for (( i=${#chain[@]}-1; i>=0; i-- )); do
            mkdir -m 0700 -- "$dir/files${chain[$i]}" 2>/dev/null \
                || _backup_fail "$first" "can't create the directory for $(terminal_safe "$p") in $dir"
            parents+=("${chain[$i]}")
        done
        if [[ -n "${is_device[$p]:-}" ]]; then
            _lamboot_is_block "$p" || _backup_fail "$first" "$(terminal_safe "$p") is not a block device"
            local dev_size
            dev_size=$(_lamboot_device_size "$p") || _backup_fail "$first" "can't read the size of $(terminal_safe "$p")"
            (( dev_size > 0 && dev_size <= 67108864 )) \
                || _backup_fail "$first" "$(terminal_safe "$p") is $dev_size bytes; only a device of up to 64 MiB (a variable store) is saved as an image"
            dd if="$p" of="$dir/files$p" bs=1M iflag=fullblock status=none 2>/dev/null \
                || _backup_fail "$first" "can't read $(terminal_safe "$p") into $dir"
            src_sum=$(sha256sum < "$p") || _backup_fail "$first" "can't read $(terminal_safe "$p")"
            copy_sum=$(sha256sum < "$dir/files$p") || _backup_fail "$first" "can't re-read the copy of $(terminal_safe "$p")"
            [[ "${src_sum%% *}" == "${copy_sum%% *}" ]] \
                || _backup_fail "$first" "verification failed for $(terminal_safe "$p"): the copy differs from the source"
            sums+="${sums:+$'\n'}$(_backup_sums_line "${copy_sum%% *}" "files$p")"
            files_json+="${files_json:+,}{\"path\":\"$(json_escape "$p")\",\"stored\":\"$(json_escape "files$p")\",\"sha256\":\"${copy_sum%% *}\"}"
            continue
        fi
        cp -a --parents -- "$p" "$dir/files/" 2>/dev/null \
            || _backup_fail "$first" "can't copy $(terminal_safe "$p") into $dir"
        while IFS= read -r -d '' f; do
            # No restore step can read a name with a newline back line by line,
            # and an ESP's FAT can't hold one: refuse it and say which file.
            [[ "$f" == *$'\n'* ]] && _backup_fail "$first" "the name of $(terminal_safe "$f") holds a newline, which a backup can't keep safely"
            src_sum=$(sha256sum -- "$f" 2>/dev/null) || _backup_fail "$first" "can't read $(terminal_safe "$f")"
            # sha256sum puts a backslash in front of the sum for a name with a
            # newline or a backslash; it isn't part of the sum.
            src_sum="${src_sum%% *}"; src_sum="${src_sum#\\}"
            rel="files$f"
            copy_sum=$(sha256sum -- "$dir/$rel" 2>/dev/null) || _backup_fail "$first" "can't re-read the copy of $(terminal_safe "$f")"
            copy_sum="${copy_sum%% *}"; copy_sum="${copy_sum#\\}"
            [[ "$src_sum" == "$copy_sum" ]] || _backup_fail "$first" "verification failed for $(terminal_safe "$f"): the copy differs from the source"
            sums+="${sums:+$'\n'}$(_backup_sums_line "$copy_sum" "$rel")"
            files_json+="${files_json:+,}{\"path\":\"$(json_escape "$f")\",\"stored\":\"$(json_escape "$rel")\",\"sha256\":\"$copy_sum\"}"
        done < <(find "$p" -type f -print0 2>/dev/null)
    done

    for (( i=${#parents[@]}-1; i>=0; i-- )); do
        chmod --reference="${parents[$i]}" -- "$dir/files${parents[$i]}" 2>/dev/null || true
    done

    if (( want_nvram )); then
        command -v efibootmgr >/dev/null 2>&1 || _backup_fail "$first" "efibootmgr is needed to save the NVRAM listing and isn't installed"
        efibootmgr -v > "$dir/nvram-efibootmgr.txt" 2>/dev/null || _backup_fail "$first" "efibootmgr -v failed"
        copy_sum=$(sha256sum -- "$dir/nvram-efibootmgr.txt") || _backup_fail "$first" "can't read the NVRAM listing"
        sums+="${sums:+$'\n'}${copy_sum%% *}  nvram-efibootmgr.txt"
    fi

    [[ -z "$sums" ]] || printf '%s\n' "$sums" > "$dir/SHA256SUMS" || _backup_fail "$first" "can't write $dir/SHA256SUMS"
    _backup_manifest_write "$dir" "$tool" "$files_json" "$absent_json" || _backup_fail "$first" "can't write $dir/MANIFEST.json"
    rm -f -- "$dir/SUCCESS.flag"
    : > "$dir/SUCCESS.flag" || _backup_fail "$first" "can't write $dir/SUCCESS.flag"
    backup_dir_verify "$dir" || _backup_fail "$first" "the finished backup in $dir does not verify"
    _LAMBOOT_BACKUP_FILES="$files_json"
    _LAMBOOT_BACKUP_ABSENT="$absent_json"
    LAMBOOT_BACKUP_REF="$dir"
    LAMBOOT_JSON_BACKUP_DIR="$dir"
    info "backup of $(( ${#paths[@]} )) path(s) saved in $(terminal_safe "$dir")"
}

# backup_adopt DIR: make DIR (a run directory backup_dir_new made, even inside a
# command substitution that couldn't tell this shell) the one backup_before_mutation
# adds to for the rest of the run. Its tool name, kind, disk identity and file
# list are read back from its MANIFEST.json, so a later call keeps them. Sets
# LAMBOOT_BACKUP_REF and LAMBOOT_JSON_BACKUP_DIR. Exit 1, nothing changed, when
# DIR isn't a valid backup directory (backup_dir_validate) with a manifest.
backup_adopt() {
    local dir="${1:-}" text files absent rest p re
    [[ -n "$dir" ]] && backup_dir_validate "$dir" && [[ -f "$dir/MANIFEST.json" && ! -L "$dir/MANIFEST.json" ]] || return 1
    text=$(cat -- "$dir/MANIFEST.json") || return 1
    _LAMBOOT_BACKUP_TOOL=""; _LAMBOOT_BACKUP_KIND=""; _LAMBOOT_BACKUP_DISK_JSON=""
    _LAMBOOT_BACKUP_FILES=""; _LAMBOOT_BACKUP_ABSENT=""; _LAMBOOT_BACKUP_SEEN=""
    [[ "$text" =~ \"tool\":\ \"([a-z0-9-]+)\" ]] && _LAMBOOT_BACKUP_TOOL="${BASH_REMATCH[1]}"
    [[ "$text" =~ \"kind\":\ \"([a-z0-9-]+)\" ]] && _LAMBOOT_BACKUP_KIND="${BASH_REMATCH[1]}"
    [[ "$text" =~ \"disk\":\ (\{[^\}]*\}) ]] && _LAMBOOT_BACKUP_DISK_JSON="${BASH_REMATCH[1]}"
    re=$'"files": \\[(.*)\\],\n  "absent": \\[(.*)\\]\n\\}'
    if [[ "$text" =~ $re ]]; then
        files="${BASH_REMATCH[1]}"; absent="${BASH_REMATCH[2]}"
        _LAMBOOT_BACKUP_FILES="$files"; _LAMBOOT_BACKUP_ABSENT="$absent"
        re='"path":"(([^"\\]|\\.)*)"'
        rest="$files"
        while [[ "$rest" =~ $re ]]; do
            _json_unescape_into p "${BASH_REMATCH[1]}"
            _LAMBOOT_BACKUP_SEEN+="${_LAMBOOT_BACKUP_SEEN:+$'\n'}$p"
            rest="${rest#*"${BASH_REMATCH[0]}"}"
        done
    fi
    _LAMBOOT_BACKUP_MADE="$dir"
    LAMBOOT_BACKUP_REF="$dir"
    LAMBOOT_JSON_BACKUP_DIR="$dir"
}

backup_file_to() {
    local backup_dir="$1"
    local source_file="$2"
    local dest_name="${3:-$(basename "$source_file")}"

    if [[ ! -e "$source_file" ]]; then
        verbose "backup skipped (source not present): $source_file"
        return 0
    fi

    if [[ $LAMBOOT_DRY_RUN -eq 1 ]]; then
        printf 'DRY-RUN: would backup %s → %s/%s\n' "$source_file" "$backup_dir" "$dest_name" >&2
        return 0
    fi

    cp -a "$source_file" "$backup_dir/$dest_name" || die "backup failed: $source_file"
    verbose "backed up: $source_file → $backup_dir/$dest_name"
}

backup_success() {
    local backup_dir="$1"
    if [[ $LAMBOOT_DRY_RUN -eq 1 ]]; then
        printf 'DRY-RUN: would write success flag: %s/SUCCESS.flag\n' "$backup_dir" >&2
        return 0
    fi
    : > "$backup_dir/SUCCESS.flag"
}

# backup_latest TOOL: print the newest valid backup directory of TOOL, or exit
# 1 with no output. Candidates that fail backup_dir_validate are skipped, and so
# is another tool whose name starts with TOOL- (repair-rollback for repair).
backup_latest() {
    local tool="$1" root cand
    root=$(_lamboot_backup_root)
    # shellcheck disable=SC2012  # ls + sort is intentional here; stat ordering differs across systems
    while IFS= read -r cand; do
        [[ -n "$cand" ]] || continue
        validate_run_id "${cand##*/lamboot-"$tool"-}" || continue
        if backup_dir_validate "$cand"; then
            printf '%s' "$cand"
            return 0
        fi
    done < <(ls -dt "$root"/lamboot-"$tool"-* 2>/dev/null)
    return 1
}

# ────────────────────────────────────────────────────────────────────────────
# File helpers
# ────────────────────────────────────────────────────────────────────────────

# replace_file_atomically SOURCE DEST: copy SOURCE to a temporary file in DEST's
# own directory, give it DEST's mode and owner, sync, then rename it over DEST. A
# kill at any point leaves the old DEST or the new one, never a truncated one,
# and a rename inside one filesystem keeps DEST's label. DEST that is a symlink
# is replaced by the file, not written through. Exit 1, DEST untouched, on any
# failure.
replace_file_atomically() {
    local src="${1:-}" dest="${2:-}" tmp
    [[ -n "$src" && -n "$dest" ]] || return 1
    # noclobber opens with O_EXCL: an existing name (or a planted symlink) fails.
    tmp="${dest}.lamboot-new.$$.$RANDOM"
    ( umask 077; set -C; : > "$tmp" ) 2>/dev/null || return 1
    if ! { cat -- "$src" > "$tmp" \
            && { [[ ! -e "$dest" ]] || chmod --reference="$dest" -- "$tmp"; } \
            && { [[ ! -e "$dest" ]] || chown --reference="$dest" -- "$tmp"; } \
            && sync -- "$tmp" 2>/dev/null; }; then
        rm -f -- "$tmp"
        return 1
    fi
    mv -f -- "$tmp" "$dest" || { rm -f -- "$tmp"; return 1; }
}

# is_pe32plus FILE: exit 0 for a PE32+ image (MZ, the PE signature the DOS
# header points to, optional-header magic 0x20b), else 1. Read with od, so a
# missing `file` command can't turn into "not a UEFI binary".
is_pe32plus() {
    local f="${1:-}" lfa
    [[ -f "$f" && -r "$f" ]] || return 1
    [[ "$(od -An -tx1 -N2 -- "$f" 2>/dev/null | tr -d ' \n')" == "4d5a" ]] || return 1
    lfa=$(od -An -tu4 --endian=little -j60 -N4 -- "$f" 2>/dev/null | tr -d ' \n')
    [[ "$lfa" =~ ^[0-9]+$ && "$lfa" -gt 0 && "$lfa" -lt 1048576 ]] || return 1
    [[ "$(od -An -tx1 -j"$lfa" -N4 -- "$f" 2>/dev/null | tr -d ' \n')" == "50450000" ]] || return 1
    [[ "$(od -An -tx1 -j"$((lfa + 24))" -N2 -- "$f" 2>/dev/null | tr -d ' \n')" == "0b02" ]]
}

# lamboot_state_dir NAME: the directory a tool keeps its run state in:
# /var/lib/NAME. A non-root run (a test) may point it at a scratch directory with
# LAMBOOT_STATE_DIR (absolute, no newline); root always gets /var/lib/NAME, so an
# inherited variable can't redirect a root run. Exit 1 for a NAME that isn't a
# plain word. Does not create the directory.
lamboot_state_dir() {
    local name="${1:-}"
    [[ "$name" =~ ^[a-z0-9][a-z0-9_-]*$ ]] || return 1
    if ! _lamboot_is_root && [[ "${LAMBOOT_STATE_DIR:-}" == /* && "$LAMBOOT_STATE_DIR" != *$'\n'* ]]; then
        printf '%s' "${LAMBOOT_STATE_DIR%/}"
    else
        printf '/var/lib/%s' "$name"
    fi
}

# lamboot_etc_path PATH: where a tool reads or writes the system file PATH
# (absolute, no ".."): PATH itself, except that a non-root run (a test) may keep
# it under a scratch tree with LAMBOOT_ETC_ROOT, giving $LAMBOOT_ETC_ROOT/PATH.
# Root never honors the variable, so an inherited environment can't redirect
# what a real run changes. Exit 1, no output, for a path that isn't absolute or
# climbs with "..".
lamboot_etc_path() {
    local p="${1:-}"
    [[ "$p" == /* && "/$p/" != */../* ]] || return 1
    if ! _lamboot_is_root && [[ "${LAMBOOT_ETC_ROOT:-}" == /* ]]; then
        printf '%s%s' "${LAMBOOT_ETC_ROOT%/}" "$p"
    else
        printf '%s' "$p"
    fi
}

# lamboot_find_tool NAME: where tool NAME is: on PATH, else beside the running
# script in a development tree (the script's directory, ../vendor/bin and
# ../pve/tools; LAMBOOT_TOOLKIT_NO_SIBLINGS=1 turns that off). A test can set
# LAMBOOT_TOOLKIT_TOOL_PATH (colon-separated directories, empty for none) to
# look only there and never at the machine's PATH; root ignores it. Under root a
# sibling must come from a directory only root can change. Exit 1, no output, for
# a tool that isn't found, isn't executable, or a NAME with a slash.
lamboot_find_tool() {
    local name="${1:-}" p dir
    [[ -n "$name" && "$name" != */* ]] || return 1
    if ! _lamboot_is_root && [[ -n "${LAMBOOT_TOOLKIT_TOOL_PATH+x}" ]]; then
        local IFS=:
        for dir in $LAMBOOT_TOOLKIT_TOOL_PATH; do
            [[ -n "$dir" && -f "$dir/$name" && -x "$dir/$name" ]] && { printf '%s' "$dir/$name"; return 0; }
        done
        return 1
    fi
    if p=$(command -v "$name" 2>/dev/null) && [[ -n "$p" && "$p" == /* ]]; then
        printf '%s' "$p"
        return 0
    fi
    [[ "${LAMBOOT_TOOLKIT_NO_SIBLINGS:-0}" == 1 ]] && return 1
    dir=$(cd "$(dirname -- "$0")" 2>/dev/null && pwd) || return 1
    for p in "$dir/$name" "$dir/../vendor/bin/$name" "$dir/../vendor/bin/$(uname -m)/$name" "$dir/../pve/tools/$name"; do
        [[ -f "$p" && -x "$p" ]] || continue
        if _lamboot_is_root && ! lamboot_path_trusted "$p" strict; then
            continue
        fi
        printf '%s' "$p"
        return 0
    done
    return 1
}

# ESP mount state. The ESP may be mounted read-only on purpose (or by the kernel
# after an error). A writer calls esp_make_writable, which remounts it
# read-write for the change, and the original state comes back through
# esp_restore_mount_state on every exit, die and signal (lamboot_on_exit):
# only when this run did the remount, so a read-write ESP is never remounted
# read-only and a read-only one is never left read-write.
_LAMBOOT_ESP_REMOUNTED=""

# esp_restore_mount_state: put back what esp_make_writable remounted. Exit 0.
esp_restore_mount_state() {
    [[ -n "$_LAMBOOT_ESP_REMOUNTED" ]] || return 0
    local mp="$_LAMBOOT_ESP_REMOUNTED"
    _LAMBOOT_ESP_REMOUNTED=""
    mount -o remount,ro "$mp" 2>/dev/null \
        || warn "couldn't put $mp back to read-only; remount it by hand: mount -o remount,ro $mp"
}

# esp_make_writable [MOUNT]: exit 0 when MOUNT (default $ESP_MOUNT) can be written
# afterwards, 1 when it can't (no mount, a refused remount, or a write probe that
# fails). An offline ESP is never remounted: it is writable when offline_setup
# attached it read-write.
esp_make_writable() {
    local mp="${1:-${ESP_MOUNT:-}}" opts probe
    [[ -n "$mp" && -d "$mp" ]] || return 1
    if [[ $LAMBOOT_OFFLINE_ACTIVE -ne 1 ]]; then
        opts=$(findmnt -n -o OPTIONS --target "$mp" 2>/dev/null || true)
        if [[ ",${opts}," == *,ro,* ]]; then
            # Registered before the remount, so a failure halfway is still undone.
            _LAMBOOT_ESP_REMOUNTED="$mp"
            lamboot_on_exit esp_restore_mount_state
            if ! mount -o remount,rw "$mp" 2>/dev/null; then
                _LAMBOOT_ESP_REMOUNTED=""
                return 1
            fi
        fi
    fi
    probe="${mp}/.lamboot-write-probe.$$"
    if : > "$probe" 2>/dev/null; then
        rm -f -- "$probe"
        return 0
    fi
    return 1
}

# ────────────────────────────────────────────────────────────────────────────
# Finding documentation URLs
# ────────────────────────────────────────────────────────────────────────────

# One base for every finding page. The site serves one page per id in the
# catalog at <base>/<page-id>/ (docs/findings/<page-id>.md is its source). When
# the pages move, change this one constant; no finding id changes.
LAMBOOT_DOC_BASE="https://lamco.ai/products/lamboot-tools/findings"

# The page an id links to. The ids that carry a run-time value (a VM id, a
# boot entry name, a PE section) are instances of a family with one page, so
# the table lamboot-finding-families.tsv (generated from the catalog) lists
# every id that has a page and the pattern of each family. The file is read
# once per process; it is data and is never sourced, and a missing file means
# every id is its own page.
_LAMBOOT_FAMILIES_DIR=""
_LAMBOOT_PAGE_LIST=""
_LAMBOOT_PAGE_ID=""
_LAMBOOT_FAMILY_RE=()
_LAMBOOT_FAMILY_PAGE=()

_load_finding_families() {
    local dir="${LAMBOOT_LIB_DIR:-/usr/lib/lamboot-tools}" file kind re page content
    _LAMBOOT_FAMILIES_DIR="$dir"
    _LAMBOOT_PAGE_LIST=""
    _LAMBOOT_FAMILY_RE=()
    _LAMBOOT_FAMILY_PAGE=()
    file="$dir/lamboot-finding-families.tsv"
    [[ -f "$file" && -r "$file" ]] || return 0
    content=$(<"$file") || return 0
    _LAMBOOT_PAGE_LIST=$'\n'"$content"$'\n'
    while IFS=$'\t' read -r kind re page; do
        case "$kind" in
            family) _LAMBOOT_FAMILY_RE+=("$re"); _LAMBOOT_FAMILY_PAGE+=("$page") ;;
            page) break ;;
        esac
    done <<< "$content"
}
_load_finding_families

# _finding_page_id_set ID: set _LAMBOOT_PAGE_ID to the id of the page that
# documents finding ID: ID itself when the table lists it, the family page when
# ID matches a family pattern, and ID again when neither applies (a catalog gap
# shows up as a link with no page, and the tests look for it). An id with a
# tab or newline in it is never looked up, because the table is line-based.
# No subshell, so the table stays loaded for the caller.
_finding_page_id_set() {
    local id="$1" i
    _LAMBOOT_PAGE_ID="$id"
    [[ "${_LAMBOOT_FAMILIES_DIR-}" == "${LAMBOOT_LIB_DIR:-/usr/lib/lamboot-tools}" ]] || _load_finding_families
    [[ "$id" != *[$'\n\t']* ]] || return 0
    if [[ "$_LAMBOOT_PAGE_LIST" == *$'\n'"page"$'\t'"$id"$'\n'* ]]; then
        return 0
    fi
    for i in "${!_LAMBOOT_FAMILY_RE[@]}"; do
        if [[ "$id" =~ ${_LAMBOOT_FAMILY_RE[i]} ]]; then
            _LAMBOOT_PAGE_ID="${_LAMBOOT_FAMILY_PAGE[i]}"
            return 0
        fi
    done
}

# finding_page_id ID: print the page id of finding ID (see above). Exit 1, no
# output, for an empty id.
finding_page_id() {
    [[ -n "${1:-}" ]] || return 1
    _finding_page_id_set "$1"
    printf '%s' "$_LAMBOOT_PAGE_ID"
}

# finding_doc_url ID: print the documentation URL of finding ID: the base, the
# page id and a trailing slash. Letters, digits, "." "_" "+" "-" stay; every
# other byte is percent-encoded, so an id built from a kernel version or a path
# cannot change the URL's structure. Exit 1, no output, for an empty id.
finding_doc_url() {
    local id="${1:-}" out="" c i
    [[ -n "$id" ]] || return 1
    _finding_page_id_set "$id"
    id="$_LAMBOOT_PAGE_ID"
    local LC_ALL=C
    for (( i=0; i<${#id}; i++ )); do
        c="${id:i:1}"
        case "$c" in
            [A-Za-z0-9._+-]) out+="$c" ;;
            *) printf -v c '%%%02X' "'$c"; out+="$c" ;;
        esac
    done
    printf '%s/%s/' "$LAMBOOT_DOC_BASE" "$out"
}

# remediation_json ID SUMMARY [COMMAND [RISK [ARGV...]]]: print the remediation
# object {"summary","command","doc_url"} with every value escaped and doc_url
# from finding_doc_url. Replaces the _remediation_json copy in each tool. With
# an ARGV it prints the argv form of remediation_json_argv instead ({"summary",
# "command","doc_url","action":[argv],"risk"}; COMMAND is then only the
# fallback, because the shown command is made from the argv). RISK is safe,
# moderate or destructive, and empty means moderate. A bad RISK or an empty
# ARGV gives the text form, so a caller can't publish an action nobody can run.
remediation_json() {
    local id="$1" summary="$2" command="${3:-}" risk="${4:-moderate}" url
    if [[ $# -gt 4 ]]; then
        [[ -n "$risk" ]] || risk=moderate
        if remediation_json_argv "$id" "$summary" "$risk" "${@:5}"; then
            return 0
        fi
    fi
    url=$(finding_doc_url "$id") || url=""
    printf '{"summary":"%s","command":"%s","doc_url":"%s"}' \
        "$(json_escape "$summary")" "$(json_escape "$command")" "$(json_escape "$url")"
}

# _remediation_json is the name every tool defines for itself today, with this
# same signature. A tool's own definition (later in its file) wins; once the
# owner deletes it, this one answers.
_remediation_json() {
    remediation_json "$@"
}

# shell_quote_argv WORD...: print the words as one line a POSIX shell reads
# back as the same argv. Plain words stay bare; everything else is wrapped in
# single quotes (an embedded single quote becomes '\''). Data only: nothing here
# is meant to be passed to eval. Exit 0.
shell_quote_argv() {
    local w out="" first=1
    for w in "$@"; do
        (( first )) || out+=" "
        first=0
        if [[ -n "$w" && "$w" =~ ^[A-Za-z0-9_@%+=:,./-]+$ ]]; then
            out+="$w"
        else
            out+="'${w//\'/\'\\\'\'}'"
        fi
    done
    printf '%s' "$out"
}

# remediation_json_argv ID SUMMARY RISK ARGV...: the remediation object for a
# fix a program can run without a shell: "action" is the argv array, "risk" is
# safe, moderate or destructive, and "command" is the same argv shown for a
# person (shell-quoted, with sudo in front). Exit 1 and no output for a bad
# risk or an empty argv, so a caller cannot publish an action nobody can run.
remediation_json_argv() {
    local id="$1" summary="$2" risk="$3" w acts="" url
    shift 3 2>/dev/null || return 1
    case "$risk" in safe|moderate|destructive) ;; *) return 1 ;; esac
    [[ $# -gt 0 && -n "$1" ]] || return 1
    for w in "$@"; do
        acts+="${acts:+,}\"$(json_escape "$w")\""
    done
    local cmd
    if [[ "$1" == "sudo" ]]; then cmd=$(shell_quote_argv "$@"); else cmd="sudo $(shell_quote_argv "$@")"; fi
    url=$(finding_doc_url "$id") || url=""
    printf '{"summary":"%s","command":"%s","doc_url":"%s","action":[%s],"risk":"%s"}' \
        "$(json_escape "$summary")" "$(json_escape "$cmd")" "$(json_escape "$url")" "$acts" "$risk"
}

# _json_unescape_into VAR RAW: VAR gets RAW (the inside of a JSON string) with
# the escapes undone. An unknown or malformed escape becomes "?".
_json_unescape_into() {
    local __var="$1" s="$2" out="" c hex
    while [[ $s == *\\* ]]; do
        out+="${s%%\\*}"
        s="${s#*\\}"
        c="${s:0:1}"
        s="${s:1}"
        case "$c" in
            n) out+=$'\n' ;;
            t) out+=$'\t' ;;
            r) out+=$'\r' ;;
            b) out+=$'\b' ;;
            f) out+=$'\f' ;;
            '"') out+='"' ;;
            '\') out+='\' ;;
            /) out+='/' ;;
            u) hex="${s:0:4}"
               s="${s:4}"
               if [[ "$hex" =~ ^[0-9a-fA-F]{4}$ ]]; then
                   # shellcheck disable=SC2059  # the format is the escape being built
                   printf -v c "\\u$hex"
                   out+="$c"
               else
                   out+="?"
               fi ;;
            *) out+="?" ;;
        esac
    done
    printf -v "$__var" '%s' "$out$s"
}

# _json_string_field FRAGMENT KEY VAR: VAR gets the unescaped string value of
# the first "KEY":"..." in FRAGMENT, or "" when there is none.
_json_string_field() {
    local frag="$1" key="$2" __var="$3" raw="" re
    re='"'"$key"'":"(([^"\\]|\\.)*)"'
    [[ "$frag" =~ $re ]] && raw="${BASH_REMATCH[1]}"
    _json_unescape_into "$__var" "$raw"
}

# _json_string_array_field FRAGMENT KEY: set _LAMBOOT_JSON_ARRAY to the strings
# of the first "KEY":["a","b"] in FRAGMENT (empty when absent or not an array
# of strings).
_LAMBOOT_JSON_ARRAY=()
_json_string_array_field() {
    local frag="$1" key="$2" rest item re pat
    _LAMBOOT_JSON_ARRAY=()
    pat='"'"$key"'":['
    [[ "$frag" == *"$pat"* ]] || return 0
    rest="${frag#*"$pat"}"
    re='^[[:space:]]*"(([^"\\]|\\.)*)"[[:space:]]*([],])'
    while [[ "$rest" =~ $re ]]; do
        _json_unescape_into item "${BASH_REMATCH[1]}"
        _LAMBOOT_JSON_ARRAY+=("$item")
        local term="${BASH_REMATCH[3]}"
        rest="${rest:${#BASH_REMATCH[0]}}"
        [[ "$term" == "]" ]] && return 0
    done
    # Anything but a closed array of strings is no action at all.
    _LAMBOOT_JSON_ARRAY=()
}

# ────────────────────────────────────────────────────────────────────────────
# JSON emission — builds the unified envelope per spec §5
# ────────────────────────────────────────────────────────────────────────────

# json_escape TEXT: print TEXT escaped for use inside a JSON string (no
# surrounding quotes). Escapes backslash, quote and every control character
# U+0001 to U+001F plus DEL (named escapes for \b \t \n \f \r, \u00XX for the
# rest). Always exits 0; a NUL byte cannot reach a bash variable.
json_escape() {
    local s="$1"
    s="${s//\\/\\\\}"
    s="${s//\"/\\\"}"
    local LC_ALL=C
    if [[ $s == *[[:cntrl:]]* ]]; then
        local n h c e
        for n in {1..31} 127; do
            printf -v h '%02x' "$n"
            # shellcheck disable=SC2059  # the format is the escape being built
            printf -v c "\\x$h"
            [[ $s == *"$c"* ]] || continue
            case $n in
                8)  e='\b' ;;
                9)  e='\t' ;;
                10) e='\n' ;;
                12) e='\f' ;;
                13) e='\r' ;;
                *)  printf -v e '\\u%04x' "$n" ;;
            esac
            s="${s//"$c"/$e}"
        done
    fi
    # Text with a byte above 0x7F is checked once; a byte that isn't part of a
    # valid UTF-8 sequence would make a strict JSON decoder reject the document.
    if [[ $s == *[$'\x80'-$'\xff']* ]]; then
        _json_utf8_repair_into s "$s"
    fi
    printf '%s' "$s"
}

# _json_utf8_repair_into VAR TEXT: VAR gets TEXT with every byte that is not
# part of a well-formed UTF-8 sequence (overlong forms, surrogates and anything
# above U+10FFFF included) replaced by the JSON escape \ufffd. Valid text is
# kept as it is. Runs in the C locale so it sees bytes; only text that has a
# byte above 0x7F comes here.
_json_utf8_repair_into() {
    local __var="$1" t="$2" out="" i=0 n b cb len j ok lo hi
    local LC_ALL=C
    n=${#t}
    while (( i < n )); do
        printf -v b '%d' "'${t:i:1}"
        if (( b < 128 )); then
            out+="${t:i:1}"; i=$((i + 1)); continue
        fi
        len=0; lo=128; hi=191
        if (( b >= 194 && b <= 223 )); then len=2
        elif (( b == 224 )); then len=3; lo=160
        elif (( b == 237 )); then len=3; hi=159
        elif (( b >= 225 && b <= 239 )); then len=3
        elif (( b == 240 )); then len=4; lo=144
        elif (( b == 244 )); then len=4; hi=143
        elif (( b >= 241 && b <= 243 )); then len=4
        fi
        ok=0
        if (( len > 0 && i + len <= n )); then
            ok=1
            for (( j=1; j<len; j++ )); do
                printf -v cb '%d' "'${t:i+j:1}"
                if (( j == 1 )); then
                    (( cb >= lo && cb <= hi )) || ok=0
                else
                    (( cb >= 128 && cb <= 191 )) || ok=0
                fi
            done
        fi
        if (( ok )); then
            out+="${t:i:len}"; i=$((i + len))
        else
            out+='\ufffd'; i=$((i + 1))
        fi
    done
    printf -v "$__var" '%s' "$out"
}

# as_int VALUE [DEFAULT]: print VALUE as one integer. Takes the first line,
# trims blanks, accepts an optional minus sign and digits; anything else prints
# DEFAULT (0). This makes the `$(cmd | grep -c X || printf 0)` bug, which
# yields "0\n0" and breaks the JSON, impossible when callers wrap the value.
# Always exits 0.
as_int() {
    local v="${1:-}" def="${2:-0}"
    v="${v%%$'\n'*}"
    v="${v#"${v%%[![:space:]]*}"}"
    v="${v%"${v##*[![:space:]]}"}"
    if [[ "$v" =~ ^-?[0-9]+$ ]]; then
        printf '%s' "$v"
    else
        printf '%s' "$def"
    fi
}

# count_matches PATTERN [FILE]: print how many lines match the extended regex
# PATTERN, reading FILE or stdin. Always exactly one integer and exit 0:
# a missing file or no match is 0 (grep -c exits 1 on no match, which is what
# invites the `|| printf 0` mistake).
count_matches() {
    local n
    if [[ $# -ge 2 ]]; then
        n=$(grep -cE -- "$1" "$2" 2>/dev/null)
    else
        n=$(grep -cE -- "$1" 2>/dev/null)
    fi
    as_int "$n"
}

# json_object KEY=TEXT ... KEY:=RAW ...: print one JSON object. KEY=TEXT is a
# string value (escaped). KEY:=RAW is a number, true, false, null, or a
# fragment that starts with { or [ (compose those with json_object itself).
# Returns 1 and prints nothing when a RAW value is not one of those, or when a
# word has no "=". Use it instead of hand-building context JSON with printf.
json_object() {
    local out="" pair key val raw
    for pair in "$@"; do
        raw=0
        if [[ $pair == *:=* ]] && [[ ${pair%%:=*} != *=* ]]; then
            key=${pair%%:=*}; val=${pair#*:=}; raw=1
        elif [[ $pair == *=* ]]; then
            key=${pair%%=*}; val=${pair#*=}
        else
            return 1
        fi
        if (( raw )); then
            case "$val" in
                true|false|null) ;;
                \{*|\[*) ;;
                *) [[ $val =~ ^-?[0-9]+(\.[0-9]+)?([eE][+-]?[0-9]+)?$ ]] || return 1 ;;
            esac
            out+="${out:+,}\"$(json_escape "$key")\":${val}"
        else
            out+="${out:+,}\"$(json_escape "$key")\":\"$(json_escape "$val")\""
        fi
    done
    printf '{%s}' "$out"
}

# json_valid TEXT: exit 0 when TEXT parses as JSON, 1 when it does not, 2 when
# no parser (jq or python3) is installed so the answer is unknown.
json_valid() {
    if command -v jq >/dev/null 2>&1; then
        printf '%s' "$1" | jq -e . >/dev/null 2>&1 && return 0
        return 1
    fi
    if command -v python3 >/dev/null 2>&1; then
        printf '%s' "$1" | python3 -c 'import json,sys; json.load(sys.stdin)' >/dev/null 2>&1 && return 0
        return 1
    fi
    return 2
}

# _json_fragment_safe FRAGMENT FALLBACK LABEL: print FRAGMENT when it is safe
# to embed in the envelope, else print a replacement that is. Callers build
# context and remediation objects by hand, so a path with a quote or an ESC
# byte, or a count of "0\n0", can break the whole document. Raw control
# characters are escaped (right inside a string, and checked with a parser when
# one exists for the rare case between tokens); an odd count of unescaped
# quotes means a value was not escaped. A fragment that cannot be repaired is
# carried as {"unparsed":"..."}, so no data is lost and the envelope stays
# valid. LAMBOOT_STRICT_JSON=1 (tests, CI) runs a full parse on every fragment
# and makes a bad one an error naming LABEL: exit 1, a message on stderr.
_json_fragment_safe() {
    local frag="$1" fallback="$2" label="${3:-finding}" orig="$1" bad=0
    [[ -n "$frag" ]] || { printf '%s' "$fallback"; return 0; }
    local LC_ALL=C
    local strict=0
    [[ "${LAMBOOT_STRICT_JSON:-0}" == "1" ]] && strict=1
    if [[ $frag == *[[:cntrl:]]* ]]; then
        (( strict )) && bad=1
        local n h c
        for n in {1..31} 127; do
            printf -v h '%02x' "$n"
            # shellcheck disable=SC2059  # the format is the escape being built
            printf -v c "\\x$h"
            [[ $frag == *"$c"* ]] || continue
            printf -v h '\\u%04x' "$n"
            frag="${frag//"$c"/$h}"
        done
        json_valid "$frag"
        [[ $? -eq 1 ]] && bad=1
    fi
    local t="${frag//\\\\/}" q
    t="${t//\\\"/}"
    q="${t//[^\"]/}"
    (( ${#q} % 2 )) && bad=1
    if (( strict )); then
        json_valid "$frag"
        [[ $? -eq 1 ]] && bad=1
        if (( bad )); then
            printf 'error: emit_finding %s: the JSON passed as context or remediation is not valid: %s\n' "$label" "$(terminal_safe "$orig" multi)" >&2
            return 1
        fi
    fi
    if (( bad )); then
        printf '{"unparsed":"%s"}' "$(json_escape "$orig")"
        return 0
    fi
    printf '%s' "$frag"
}

# emit_finding ID CATEGORY SEVERITY STATUS TITLE MESSAGE [CONTEXT_JSON] [REMEDIATION_JSON]
# Record one finding. Every text field is escaped here; CONTEXT_JSON and
# REMEDIATION_JSON are caller-built objects, checked by _json_fragment_safe.
# Also keeps a plain record for print_findings_human.
emit_finding() {
    local id="$1"
    local category="$2"
    local severity="$3"
    local status="$4"
    local title="$5"
    local message="$6"
    local empty_object='{}'
    local context_json="${7:-$empty_object}"
    local remediation_json="${8:-$empty_object}"

    local esc_id esc_cat esc_sev esc_status esc_title esc_msg
    esc_id=$(json_escape "$id")
    esc_cat=$(json_escape "$category")
    esc_sev=$(json_escape "$severity")
    esc_status=$(json_escape "$status")
    esc_title=$(json_escape "$title")
    esc_msg=$(json_escape "$message")
    context_json=$(_json_fragment_safe "$context_json" '{}' "$id") \
        || exit "$EXIT_ERROR"
    remediation_json=$(_json_fragment_safe "$remediation_json" '{}' "$id") \
        || exit "$EXIT_ERROR"

    if [[ $LAMBOOT_REMEDIATION_LEVEL -ge 2 && "$severity" == "info" && "$remediation_json" == "{}" ]]; then
        remediation_json=$(remediation_json "$id" "No action needed")
    fi

    local finding
    finding="{\"id\":\"${esc_id}\",\"category\":\"${esc_cat}\",\"severity\":\"${esc_sev}\",\"status\":\"${esc_status}\",\"title\":\"${esc_title}\",\"message\":\"${esc_msg}\",\"context\":${context_json},\"remediation\":${remediation_json}}"

    local hide=0 min_rank sev_rank
    if [[ -n "$LAMBOOT_MIN_SEVERITY" ]] && min_rank=$(lamboot_severity_rank "$LAMBOOT_MIN_SEVERITY") \
       && sev_rank=$(lamboot_severity_rank "$severity") && (( sev_rank < min_rank )); then
        hide=1
    fi
    if (( hide )); then
        :
    elif [[ -z "$LAMBOOT_JSON_FINDINGS" ]]; then
        LAMBOOT_JSON_FINDINGS="$finding"
    else
        LAMBOOT_JSON_FINDINGS="${LAMBOOT_JSON_FINDINGS},${finding}"
    fi

    local fs=$'\x1f' rec_title="$title" rec_msg="$message"
    rec_title="${rec_title//$'\n'/ }"; rec_title="${rec_title//$fs/?}"
    rec_msg="${rec_msg//$'\n'/ }";     rec_msg="${rec_msg//$fs/?}"
    LAMBOOT_FINDING_RECORDS+=("${category//$fs/?}${fs}${severity}${fs}${status}${fs}${rec_title}${fs}${rec_msg}")
    _record_finding_advice "$id" "$severity" "$status" "$remediation_json"
    (( hide )) && LAMBOOT_FINDINGS_HIDDEN_IDX+=("$(( ${#LAMBOOT_FINDING_RECORDS[@]} - 1 ))")
    return 0
}

# lamboot_severity_rank LEVEL: print info 0, warning 1, error 2, critical 3,
# none 4 (above every finding). Exit 1, no output, for any other word.
lamboot_severity_rank() {
    case "${1:-}" in
        info) printf 0 ;; warning) printf 1 ;; error) printf 2 ;; critical) printf 3 ;; none) printf 4 ;;
        *) return 1 ;;
    esac
}

# _record_finding_advice ID SEVERITY STATUS REMEDIATION_JSON: keep what a
# person or suggest_next_command needs from the remediation, parsed once here.
_record_finding_advice() {
    local fs=$'\x1f' rs=$'\x1e' cmd summary url risk w argv=""
    _json_string_field "$4" command cmd
    _json_string_field "$4" summary summary
    _json_string_field "$4" doc_url url
    _json_string_field "$4" risk risk
    _json_string_array_field "$4" action
    for w in ${_LAMBOOT_JSON_ARRAY[@]+"${_LAMBOOT_JSON_ARRAY[@]}"}; do
        w="${w//$fs/?}"; w="${w//$rs/?}"
        argv+="${argv:+$rs}$w"
    done
    cmd="${cmd//$fs/?}"; cmd="${cmd//$rs/?}"
    summary="${summary//$fs/?}"; summary="${summary//$rs/?}"
    url="${url//$fs/?}"; url="${url//$rs/?}"
    risk="${risk//$fs/?}"; risk="${risk//$rs/?}"
    local rid="${1//$fs/?}"
    LAMBOOT_FINDING_ADVICE+=("${rid}${fs}${2//$fs/?}${fs}${3//$fs/?}${fs}${cmd}${fs}${risk}${fs}${summary}${fs}${url}${fs}${argv}")
}

# print_findings_human: print every recorded finding for a person, grouped by
# category, one line each. Does nothing in --json mode. Hides info findings
# under --quiet. Every string is passed through terminal_safe, so a hostile
# file name cannot send escape sequences to the terminal. With
# LAMBOOT_REMEDIATION_LEVEL 1 or 2 a finding is followed by its fix summary,
# command and documentation URL (see the variable's comment). Exit 0.
print_findings_human() {
    [[ $LAMBOOT_JSON -eq 1 ]] && return 0
    local fs=$'\x1f' rec cat sev status title msg current="" marker color rest i
    local hidden=" ${LAMBOOT_FINDINGS_HIDDEN_IDX[*]:-} "
    for i in "${!LAMBOOT_FINDING_RECORDS[@]}"; do
        [[ "$hidden" == *" $i "* ]] && continue
        rec="${LAMBOOT_FINDING_RECORDS[$i]}"
        cat="${rec%%"$fs"*}";  rest="${rec#*"$fs"}"
        sev="${rest%%"$fs"*}"; rest="${rest#*"$fs"}"
        status="${rest%%"$fs"*}"; rest="${rest#*"$fs"}"
        title="${rest%%"$fs"*}"; msg="${rest#*"$fs"}"
        [[ $LAMBOOT_QUIET -eq 1 && "$sev" == "info" ]] && continue

        if [[ "$cat" != "$current" ]]; then
            printf '\n%s%s:%s\n' "$LAMBOOT_COLOR_INFO" "$(terminal_safe "$cat")" "$LAMBOOT_COLOR_RESET"
            current="$cat"
        fi
        marker="?"; color=""
        case "$sev" in
            critical|error) marker="✗"; color="$LAMBOOT_COLOR_ERROR" ;;
            warning)        marker="⚠"; color="$LAMBOOT_COLOR_WARN" ;;
            info)           marker="✓"; color="$LAMBOOT_COLOR_OK" ;;
        esac
        # A check that didn't run must not read as one that passed.
        if [[ "$status" == skip ]]; then
            marker="-"; color=""
            [[ "${title,,}" == *skipped* ]] || title="Skipped: $title"
        fi
        printf '  %s%s%s %s' "$color" "$marker" "$LAMBOOT_COLOR_RESET" "$(terminal_safe "$title")"
        [[ -n "$msg" ]] && printf ' — %s' "$(terminal_safe "$msg")"
        printf '\n'
        _print_finding_remediation "$i" "$sev" "$status"
    done
    if [[ ${#LAMBOOT_FINDINGS_HIDDEN_IDX[@]} -gt 0 && $LAMBOOT_QUIET -ne 1 ]]; then
        printf '\n%d finding(s) below %s hidden by --min-severity\n' \
            "${#LAMBOOT_FINDINGS_HIDDEN_IDX[@]}" "$LAMBOOT_MIN_SEVERITY"
    fi
    return 0
}

# _print_finding_remediation INDEX SEVERITY STATUS: the remediation lines under
# one finding, when LAMBOOT_REMEDIATION_LEVEL asks for them.
_print_finding_remediation() {
    local idx="$1" sev="$2" status="$3" fs=$'\x1f' rec rest cmd summary url
    [[ $LAMBOOT_REMEDIATION_LEVEL -ge 1 ]] || return 0
    if [[ $LAMBOOT_REMEDIATION_LEVEL -eq 1 ]]; then
        case "$sev" in critical|error|warning) ;; *) return 0 ;; esac
        case "$status" in pass|skip) return 0 ;; esac
    fi
    rec="${LAMBOOT_FINDING_ADVICE[$idx]:-}"
    [[ -n "$rec" ]] || return 0
    rest="${rec#*"$fs"}"; rest="${rest#*"$fs"}"; rest="${rest#*"$fs"}"
    cmd="${rest%%"$fs"*}"; rest="${rest#*"$fs"}"; rest="${rest#*"$fs"}"
    summary="${rest%%"$fs"*}"; rest="${rest#*"$fs"}"
    url="${rest%%"$fs"*}"
    # A summary with commands on lines of their own keeps those lines, so each
    # can be copied.
    if [[ -n "$summary" ]]; then
        local line lead='      Fix: '
        while IFS= read -r line; do
            printf '%s%s\n' "$lead" "$(terminal_safe "$line")"
            lead='           '
        done <<< "$summary"
    fi
    [[ -n "$cmd" ]]     && printf '      Run: %s\n' "$(terminal_safe "$cmd")"
    [[ -n "$url" ]]     && printf '      Docs: %s\n' "$(terminal_safe "$url")"
    return 0
}

# suggest_next_command: print the one command a person should run next, on one
# line, and run nothing. Among the findings that still need action (severity
# warning or worse, status not pass or skip) and carry a command, the highest
# severity wins, then the lowest id (byte order). Exit 0 when a command was
# printed, 3 (EXIT_NOOP) with no output when there is none. An "action" argv is
# shell-quoted word by word and gets "sudo" in front unless running as root; a
# text command is printed as is, minus a leading "sudo " as root. Control
# characters become "?" so the line cannot drive the terminal.
suggest_next_command() {
    local LC_ALL=C fs=$'\x1f' rs=$'\x1e'
    local i rec rest id sev status cmd rank argv
    local best_rank=0 best_id="" best_cmd="" best_argv=""
    for i in "${!LAMBOOT_FINDING_ADVICE[@]}"; do
        rec="${LAMBOOT_FINDING_ADVICE[$i]}"
        id="${rec%%"$fs"*}";     rest="${rec#*"$fs"}"
        sev="${rest%%"$fs"*}";   rest="${rest#*"$fs"}"
        status="${rest%%"$fs"*}"; rest="${rest#*"$fs"}"
        cmd="${rest%%"$fs"*}"
        argv="${rest##*"$fs"}"
        [[ -n "$cmd" || -n "$argv" ]] || continue
        case "$sev" in critical) rank=3 ;; error) rank=2 ;; warning) rank=1 ;; *) continue ;; esac
        case "$status" in pass|skip) continue ;; esac
        if (( rank > best_rank )) || { (( rank == best_rank )) && [[ "$id" < "$best_id" ]]; }; then
            best_rank=$rank; best_id="$id"; best_cmd="$cmd"; best_argv="$argv"
        fi
    done
    (( best_rank > 0 )) || return "$EXIT_NOOP"

    local line words=()
    if [[ -n "$best_argv" ]]; then
        local IFS="$rs"
        read -r -a words <<< "$best_argv"
        IFS=$' \t\n'
        if _lamboot_is_root; then
            [[ "${words[0]}" == "sudo" ]] && words=("${words[@]:1}")
        elif [[ "${words[0]}" != "sudo" ]]; then
            words=(sudo "${words[@]}")
        fi
        line=$(shell_quote_argv "${words[@]}")
    else
        line="$best_cmd"
        if _lamboot_is_root; then
            while [[ "$line" == "sudo "* ]]; do line="${line#sudo }"; line="${line# }"; done
        fi
    fi
    printf '%s\n' "$(terminal_safe "$line")"
}

# _lamboot_is_root: a seam so tests can run the root and non-root paths.
_lamboot_is_root() {
    [[ $EUID -eq 0 ]]
}

# lamboot_findings_counts: print "CRITICAL ERROR WARNING INFO", the number of
# recorded findings of each severity. Exit 0.
lamboot_findings_counts() {
    local fs=$'\x1f' rec rest sev c=0 e=0 w=0 n=0
    for rec in ${LAMBOOT_FINDING_RECORDS[@]+"${LAMBOOT_FINDING_RECORDS[@]}"}; do
        rest="${rec#*"$fs"}"
        sev="${rest%%"$fs"*}"
        case "$sev" in
            critical) c=$((c + 1)) ;;
            error)    e=$((e + 1)) ;;
            warning)  w=$((w + 1)) ;;
            info)     n=$((n + 1)) ;;
        esac
    done
    printf '%d %d %d %d' "$c" "$e" "$w" "$n"
}

# lamboot_findings_status: print the worst status among the recorded findings:
# fail, then warn, then pass; "skip" only when every finding was skipped and
# "pass" when there are none. Exit 0.
lamboot_findings_status() {
    local fs=$'\x1f' rec rest st fail=0 warn=0 pass=0 skip=0
    for rec in ${LAMBOOT_FINDING_RECORDS[@]+"${LAMBOOT_FINDING_RECORDS[@]}"}; do
        rest="${rec#*"$fs"}"; rest="${rest#*"$fs"}"
        st="${rest%%"$fs"*}"
        case "$st" in
            fail) fail=1 ;;
            warn) warn=1 ;;
            skip) skip=1 ;;
            *)    pass=1 ;;
        esac
    done
    if (( fail )); then printf 'fail'
    elif (( warn )); then printf 'warn'
    elif (( pass )); then printf 'pass'
    elif (( skip )); then printf 'skip'
    else printf 'pass'
    fi
}

# lamboot_findings_exit_code: the exit code a reader tool returns for the
# recorded findings: 2 (EXIT_PARTIAL) when any is critical or error, else 0.
lamboot_findings_exit_code() {
    local c e w n limit
    if [[ -n "$LAMBOOT_FAIL_ON" ]] && limit=$(lamboot_severity_rank "$LAMBOOT_FAIL_ON"); then
        # --fail-on LEVEL: 2 when any finding of the whole scan is at or above
        # LEVEL and reports a problem (an info or warning finding that passed or
        # was skipped never fails the run). --min-severity never changes it.
        local fs=$'\x1f' rec rest sev st rank
        for rec in ${LAMBOOT_FINDING_RECORDS[@]+"${LAMBOOT_FINDING_RECORDS[@]}"}; do
            rest="${rec#*"$fs"}"
            sev="${rest%%"$fs"*}"; rest="${rest#*"$fs"}"
            st="${rest%%"$fs"*}"
            rank=$(lamboot_severity_rank "$sev") || continue
            (( rank >= limit )) || continue
            if (( rank < 2 )); then case "$st" in pass|skip) continue ;; esac; fi
            printf '%d' "$EXIT_PARTIAL"
            return 0
        done
        printf '0'
        return 0
    fi
    read -r c e w n <<< "$(lamboot_findings_counts)"
    if (( c + e > 0 )); then printf '%d' "$EXIT_PARTIAL"; else printf '0'; fi
}

# print_findings_summary [EXIT_CODE]: the closing line of a run for a person:
# counts by severity, the worst status, and the exit code the tool will return
# (EXIT_CODE, 0 to 8, or lamboot_findings_exit_code). Nothing in --json mode;
# under --quiet only when a warning or worse exists. Exit 1, no output, for an
# EXIT_CODE that is not 0 to 8.
print_findings_summary() {
    local rc="${1:-}" c e w n
    if [[ -z "$rc" ]]; then
        rc=$(lamboot_findings_exit_code)
    elif [[ ! "$rc" =~ ^[0-8]$ ]]; then
        return 1
    fi
    [[ $LAMBOOT_JSON -eq 1 ]] && return 0
    read -r c e w n <<< "$(lamboot_findings_counts)"
    [[ $LAMBOOT_QUIET -eq 1 ]] && (( c + e + w == 0 )) && return 0
    printf 'Summary: %d critical, %d error, %d warning, %d info | status: %s | exit code: %s\n' \
        "$c" "$e" "$w" "$n" "$(lamboot_findings_status)" "$rc"
}

# lamboot_finish_report EXIT_CODE: the one way for a tool to end a run.
# Under --suggest-next-command it prints only the suggestion and exits 0 or 3;
# otherwise it prints the findings for a person, the summary line, then the
# JSON envelope, and exits EXIT_CODE.
lamboot_finish_report() {
    local rc="${1:-0}"
    if [[ $LAMBOOT_SUGGEST_NEXT -eq 1 ]]; then
        suggest_next_command
        exit $?
    fi
    print_findings_human
    print_findings_summary "$rc" || die "lamboot_finish_report: bad exit code '$rc'"
    emit_json "$rc"
    exit "$rc"
}

record_action() {
    local action="$1"
    local target="$2"
    local result="$3"
    local reversible="${4:-false}"
    local empty_object='{}'
    local details_json="${5:-$empty_object}"
    local backup_ref="${6:-null}"

    [[ "$backup_ref" != "null" ]] && backup_ref="\"$(json_escape "$backup_ref")\""

    local entry
    entry=$(cat <<EOF
{"action":"$(json_escape "$action")","target":"$(json_escape "$target")","result":"${result}","reversible":${reversible},"backup_ref":${backup_ref},"dry_run":$([[ $LAMBOOT_DRY_RUN -eq 1 ]] && printf 'true' || printf 'false'),"details":${details_json}}
EOF
)

    if [[ -z "$LAMBOOT_JSON_ACTIONS" ]]; then
        LAMBOOT_JSON_ACTIONS="$entry"
    else
        LAMBOOT_JSON_ACTIONS="${LAMBOOT_JSON_ACTIONS},${entry}"
    fi
}

emit_json() {
    local exit_code="${1:-0}"
    [[ $LAMBOOT_JSON -eq 1 ]] || return 0
    [[ -n "$LAMBOOT_RUN_ID" ]] || generate_run_id

    local findings="[${LAMBOOT_JSON_FINDINGS}]"
    local actions="[${LAMBOOT_JSON_ACTIONS}]"
    local backup_dir="null"
    [[ -n "$LAMBOOT_JSON_BACKUP_DIR" ]] && backup_dir="\"$(json_escape "$LAMBOOT_JSON_BACKUP_DIR")\""

    local total=0
    local critical=0 error=0 warning=0 info_count=0
    if [[ -n "$LAMBOOT_JSON_FINDINGS" ]]; then
        # Findings are comma-joined; count by severity tokens (each finding
        # has exactly one "severity":"X" substring). grep exits 1 on no
        # match; `|| true` keeps emit_json working when a caller has set -e.
        critical=$(printf '%s' "$LAMBOOT_JSON_FINDINGS" | grep -oE '"severity":"critical"' | wc -l | tr -d ' ' || true)
        error=$(printf '%s' "$LAMBOOT_JSON_FINDINGS" | grep -oE '"severity":"error"' | wc -l | tr -d ' ' || true)
        warning=$(printf '%s' "$LAMBOOT_JSON_FINDINGS" | grep -oE '"severity":"warning"' | wc -l | tr -d ' ' || true)
        info_count=$(printf '%s' "$LAMBOOT_JSON_FINDINGS" | grep -oE '"severity":"info"' | wc -l | tr -d ' ' || true)
        total=$((critical + error + warning + info_count))
    fi

    # A tool that filters (--fail-on, --min-severity) counts the whole scan, not
    # just what the list kept, and says what it filtered by.
    local filter_keys=""
    if [[ -n "$LAMBOOT_FAIL_ON$LAMBOOT_MIN_SEVERITY" ]]; then
        read -r critical error warning info_count <<< "$(lamboot_findings_counts)"
        total=$((critical + error + warning + info_count))
        filter_keys=",\"fail_on\":\"$(json_escape "${LAMBOOT_FAIL_ON:-error}")\",\"min_severity\":\"$(json_escape "${LAMBOOT_MIN_SEVERITY:-info}")\",\"findings_hidden\":${#LAMBOOT_FINDINGS_HIDDEN_IDX[@]}"
    fi

    local aggregate_status="pass"
    case "$exit_code" in
        0) [[ $warning -gt 0 ]] && aggregate_status="warn" || aggregate_status="pass" ;;
        2) aggregate_status="fail" ;;
        3) aggregate_status="noop" ;;
        4) aggregate_status="unsafe" ;;
        5) aggregate_status="abort" ;;
        *) aggregate_status="error" ;;
    esac

    cat <<EOF
{"schema_version":"${LAMBOOT_TOOLKIT_SCHEMA_VERSION}","tool":"$(json_escape "$LAMBOOT_TOOL_NAME")","version":"$(json_escape "$LAMBOOT_TOOL_VERSION")","toolkit_version":"$(json_escape "$LAMBOOT_TOOLKIT_VERSION")","timestamp":"$(date -u +%Y-%m-%dT%H:%M:%SZ)","host":"$(json_escape "$(lamboot_hostname)")","run_id":"$(json_escape "$LAMBOOT_RUN_ID")","command":"$(json_escape "$(lamboot_command_record)")","dry_run":$([[ $LAMBOOT_DRY_RUN -eq 1 ]] && printf 'true' || printf 'false'),"exit_code":${exit_code},"summary":{"status":"${aggregate_status}","findings_total":${total},"findings_by_severity":{"critical":${critical},"error":${error},"warning":${warning},"info":${info_count}}${filter_keys}},"findings":${findings},"actions_taken":${actions},"backup_dir":${backup_dir}}
EOF
}

# print_json_schema: print the JSON Schema (draft 2020-12) that describes the
# envelope every tool emits with --json. The same document for every tool. The
# text between the markers is generated: edit lib/lamboot-envelope.schema.json,
# then run tests/support/embed-schema.py.
print_json_schema() {
# BEGIN EMBEDDED SCHEMA
    cat <<'LAMBOOT_ENVELOPE_SCHEMA'
{
  "$schema": "https://json-schema.org/draft/2020-12/schema",
  "$id": "urn:lamco:lamboot-tools:envelope:v1",
  "title": "lamboot-tools JSON envelope",
  "description": "The document every lamboot-tools tool prints with --json. Fields not listed here may appear (additive changes keep schema_version v1).",
  "type": "object",
  "required": [
    "schema_version", "tool", "version", "toolkit_version", "timestamp", "host",
    "run_id", "command", "dry_run", "exit_code", "summary", "findings",
    "actions_taken", "backup_dir"
  ],
  "properties": {
    "schema_version": {"const": "v1"},
    "tool": {"type": "string", "minLength": 1},
    "version": {"type": "string"},
    "toolkit_version": {"type": "string"},
    "timestamp": {"type": "string", "pattern": "^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$"},
    "host": {"type": "string"},
    "run_id": {"type": "string", "pattern": "^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}-[0-9]{2}-[0-9]{2}-[0-9a-f]{6}$"},
    "command": {"type": "string"},
    "dry_run": {"type": "boolean"},
    "exit_code": {"type": "integer", "minimum": 0, "maximum": 255},
    "summary": {
      "type": "object",
      "required": ["status", "findings_total", "findings_by_severity"],
      "properties": {
        "status": {"enum": ["pass", "warn", "fail", "noop", "error", "unsafe", "abort"]},
        "findings_total": {"type": "integer", "minimum": 0},
        "findings_by_severity": {
          "type": "object",
          "required": ["critical", "error", "warning", "info"],
          "properties": {
            "critical": {"type": "integer", "minimum": 0},
            "error": {"type": "integer", "minimum": 0},
            "warning": {"type": "integer", "minimum": 0},
            "info": {"type": "integer", "minimum": 0}
          }
        },
        "fail_on": {"enum": ["info", "warning", "error", "critical", "none"], "description": "Present when the tool filters: the lowest severity that makes the run fail."},
        "min_severity": {"enum": ["info", "warning", "error", "critical", "none"], "description": "Present when the tool filters: findings below it are counted but left out of findings[]."},
        "findings_hidden": {"type": "integer", "minimum": 0, "description": "Present when the tool filters: how many findings min_severity left out of findings[]."}
      }
    },
    "findings": {"type": "array", "items": {"$ref": "#/$defs/finding"}},
    "actions_taken": {"type": "array", "items": {"$ref": "#/$defs/action"}},
    "backup_dir": {"type": ["string", "null"]},
    "data": {"type": "object", "description": "Tool-specific detail block (lamboot-nvram, lamboot-inspect)."}
  },
  "$defs": {
    "finding": {
      "type": "object",
      "required": ["id", "category", "severity", "status", "title", "message", "context", "remediation"],
      "properties": {
        "id": {"type": "string", "minLength": 1},
        "category": {"type": "string"},
        "severity": {"enum": ["critical", "error", "warning", "info"]},
        "status": {"enum": ["pass", "warn", "fail", "skip"]},
        "title": {"type": "string"},
        "message": {"type": "string"},
        "context": {"type": "object"},
        "remediation": {"type": ["object", "null"], "properties": {
          "summary": {"type": "string"},
          "command": {"type": "string"},
          "doc_url": {"type": "string"},
          "action": {"type": "array", "items": {"type": "string"}, "minItems": 1, "description": "The fix as an argv a program can run without a shell; never sudo."},
          "risk": {"enum": ["safe", "moderate", "destructive"]}
        }}
      }
    },
    "action": {
      "type": "object",
      "required": ["action", "target", "result", "reversible", "backup_ref", "dry_run", "details"],
      "properties": {
        "action": {"type": "string"},
        "target": {"type": "string"},
        "result": {"enum": ["ok", "fail", "skipped", "abort"]},
        "reversible": {"type": "boolean"},
        "backup_ref": {"type": ["string", "null"]},
        "dry_run": {"type": "boolean"},
        "details": {"type": "object"}
      }
    }
  }
}
LAMBOOT_ENVELOPE_SCHEMA
# END EMBEDDED SCHEMA
}

# print_tool_schema TOOL: the envelope schema with TOOL's name in it: the title,
# the $id and "tool" fixed to TOOL, so a validator refuses another tool's
# document. Exit 1, nothing printed, when TOOL isn't a lowercase tool name.
print_tool_schema() {
    local tool="${1:-}" text from to
    [[ "$tool" =~ ^[a-z0-9][a-z0-9-]*$ ]] || return 1
    text=$(print_json_schema)
    from='"title": "lamboot-tools JSON envelope"'
    to="\"title\": \"$tool JSON envelope\""
    text="${text/"$from"/$to}"
    from='"$id": "urn:lamco:lamboot-tools:envelope:v1"'
    to="\"\$id\": \"urn:lamco:lamboot-tools:envelope:v1:$tool\""
    text="${text/"$from"/$to}"
    from='"tool": {"type": "string", "minLength": 1}'
    to="\"tool\": {\"const\": \"$tool\"}"
    text="${text/"$from"/$to}"
    printf '%s\n' "$text"
}

# ────────────────────────────────────────────────────────────────────────────
# Which loader is this file — the one answer
# ────────────────────────────────────────────────────────────────────────────

# The first component name in a PE file's .sbat section.
read -r -d '' _LAMBOOT_SBAT_PARSER <<'PYEOF' || true
import struct, sys
try:
    d = open(sys.argv[1], "rb").read(32 << 20)
    pe = struct.unpack_from("<I", d, 0x3c)[0]
    assert d[pe:pe + 4] == b"PE\0\0"
    count = struct.unpack_from("<H", d, pe + 6)[0]
    table = pe + 24 + struct.unpack_from("<H", d, pe + 20)[0]
    for i in range(count):
        name, vsize, _va, rsize, raw = struct.unpack_from("<8sIIII", d, table + 40 * i)
        if name.rstrip(b"\0") != b".sbat":
            continue
        text = d[raw:raw + (min(vsize, rsize) if vsize else rsize)].split(b"\0")[0]
        for line in text.decode("ascii", "replace").splitlines():
            part = line.split(",")[0].strip()
            if part and part != "sbat":
                print(part)
                break
        break
except Exception:
    pass
PYEOF

_lamboot_same_file() {
    local a b
    a=$(realpath -e -- "$1" 2>/dev/null) || return 1
    b=$(realpath -e -- "$2" 2>/dev/null) || return 1
    [[ "$a" == "$b" ]]
}

# lamboot_identify_loader FILE [ESP_MOUNT]: what an EFI binary is, judged by
# what is in it and never by the files beside it (a shim's helpers outlive the
# shim they came with). Prints "KIND<TAB>HOW<TAB>EVIDENCE" and always exits 0.
# KIND is shim, systemd-boot, lamboot, grub, refind, limine, windows or unknown (a valid
# answer, to be said as such). HOW is "sbat" (the component name in its .sbat
# section; needs python3), "strings" (text the loader carries, GRUB ahead of
# shim because GRUB carries shim_lock too), "hash" (identical bytes to a binary
# installed under its own name on ESP_MOUNT) or "none".
lamboot_identify_loader() {
    local f="${1:-}" esp="${2:-}" h fam cand c comp
    local -a cands
    if command -v python3 >/dev/null 2>&1; then
        comp=$(python3 -I -c "$_LAMBOOT_SBAT_PARSER" "$f" 2>/dev/null | head -n 1) || comp=""
        case "$comp" in
            lamboot*) printf 'lamboot\tsbat\t%s' "$comp"; return 0 ;;
            shim*)    printf 'shim\tsbat\t%s' "$comp"; return 0 ;;
            grub*)    printf 'grub\tsbat\t%s' "$comp"; return 0 ;;
            systemd*) printf 'systemd-boot\tsbat\t%s' "$comp"; return 0 ;;
            refind*)  printf 'refind\tsbat\t%s' "$comp"; return 0 ;;
        esac
    fi
    if grep -aqE 'LamBoot|lamboot' "$f" 2>/dev/null; then printf 'lamboot\tstrings\t'; return 0; fi
    if grep -aqE 'systemd-boot|systemd-stub' "$f" 2>/dev/null; then printf 'systemd-boot\tstrings\t'; return 0; fi
    if grep -aqE 'GRUB version|grub_main|grub_efi' "$f" 2>/dev/null; then printf 'grub\tstrings\t'; return 0; fi
    # Not a pipe: grep stops at its match, tr then ends with SIGPIPE, and pipefail
    # turned a shim that was found into one that wasn't.
    if grep -aqE 'MokManager|shim_lock|UEFI[_ ]Shim|mmx64\.efi' < <(tr -d '\0' < "$f" 2>/dev/null); then printf 'shim\tstrings\t'; return 0; fi
    if grep -aq 'rEFInd' "$f" 2>/dev/null; then printf 'refind\tstrings\t'; return 0; fi
    if grep -aqF 'limine:config:' "$f" 2>/dev/null; then printf 'limine\tstrings\t'; return 0; fi
    if grep -aqE 'Windows Boot Manager|bootmgfw|bootmgr\.efi' "$f" 2>/dev/null; then printf 'windows\tstrings\t'; return 0; fi
    h=$(sha256sum "$f" 2>/dev/null | cut -d' ' -f1)
    if [[ -n "$h" && -n "$esp" ]]; then
        for fam in shim systemd-boot lamboot grub refind; do
            case "$fam" in
                shim)         cands=("$esp"/EFI/*/shimx64.efi "$esp"/EFI/*/shimaa64.efi "$esp"/EFI/*/shim.efi) ;;
                systemd-boot) cands=("$esp"/EFI/systemd/systemd-bootx64.efi "$esp"/EFI/systemd/systemd-bootaa64.efi) ;;
                lamboot)      cands=("$esp"/EFI/LamBoot/lambootx64.efi "$esp"/EFI/LamBoot/lambootaa64.efi) ;;
                grub)         cands=("$esp"/EFI/*/grubx64.efi "$esp"/EFI/*/grubaa64.efi "$esp"/EFI/*/grub.efi) ;;
                refind)       cands=("$esp"/EFI/*/refind_x64.efi) ;;
            esac
            for cand in "${cands[@]}"; do
                [[ -f "$cand" ]] || continue
                _lamboot_same_file "$cand" "$f" && continue
                c=$(sha256sum "$cand" 2>/dev/null | cut -d' ' -f1)
                if [[ "$c" == "$h" ]]; then
                    printf '%s\thash\t%s' "$fam" "$cand"
                    return 0
                fi
            done
        done
    fi
    printf 'unknown\tnone\t'
}

# ────────────────────────────────────────────────────────────────────────────
# LamBoot health variables — the one reader and writer
# ────────────────────────────────────────────────────────────────────────────

readonly LAMBOOT_VENDOR_GUID="4c414d42-4f4f-5400-0000-000000000001"

# _lamboot_efivars_read_dir: where the two readers below look. A tool that wrote
# a VM's variables into a directory it made itself names it in
# LAMBOOT_EFIVARS_PRIVATE_DIR (set, never exported; honored for root too). The
# writers never use it.
_lamboot_efivars_read_dir() {
    if [[ "${LAMBOOT_EFIVARS_PRIVATE_DIR:-}" == /* ]]; then
        printf '%s' "${LAMBOOT_EFIVARS_PRIVATE_DIR%/}"
    else
        _lamboot_efivars_dir
    fi
}

# _lamboot_efivars_dir: where the variable files are: /sys/firmware/efi/efivars.
# A non-root run (a test) may point LAMBOOT_EFIVARS_DIR (absolute) at a scratch
# directory; root ignores it, so an inherited variable can't make a real run read
# or write LamBootState somewhere else.
_lamboot_efivars_dir() {
    if ! _lamboot_is_root && [[ "${LAMBOOT_EFIVARS_DIR:-}" == /* ]]; then
        printf '%s' "${LAMBOOT_EFIVARS_DIR%/}"
    else
        printf '/sys/firmware/efi/efivars'
    fi
}

# lamboot_efivar_stream FILE [OFFSET [LENGTH]]: the bytes of a variable file from
# OFFSET (default 4, the data behind the attribute word), LENGTH of them or all.
# The file is read as one stream from its start: efivarfs on some kernels (6.12
# on openSUSE Leap 16.0) can't seek, so `tail -c +5 FILE`, `od -j` or `dd skip=`
# on it fail or come back empty. Every read of a variable at an offset goes here.
lamboot_efivar_stream() {
    local f="${1:-}" off="${2:-4}" len="${3:-}"
    [[ -r "$f" ]] || return 1
    if [[ -z "$len" ]]; then
        cat -- "$f" 2>/dev/null | tail -c "+$((off + 1))"
    else
        # the rest is drained, so that no writer ends on a broken pipe
        cat -- "$f" 2>/dev/null | tail -c "+$((off + 1))" | { head -c "$len"; cat >/dev/null; }
    fi
}

# lamboot_efivar_byte FILE: the first data byte of a variable file, in decimal.
# Exit 1 with no output when it can't be read or holds no data.
lamboot_efivar_byte() {
    local v
    v=$(lamboot_efivar_stream "${1:-}" 4 1 | od -An -t u1 -v 2>/dev/null | tr -d ' \n') || return 1
    [[ "$v" =~ ^[0-9]+$ ]] || return 1
    printf '%s' "$v"
}

# lamboot_efivar_u8 NAME [GUID]: print the one-byte value of variable NAME (the
# byte after the 4-byte attribute word). GUID defaults to LamBoot's own;
# another one (the UEFI global namespace holds SecureBoot and SetupMode) is
# matched without regard to case. Reads /sys/firmware/efi/efivars
# (LAMBOOT_EFIVARS_DIR for a non-root test run). Exit 1 with no output when the name is not a plain
# identifier, the GUID is malformed, the variable is missing or unreadable, or
# it is shorter than 5 bytes: an unreadable state is never reported as 0.
lamboot_efivar_u8() {
    local name="${1:-}" guid="${2-$LAMBOOT_VENDOR_GUID}" dir f
    dir=$(_lamboot_efivars_read_dir)
    [[ "$name" =~ ^[A-Za-z][A-Za-z0-9]*$ ]] || return 1
    [[ "$guid" =~ ^[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}$ ]] || return 1
    f="$dir/$name-${guid,,}"
    lamboot_efivar_byte "$f"
}

# lamboot_efivar_global_u8 NAME: lamboot_efivar_u8 in the UEFI global namespace
# (SecureBoot, SetupMode).
lamboot_efivar_global_u8() {
    lamboot_efivar_u8 "${1:-}" 8be4df61-93ca-11d2-aa0d-00e098032b8c
}

# lamboot_running_version: X.Y.Z of the running LamBoot, from LamBootVersion (a
# packed little-endian u32: major << 16 | minor << 8 | patch). Exit 1, no
# output, when the variable is missing or shorter than 8 bytes.
lamboot_running_version() {
    local f b
    f="$(_lamboot_efivars_read_dir)/LamBootVersion-$LAMBOOT_VENDOR_GUID"
    [[ -r "$f" ]] || return 1
    b=$(lamboot_efivar_stream "$f" 4 4 | od -An -t u1 -v 2>/dev/null) || return 1
    # shellcheck disable=SC2086  # four numbers, split on purpose
    set -- $b
    [[ $# -eq 4 ]] || return 1
    printf '%d.%d.%d' $(( $3 + $4 * 256 )) "$2" "$1"
}

# lamboot_crash_threshold [ESP_MOUNT]: the crash-loop threshold LamBoot's core
# judges by: crash_threshold in EFI/LamBoot/policy.toml on the ESP, default 3
# (also when the file, the key or the value is unusable), never above 10, and
# 0 means the default. ESP_MOUNT defaults to the detected ESP.
lamboot_crash_threshold() {
    local esp="${1-}" pol t=""
    [[ -n "$esp" || $# -gt 0 ]] || esp=$(detect_esp 2>/dev/null || true)
    pol="$esp/EFI/LamBoot/policy.toml"
    [[ -n "$esp" && -r "$pol" ]] \
        && t=$(awk -F= '$1 ~ /^[[:space:]]*crash_threshold[[:space:]]*$/ { gsub(/[[:space:]"]/, "", $2); print $2; exit }' "$pol")
    [[ "$t" =~ ^[0-9]+$ ]] || t=3
    (( t > 10 )) && t=10
    (( t < 1 )) && t=3
    printf '%s' "$t"
}

# lamboot_cert_listed LIST...: one of mokutil's lists names LamBoot's certificate.
lamboot_cert_listed() {
    local list
    for list in "$@"; do
        [[ "$(mokutil "$list" 2>/dev/null)" != *"LamBoot Release Signing"* ]] || return 0
    done
    return 1
}

# Enrolled or in db. A request waiting for MokManager isn't: It is dropped when
# nobody presses a key there, and shim then refuses LamBoot.
lamboot_cert_trusted() { lamboot_cert_listed --list-enrolled --db; }

# ── The LamBoot on an ESP, and the boot entries that start it ─────────────
# Shared by lamboot-repair, which makes the entry, and lamboot-diagnose, which
# reports that it is missing.

# _ci_find DIR NAME: the entry of DIR called NAME, whatever its case (vfat
# doesn't care), or nothing.
_ci_find() {
    [[ -d "$1" ]] || return 0
    find -P "$1" -maxdepth 1 -iname "$2" -print -quit 2>/dev/null
}

# _ci_glob BASE PATTERN: entries BASE/PATTERN where * in PATTERN stands for one
# directory name, any case, one per line.
_ci_glob() {
    local base="$1" dirpat="$2" file="$3" d
    [[ -d "$base" ]] || return 0
    while IFS= read -r -d '' d; do
        [[ "$d" == *[[:cntrl:]]* ]] && continue
        local hit
        hit=$(_ci_find "$d" "$file")
        [[ -n "$hit" ]] && printf '%s\n' "$hit"
    done < <(find -P "$base" -mindepth 1 -maxdepth 1 -type d -iname "$dirpat" -print0 2>/dev/null | LC_ALL=C sort -z)
}

# lamboot_esp_shims ESP: each directory's shim under EFI/: shimx64.efi, or openSUSE's
# shim.efi where there's no shimx64.efi beside it.
lamboot_esp_shims() {
    local s esp="$1"
    _ci_glob "${esp}/EFI" '*' shimx64.efi
    while IFS= read -r s; do
        [[ -z "$s" || -n "$(_ci_find "$(dirname -- "$s")" shimx64.efi)" ]] || printf '%s\n' "$s"
    done < <(_ci_glob "${esp}/EFI" '*' shim.efi)
}

# lamboot_esp_arch ESP: x64 or aa64 for the LamBoot on the ESP; exit 1 without one.
lamboot_esp_arch() {
    local a
    for a in x64 aa64; do
        [[ -f "$1/EFI/LamBoot/lamboot${a}.efi" ]] && { printf '%s' "$a"; return 0; }
    done
    return 1
}

# lamboot_entry_loader ESP ARCH STATE: the path lamboot-install gives the entry: shim
# where it installed the shim chain, else LamBoot itself. With Secure Boot off a
# chain whose copy of LamBoot is stale is left over from an earlier install.
lamboot_entry_loader() {
    local a="$2" d="$1/EFI/LamBoot"
    if [[ -f "$d/shim${a}.efi" && -f "$d/grub${a}.efi" ]] \
       && { [[ "$3" == enabled ]] || cmp -s -- "$d/grub${a}.efi" "$d/lamboot${a}.efi"; }; then
        printf '%s' "\EFI\LamBoot\shim${a}.efi"
    else
        printf '%s' "\EFI\LamBoot\lamboot${a}.efi"
    fi
}

# lamboot_started_by LISTING ARCH PARTUUID: 0 when an entry of `efibootmgr -v`
# is LamBoot's (by its label, or by a loader path in EFI/LamBoot) and isn't on
# another partition.
lamboot_started_by() {
    local line low label uuid="${3,,}" a="$2" re='^Boot[0-9A-Fa-f]{4}[* ] (.*)$'
    while IFS= read -r line; do
        [[ "$line" =~ $re ]] || continue
        label="${BASH_REMATCH[1]%%$'\t'*}"
        low="${line,,}"
        [[ -z "$uuid" || "$low" != *",gpt,"* || "$low" == *",gpt,${uuid},"* ]] || continue
        [[ "$label" == LamBoot ]] && return 0
        [[ "$low" == *"\efi\lamboot\lamboot${a}.efi"* || "$low" == *"\efi\lamboot\shim${a}.efi"* \
           || "$low" == *"\efi\lamboot\grub${a}.efi"* ]] && return 0
    done <<< "$1"
    return 1
}

# lamboot_other_loader_ordered LISTING PARTUUID: 0 when an entry in BootOrder names a
# loader on the ESP other than the fallback, so the firmware starts that first.
lamboot_other_loader_ordered() {
    local line low order uuid="${2,,}"
    order=$(printf '%s\n' "$1" | awk '/^BootOrder:/ { print $2; exit }')
    while IFS= read -r line; do
        [[ "$line" =~ ^Boot([0-9A-Fa-f]{4})\* ]] || continue
        [[ ",${order^^}," == *",${BASH_REMATCH[1]^^},"* ]] || continue
        low="${line,,}"
        [[ -z "$uuid" || "$low" == *",gpt,${uuid},"* ]] || continue
        [[ "$low" == *"\efi\\"* && "$low" != *"\efi\boot\boot"* ]] && return 0
    done <<< "$1"
    return 1
}

# lamboot_refused STATE LOADER: 0 when Secure Boot is on (STATE is "enabled") and the certificate isn't
# where LOADER needs it (shim reads MOK and db, the firmware only db). A mokutil
# that is missing or doesn't answer lists nothing.
lamboot_refused() {
    [[ "$1" == enabled ]] || return 1
    if [[ "$2" == *'\shim'* ]]; then ! lamboot_cert_trusted; else ! lamboot_cert_listed --db; fi
}

# lamboot_enroll_text ESP LOADER: how the certificate gets enrolled.
lamboot_enroll_text() {
    local request="Run sudo mokutil --import $1/EFI/LamBoot/db.der"
    if [[ "$2" != *'\shim'* ]]; then
        printf "Enroll LamBoot's certificate (%s) in firmware db, or switch Secure Boot off; then run sudo lamboot-repair again, which puts LamBoot first." "$1/EFI/LamBoot/db.der"
        return 0
    fi
    ! lamboot_cert_listed --list-new || request="The enrollment request is waiting"
    printf '%s. Then start LamBoot once (sudo efibootmgr --bootnext with its entry'\''s number), reboot, press a key within 10 seconds at the MokManager screen and enroll the key; then run sudo lamboot-repair again, which puts LamBoot first. A missed screen drops the request: Run the commands again.' "$request"
}

# lamboot_fallback_is_lamboot ESP STATE: 0 when the fallback loader is LamBoot
# itself and stays so: no shim on the ESP and Secure Boot not on, either of
# which would have a repair put shim there.
lamboot_fallback_is_lamboot() {
    local fb s
    [[ "$2" != enabled ]] || return 1
    fb=$(_ci_find "$1/EFI/BOOT" BOOTX64.EFI)
    [[ -n "$fb" && "$(lamboot_identify_loader "$fb" "$1" | cut -f1)" == lamboot ]] || return 1
    while IFS= read -r s; do
        s=$(dirname -- "$s"); s="${s##*/}"
        [[ -z "$s" || "${s,,}" == boot || "$s" == . ]] || return 1
    done < <(lamboot_esp_shims "$1")
}

# The mark lamboot-repair leaves where it held LamBoot's first place back.
LAMBOOT_HELD_MARK="held by lamboot-repair"
lamboot_no_default_path() { lamboot_etc_path "/etc/lamboot/no-make-default"; }
lamboot_default_is_held() { [[ "$(head -n 1 "$(lamboot_no_default_path)" 2>/dev/null)" == "$LAMBOOT_HELD_MARK" ]]; }

# lamboot_boot_state: print "<code> <name>" for LamBootState (0 Fresh,
# 1 Booting, 2 BootedOK, 3 CrashLoop, anything else Unknown). Exit 1, no
# output, when the variable cannot be read.
lamboot_boot_state() {
    local code
    code=$(lamboot_efivar_u8 LamBootState) || return 1
    case "$code" in
        0) printf '0 Fresh' ;;
        1) printf '1 Booting' ;;
        2) printf '2 BootedOK' ;;
        3) printf '3 CrashLoop' ;;
        *) printf '%s Unknown' "$code" ;;
    esac
}

# lamboot_crash_count: print LamBootCrashCount. Exit 1 when unreadable.
lamboot_crash_count() {
    lamboot_efivar_u8 LamBootCrashCount
}

# _lamboot_efivar_write_u8 NAME VALUE: write attributes 0x07 and one byte.
# efivarfs keeps variables immutable, so the flag is cleared first. Honors
# --dry-run. Exit 1 when the write fails.
_lamboot_efivar_write_u8() {
    local name="$1" val="$2" f
    [[ "$name" =~ ^[A-Za-z][A-Za-z0-9]*$ && "$val" =~ ^[0-9]+$ ]] && (( val <= 255 )) || return 1
    f="$(_lamboot_efivars_dir)/$name-$LAMBOOT_VENDOR_GUID"
    if [[ $LAMBOOT_DRY_RUN -eq 1 ]]; then
        printf 'DRY-RUN: would write %s=%s to %s\n' "$name" "$val" "$f" >&2
        return 0
    fi
    chattr -i -- "$f" 2>/dev/null || true
    # shellcheck disable=SC2059  # the format is the byte escape being built
    printf "\\x07\\x00\\x00\\x00\\x$(printf '%02x' "$val")" > "$f"
}

# lamboot_boot_health_reset: set LamBootState to BootedOK (2) AND
# LamBootCrashCount to 0. Resetting only the state leaves the counter that
# core reads for its crash-loop decision. Caller checks root and the lock.
# Exit 1 when either write fails.
lamboot_boot_health_reset() {
    _lamboot_efivar_write_u8 LamBootState 2 && _lamboot_efivar_write_u8 LamBootCrashCount 0
}

# ────────────────────────────────────────────────────────────────────────────
# Offline mode — loopback / NBD setup for operating on disk images
# ────────────────────────────────────────────────────────────────────────────

# _offline_publish_root: expose the detected offline root as
# LAMBOOT_OFFLINE_MOUNT for the capcheck bridge (empty when none was found).
_offline_publish_root() {
    LAMBOOT_OFFLINE_MOUNT="${LAMBOOT_OFFLINE_ROOT:-}"
}

# _lamboot_is_block PATH: a seam, so tests can stand in for a block device.
_lamboot_is_block() {
    [[ -b "$1" ]]
}

# _lamboot_device_size PATH: the size in bytes of a block device (or, for the
# test seam, a file). Exit 1 when it can't be read.
_lamboot_device_size() {
    local n=""
    if [[ -b "$1" ]]; then
        if command -v blockdev >/dev/null 2>&1; then n=$(blockdev --getsize64 -- "$1" 2>/dev/null)
        else n=$(lsblk -bdnr -o SIZE -- "$1" 2>/dev/null | head -n 1); fi
    else
        n=$(stat -c %s -- "$1" 2>/dev/null)
    fi
    [[ "$n" =~ ^[0-9]+$ ]] || return 1
    printf '%s' "$n"
}

# is_qcow_image FILE: read from the qcow magic, because a minimal install has no
# `file` and a qcow2 image taken for a raw one is attached as garbage.
is_qcow_image() {
    local magic
    magic=$(head -c 4 -- "$1" 2>/dev/null | od -An -tx1 | tr -d ' \n') || magic=""
    [[ "$magic" == 514649fb ]] || [[ "$(file -b "$1" 2>/dev/null)" == *[Qq][Cc][Oo][Ww]* ]]
}

_offline_is_block() {
    _lamboot_is_block "$1"
}

# _offline_needs_loop DEVICE: a block device that holds a partition table but
# has no partition devices, as an LVM volume does.
_offline_needs_loop() {
    local types table
    types=$(lsblk -lnpo TYPE "$1" 2>/dev/null) || return 1
    ! grep -qx part <<< "$types" || return 1
    table=$(blkid -p -o value -s PTTYPE "$1" 2>/dev/null) || return 1
    [[ -n "$table" ]]
}

# _offline_in_use TARGET: what else on this machine has the disk or image, in
# words, or nothing. A running VM holds its disk open; the host can have it
# mounted, or have built LVM, RAID or dm-crypt on it.
_offline_in_use() {
    local real pid name type mnt first=1
    real=$(readlink -f -- "$1") || return 0
    # The shell's own test, because find -samefile holds the file open itself.
    local fd
    for fd in /proc/[0-9]*/fd/*; do
        [[ "$fd" -ef "$real" ]] || continue
        pid=${fd#/proc/}
        pid=${pid%%/*}
        printf 'process %s (%s) has it open' "$pid" "$(cat "/proc/$pid/comm" 2>/dev/null)"
        return 0
    done
    # A loop device over it shows neither as a holder nor in lsblk.
    for fd in /sys/block/loop*/loop/backing_file; do
        [[ -r "$fd" && "$(<"$fd")" -ef "$real" ]] || continue
        name=${fd%/loop/backing_file}
        printf 'it is attached as /dev/%s' "${name##*/}"
        return 0
    done
    _offline_is_block "$1" || return 0
    while read -r name type mnt; do
        if [[ -n "$mnt" ]]; then
            printf '%s is mounted at %s' "$name" "$mnt"
            return 0
        fi
        if (( ! first )); then
            case "$type" in
                lvm|crypt|dm|mpath|md|raid*)
                    printf 'the host has the %s device %s on it' "$type" "$name"
                    return 0 ;;
            esac
        fi
        first=0
    done < <(lsblk -nrpo NAME,TYPE,MOUNTPOINT "$real" 2>/dev/null)
    return 0
}

# offline_target_check TARGET: refuse before anything is attached. A target that
# isn't there, isn't a block device or an image file, or can't be read is exit 4
# (EXIT_UNSAFE), never a reason to scan the host instead.
offline_target_check() {
    local target="${1:-}"
    [[ -n "$target" && -e "$target" ]] || die_unsafe "offline target ${target:-(none given)} does not exist"
    if ! _offline_is_block "$target" && [[ ! -f "$target" ]]; then
        die_unsafe "offline target $target is neither a block device nor an image file"
    fi
    [[ -r "$target" ]] || die_unsafe "offline target $target can't be read by $(id -un); run as root"
}

# _offline_plan DISK MODE: the DRY-RUN lines for an offline_setup that attaches
# nothing: what would be attached, how, and what would be mounted.
_offline_plan() {
    local disk="$1" mode="$2" how="read-only" esp_how="read-only" root_how="read-only" kind="a loop device (losetup --partscan)"
    case "$mode" in
        rw)     how="read-write"; esp_how="read-write"; root_how="read-write" ;;
        rw-esp) how="read-write"; esp_how="read-write" ;;
    esac
    if [[ -f "$disk" ]] && is_qcow_image "$disk"; then
        kind="an NBD device (qemu-nbd --connect)"
    elif _offline_is_block "$disk"; then
        kind="itself, as a block device"
        _offline_needs_loop "$disk" && kind="a loop device over it (losetup --partscan): It has no partition devices"
    fi
    printf 'DRY-RUN: would attach %s %s through %s\n' "$disk" "$how" "$kind" >&2
    printf 'DRY-RUN: would mount its ESP (vfat) %s and its root filesystem (ext2/3/4, btrfs, xfs) %s below a private directory\n' \
        "$esp_how" "$root_how" >&2
}

# _lamboot_has_os DIR: DIR is the top of a Linux root filesystem.
_lamboot_has_os() {
    [[ -f "$1/etc/os-release" || -f "$1/etc/fstab" || -f "$1/usr/lib/os-release" && -d "$1/etc" ]]
}

# _lamboot_fstab_root_subvol FSTAB: the subvol= (else subvolid=) option of the
# btrfs line for /; nothing when there is none.
_lamboot_fstab_root_subvol() {
    awk '$1 !~ /^#/ && $2 == "/" && $3 == "btrfs" {
        n = split($4, o, ",")
        for (i = 1; i <= n; i++) if (o[i] ~ /^subvol=/) { print o[i]; exit }
        for (i = 1; i <= n; i++) if (o[i] ~ /^subvolid=/) { print o[i]; exit }
        exit
    }' "$1" 2>/dev/null
}

# lamboot_mount_root PART DIR OPTIONS FSTYPE: mounts PART's Linux root on DIR.
# On btrfs that is the subvolume its own fstab names for /, and the default
# subvolume when it names none. LAMBOOT_ROOT_SUBVOL is the option used ("" for
# the default). 0 mounted; 1 not a root filesystem; 2 btrfs holding an fstab,
# or subvolumes, from which the root can't be told. On 1 and 2 nothing stays
# mounted.
LAMBOOT_ROOT_SUBVOL=""
lamboot_mount_root() {
    local part="$1" dir="$2" opts="$3" fstype="$4" f sel="" s seen=0 default=0
    LAMBOOT_ROOT_SUBVOL=""
    mount -o "$opts" "$part" "$dir" 2>/dev/null || return 1
    if [[ "$fstype" != btrfs ]]; then
        _lamboot_has_os "$dir" && return 0
        umount "$dir" 2>/dev/null || true
        return 1
    fi
    if _lamboot_has_os "$dir"; then
        default=1
        sel=$(_lamboot_fstab_root_subvol "$dir/etc/fstab")
        [[ -n "$sel" ]] || return 0
    else
        # A top-level default subvolume: the root is one of those below it, and
        # its own fstab says which.
        for f in "$dir"/*/etc/fstab; do
            [[ -f "$f" ]] || continue
            seen=1
            s=$(_lamboot_fstab_root_subvol "$f")
            [[ -n "$s" ]] || continue
            s="${s/subvol=\//subvol=}"
            if [[ -n "$sel" && "$s" != "$sel" ]]; then
                umount "$dir" 2>/dev/null || true
                return 2
            fi
            sel="$s"
        done
    fi
    umount "$dir" 2>/dev/null || true
    if [[ -z "$sel" ]]; then
        [[ $seen -eq 1 ]] && return 2
        return 1
    fi
    if mount -o "$opts,$sel" "$part" "$dir" 2>/dev/null; then
        if _lamboot_has_os "$dir"; then
            LAMBOOT_ROOT_SUBVOL="$sel"
            return 0
        fi
        umount "$dir" 2>/dev/null || true
    fi
    verbose "btrfs on $part: the fstab names $sel for /, which holds no system (default subvolume had one: $default)"
    return 2
}

# offline_setup DISK [MODE]: attach an image or disk and mount its ESP and root
# filesystem below a private directory (LAMBOOT_OFFLINE_ESP and _ROOT). MODE:
#   ro       read-only attach and mounts (the default; what it always did)
#   inspect  the same as ro, and the one mode that attaches under --dry-run
#   rw       attach writable, mount the ESP and the root read-write
#   rw-esp   attach writable, mount the ESP read-write and the root read-only
# Under --dry-run it prints what it would attach and mount and changes nothing,
# then ends the run with exit 3: the caller can't be given a mounted target it
# would otherwise read, and falling back to the host's own ESP is never an
# answer. A read-only look under --dry-run is the inspect mode, which a tool
# declared read-only (lamboot_declare_readonly) and --suggest-next-command get
# without asking. rw and rw-esp are never attached under --dry-run, and a block
# device that holds the running system (or can't be told apart from it) is
# refused for them with exit 4.
offline_setup() {
    local disk="${1:-}" mode="${2:-ro}"
    [[ -n "$disk" ]] || die "offline_setup: disk argument required"
    case "$mode" in
        ro|rw|rw-esp|inspect) ;;
        *) die_usage "offline_setup: unknown mode '$mode' (ro, inspect, rw or rw-esp)" ;;
    esac
    require_root

    local want_rw=0
    [[ "$mode" == rw || "$mode" == rw-esp ]] && want_rw=1

    local in_use
    in_use=$(_offline_in_use "$disk")
    if [[ -n "$in_use" ]]; then
        (( ! want_rw )) || die_unsafe "refusing to write to $disk: $in_use. Stop the VM or release it first."
        warn "$disk is in use ($in_use); it is only read here, what is read can be out of date, and a run that writes to it is refused"
    fi

    if [[ $LAMBOOT_DRY_RUN -eq 1 ]]; then
        local looks=0
        if (( ! want_rw )) && { [[ "$mode" == inspect ]] || (( LAMBOOT_READONLY_TOOL )) || (( LAMBOOT_SUGGEST_NEXT )); }; then
            looks=1
        fi
        if (( ! looks )); then
            _offline_plan "$disk" "$mode"
            LAMBOOT_OFFLINE_PLANNED=1
            die_noop "--dry-run attaches and mounts nothing, so $disk was not opened and no plan can be drawn from its contents; run without --dry-run to look inside it"
        fi
    fi

    if (( want_rw )) && _offline_is_block "$disk"; then
        local rc=0
        disk_backs_path "$disk" / || rc=$?
        case "$rc" in
            0) die_unsafe "refusing to attach $disk read-write: it holds the running system" ;;
            1) ;;
            *) die_unsafe "refusing to attach $disk read-write: can't tell whether it holds the running system" ;;
        esac
    fi

    local ro_opt="--read-only" esp_opt="ro" root_opt="ro"
    case "$mode" in
        rw)     ro_opt=""; esp_opt="rw"; root_opt="rw" ;;
        rw-esp) ro_opt=""; esp_opt="rw" ;;
    esac
    LAMBOOT_OFFLINE_MODE="$mode"

    local qcow=0
    if ! _offline_is_block "$disk" && [[ -f "$disk" ]] && is_qcow_image "$disk"; then
        qcow=1
    fi

    # Registered before anything is attached or mounted, so that a signal at any
    # point later releases it.
    LAMBOOT_OFFLINE_ACTIVE=1
    lamboot_on_exit offline_teardown

    if _offline_is_block "$disk" && ! _offline_needs_loop "$disk"; then
        LAMBOOT_OFFLINE_LOOP_DEV="$disk"
        verbose "offline: using block device $disk directly"
    elif (( qcow )); then
        require_tool qemu-nbd "install qemu-utils (Debian/Ubuntu) or qemu-img (Fedora)"
        modprobe nbd max_part=16 2>/dev/null || true
        local nbd i
        for i in 0 1 2 3 4 5 6 7; do
            if [[ ! -e "/sys/block/nbd${i}/pid" ]] || [[ -z "$(cat "/sys/block/nbd${i}/pid" 2>/dev/null || true)" ]]; then
                nbd="/dev/nbd${i}"
                break
            fi
        done
        [[ -n "${nbd:-}" ]] || die "no free NBD device available"
        LAMBOOT_OFFLINE_NBD_DEV="$nbd"
        LAMBOOT_OFFLINE_LOOP_DEV="$nbd"
        qemu-nbd --connect="$nbd" ${ro_opt:+"$ro_opt"} "$disk" \
            || { LAMBOOT_OFFLINE_NBD_DEV=""; die "qemu-nbd can't attach $disk"; }
        sleep 1
        reread_partitions "$nbd"
    elif _offline_is_block "$disk" || [[ -f "$disk" ]]; then
        require_tool losetup "install util-linux"
        local loop
        loop=$(losetup --find --show ${ro_opt:+"$ro_opt"} --partscan "$disk") \
            || die "losetup failed for $disk"
        LAMBOOT_OFFLINE_LOOP_DEV="$loop"
        LAMBOOT_OFFLINE_OWN_LOOP="$loop"
        sleep 1
        reread_partitions "$loop"
    else
        die "offline_setup: $disk is neither a block device nor a file"
    fi

    local mount_base
    make_temp_dir mount_base offline || die "cannot create a private directory for the offline mounts"
    LAMBOOT_OFFLINE_MOUNT_BASE="$mount_base"

    # Enumerate partitions via lsblk so every naming convention works:
    # loop/nbd `p1`, nvme/zvol `-part1`, plain `sdX1`. Glob-based detection
    # previously missed zvol `-partN` entirely, silently falling through.
    local esp_found="" esp_dev="" root_found="" root_dev=""
    local parts line
    parts=$(lsblk -lnpo NAME,FSTYPE "$LAMBOOT_OFFLINE_LOOP_DEV" 2>/dev/null | tail -n +2)
    while IFS= read -r line; do
        [[ -z "$line" ]] && continue
        local part fstype
        part=$(printf '%s\n' "$line" | awk '{print $1}')
        fstype=$(printf '%s\n' "$line" | awk '{print $2}')
        _offline_is_block "$part" || continue
        case "$fstype" in
            vfat)
                if [[ -z "$esp_found" ]]; then
                    local mp="$mount_base/esp"
                    mkdir -p "$mp"
                    if mount -o "$esp_opt" "$part" "$mp" 2>/dev/null; then
                        if [[ -d "$mp/EFI" ]]; then
                            esp_found="$mp"; esp_dev="$part"
                        else
                            umount "$mp"
                        fi
                    fi
                fi
                ;;
            ext2|ext3|ext4|btrfs|xfs)
                if [[ -z "$root_found" ]]; then
                    local mp="$mount_base/root" mrc=0
                    mkdir -p "$mp"
                    lamboot_mount_root "$part" "$mp" "$root_opt" "$fstype" || mrc=$?
                    case "$mrc" in
                        0) root_found="$mp"; root_dev="$part" ;;
                        2) warn "$part is btrfs and its root subvolume can't be told from its fstab files; not using it" ;;
                    esac
                fi
                ;;
        esac
    done <<< "$parts"

    LAMBOOT_OFFLINE_ESP="$esp_found"
    LAMBOOT_OFFLINE_ROOT="$root_found"
    LAMBOOT_OFFLINE_NO_ROOT=""
    if [[ -z "$root_found" ]]; then
        LAMBOOT_OFFLINE_NO_ROOT="no root filesystem was found on the target"
        if grep -qE 'LVM2_member|crypto_LUKS' <<< "$parts"; then
            LAMBOOT_OFFLINE_NO_ROOT="its root filesystem is inside LVM or encryption, which --offline doesn't open"
        fi
    fi
    LAMBOOT_OFFLINE_ESP_DEV="$esp_dev"
    LAMBOOT_OFFLINE_ROOT_DEV="$root_dev"
    _offline_publish_root

    [[ -n "$esp_found" ]] && verbose "offline ESP detected at $esp_found"
    [[ -n "$root_found" ]] && verbose "offline rootfs detected at $root_found"

    # Refuse to silently fall back to host-ESP detection when the caller
    # explicitly asked for offline mode. `detect_esp` honours LAMBOOT_OFFLINE_*,
    # but only when both ACTIVE=1 and ESP is non-empty — so an empty ESP here
    # would cause the tool to scan the host's `/boot/efi` instead. Fail loud.
    if [[ -z "$esp_found" ]]; then
        die "offline_setup: no vfat ESP found on $disk (partitions: $(printf '%s' "$parts" | awk '{printf "%s(%s) ", $1, ($2?$2:"-")}'))"
    fi
}

# offline_release_loop: detaches the loop device this run attached, and only
# that one: A /dev/loopN the user passed stays as it was.
offline_release_loop() {
    [[ -n "$LAMBOOT_OFFLINE_OWN_LOOP" ]] || return 0
    losetup --detach "$LAMBOOT_OFFLINE_OWN_LOOP" 2>/dev/null || true
    LAMBOOT_OFFLINE_OWN_LOOP=""
}

# _offline_release_holders DEVICE: deactivates what the host built on a device
# this run attached, as its udev rules do with a guest's LVM volume group.
# Nothing was on the device before this run, so all of it came from here.
_offline_release_holders() {
    local dev="$1" name type try
    local -a built
    command -v udevadm >/dev/null 2>&1 && udevadm settle --timeout=10 2>/dev/null
    for try in 1 2 3 4 5; do
        built=()
        while read -r name type; do
            case "$type" in
                lvm|crypt|dm|mpath|md|raid*) built=("$name" ${built[@]+"${built[@]}"}) ;;
            esac
        done < <(lsblk -nrpo NAME,TYPE "$dev" 2>/dev/null)
        (( ${#built[@]} )) || return 0
        for name in "${built[@]}"; do
            case "$name" in
                /dev/md*) mdadm --stop "$name" >/dev/null 2>&1 ;;
                *) dmsetup remove "$name" >/dev/null 2>&1 ;;
            esac
        done
        sleep 1
    done
    warn "$dev still has ${built[*]} on it; release it by hand before the disk is used"
}

offline_teardown() {
    [[ $LAMBOOT_OFFLINE_ACTIVE -eq 1 ]] || return 0

    # Tear down chroot scaffolding first if we set it up (idempotent —
    # offline_chroot_teardown is a no-op when no chroot is active).
    offline_chroot_teardown

    # By directory: A signal during offline_setup leaves mounts that no
    # variable names yet.
    local dir
    for dir in "$LAMBOOT_OFFLINE_ESP" "$LAMBOOT_OFFLINE_ROOT" \
        ${LAMBOOT_OFFLINE_MOUNT_BASE:+"$LAMBOOT_OFFLINE_MOUNT_BASE/esp" "$LAMBOOT_OFFLINE_MOUNT_BASE/root"}; do
        [[ -z "$dir" ]] || umount "$dir" 2>/dev/null || true
    done

    # A writable session flushes before the device goes away, so a write the
    # kernel still holds reaches the image.
    case "$LAMBOOT_OFFLINE_MODE" in rw|rw-esp) sync ;; esac

    local attached="${LAMBOOT_OFFLINE_NBD_DEV:-$LAMBOOT_OFFLINE_OWN_LOOP}"
    [[ -z "$attached" ]] || _offline_release_holders "$attached"

    if [[ -n "$LAMBOOT_OFFLINE_NBD_DEV" ]]; then
        qemu-nbd --disconnect "$LAMBOOT_OFFLINE_NBD_DEV" >/dev/null 2>&1 || true
    else
        offline_release_loop
    fi

    # rmdir only: it refuses a directory that still has content, so a mount
    # that did not come off is never deleted through.
    if [[ -n "$LAMBOOT_OFFLINE_MOUNT_BASE" ]]; then
        rmdir -- "$LAMBOOT_OFFLINE_MOUNT_BASE/esp" "$LAMBOOT_OFFLINE_MOUNT_BASE/root" 2>/dev/null || true
        rmdir -- "$LAMBOOT_OFFLINE_MOUNT_BASE" 2>/dev/null || true
        LAMBOOT_OFFLINE_MOUNT_BASE=""
    fi
    LAMBOOT_OFFLINE_MOUNT=""

    LAMBOOT_OFFLINE_ACTIVE=0
    LAMBOOT_OFFLINE_MODE=""
    LAMBOOT_OFFLINE_ESP_DEV=""
    LAMBOOT_OFFLINE_ROOT_DEV=""
}

# ────────────────────────────────────────────────────────────────────────────
# Offline chroot — bind /dev/proc/sys, mount ESP at /efi or /boot/efi inside
# the rootfs, and remount rootfs rw so commands like kernel-install or
# bootctl can write boot entries. Used by lamboot-repair --apply for BLS
# regeneration when the offline diagnose finds zero entries.
# ────────────────────────────────────────────────────────────────────────────

LAMBOOT_OFFLINE_CHROOT_ACTIVE=0
LAMBOOT_OFFLINE_CHROOT_BINDS=()

offline_chroot_setup() {
    [[ $LAMBOOT_OFFLINE_ACTIVE -eq 1 ]] || die "offline_chroot_setup: offline mode not active"
    [[ -n "$LAMBOOT_OFFLINE_ROOT" ]] || die "offline_chroot_setup: no rootfs detected on offline disk"
    [[ -n "$LAMBOOT_OFFLINE_ESP" ]]  || die "offline_chroot_setup: no ESP detected on offline disk"
    [[ $LAMBOOT_OFFLINE_CHROOT_ACTIVE -eq 1 ]] && return 0

    require_root

    # Remount rootfs rw so kernel-install / bootctl can write under /boot etc.
    if ! mount -o remount,rw "$LAMBOOT_OFFLINE_ROOT" 2>/dev/null; then
        die "offline_chroot_setup: could not remount $LAMBOOT_OFFLINE_ROOT rw"
    fi
    # Same for ESP — kernel-install writes BLS entries to /loader/entries/
    # which lives on the ESP (when ESP is mounted at /efi or /boot/efi).
    if ! mount -o remount,rw "$LAMBOOT_OFFLINE_ESP" 2>/dev/null; then
        warn "offline_chroot_setup: could not remount $LAMBOOT_OFFLINE_ESP rw — kernel-install writes may fail"
    fi

    # Bind /dev /proc /sys /run into the chroot. /run is needed because
    # systemd-tmpfiles + some kernel-install plugins probe /run/host or
    # /run/systemd. /sys/firmware/efi is intentionally NOT bound — the
    # chroot is a disk image, not the host's UEFI environment.
    local mp
    for mp in dev proc sys run; do
        local target="${LAMBOOT_OFFLINE_ROOT}/${mp}"
        mkdir -p "$target"
        if mount --bind "/${mp}" "$target" 2>/dev/null; then
            LAMBOOT_OFFLINE_CHROOT_BINDS+=("$target")
        else
            warn "offline_chroot_setup: bind /${mp} -> $target failed"
        fi
    done

    # Bind the ESP into the rootfs at /efi or /boot/efi (whichever the
    # rootfs's fstab references — we picked these from check_fstab_esp's
    # offline-mode behavior). Try /efi first (systemd convention), then
    # /boot/efi (older convention). If both exist in the rootfs we prefer
    # /efi.
    local esp_inside=""
    if [[ -d "${LAMBOOT_OFFLINE_ROOT}/efi" ]]; then
        esp_inside="${LAMBOOT_OFFLINE_ROOT}/efi"
    elif [[ -d "${LAMBOOT_OFFLINE_ROOT}/boot/efi" ]]; then
        esp_inside="${LAMBOOT_OFFLINE_ROOT}/boot/efi"
    fi
    if [[ -n "$esp_inside" ]]; then
        if mount --bind "$LAMBOOT_OFFLINE_ESP" "$esp_inside" 2>/dev/null; then
            LAMBOOT_OFFLINE_CHROOT_BINDS+=("$esp_inside")
        else
            warn "offline_chroot_setup: bind ESP -> $esp_inside failed"
        fi
    else
        warn "offline_chroot_setup: rootfs has neither /efi nor /boot/efi — kernel-install may not find the ESP"
    fi

    LAMBOOT_OFFLINE_CHROOT_ACTIVE=1
}

offline_chroot_teardown() {
    [[ $LAMBOOT_OFFLINE_CHROOT_ACTIVE -eq 1 ]] || return 0

    # Unmount in reverse order. Use lazy unmount as a fallback for binds
    # that something inside the chroot may have re-bind-mounted.
    local i
    for ((i=${#LAMBOOT_OFFLINE_CHROOT_BINDS[@]}-1; i>=0; i--)); do
        local target="${LAMBOOT_OFFLINE_CHROOT_BINDS[$i]}"
        umount "$target" 2>/dev/null || umount -l "$target" 2>/dev/null || true
    done
    LAMBOOT_OFFLINE_CHROOT_BINDS=()

    # Remount rootfs+ESP back to ro so the rest of the offline session
    # behaves as if the chroot never happened.
    [[ -n "$LAMBOOT_OFFLINE_ROOT" ]] && mount -o remount,ro "$LAMBOOT_OFFLINE_ROOT" 2>/dev/null || true
    [[ -n "$LAMBOOT_OFFLINE_ESP" ]]  && mount -o remount,ro "$LAMBOOT_OFFLINE_ESP" 2>/dev/null || true

    LAMBOOT_OFFLINE_CHROOT_ACTIVE=0
}

# Run a command inside the offline chroot. Setup is idempotent so this can
# be called multiple times in a session; teardown happens at offline_teardown
# time (i.e., process exit via the existing trap).
offline_chroot_run() {
    [[ -n "$1" ]] || die "offline_chroot_run: command required"
    offline_chroot_setup
    chroot "$LAMBOOT_OFFLINE_ROOT" /bin/sh -c "$*"
}

# Inspect chroot for a binary on its PATH. Returns 0 if found, 1 otherwise.
offline_chroot_has_command() {
    [[ $LAMBOOT_OFFLINE_ACTIVE -eq 1 ]] || return 1
    [[ -n "$LAMBOOT_OFFLINE_ROOT" ]] || return 1
    local cmd="$1"
    local p
    for p in usr/bin usr/sbin bin sbin usr/local/bin usr/local/sbin; do
        [[ -x "${LAMBOOT_OFFLINE_ROOT}/${p}/${cmd}" ]] && return 0
    done
    return 1
}

# ────────────────────────────────────────────────────────────────────────────
# Common flag parsing — tools opt in; returns consumed arg count to the caller
# ────────────────────────────────────────────────────────────────────────────

# need_value "$@": call it as the first statement of a value-taking option's
# branch, with the option still at $1. Dies with exit 1 ("OPTION needs a value")
# when no word follows, so `shift 2` can never fail and loop forever. An empty
# string counts as a value.
need_value() {
    if [[ $# -lt 2 ]]; then
        die_usage "${1:-option} needs a value"
    fi
}

# lamboot_declare_readonly: call once, before the options are parsed, in a tool
# that never changes anything (diagnose). --force, --yes, -y and --auto then
# print a warning that they have no effect, instead of being accepted without
# a word; the flags still work as before, so no run changes. --dry-run is true
# of every tool and stays silent.
lamboot_declare_readonly() {
    LAMBOOT_READONLY_TOOL=1
}

# _readonly_flag_notice FLAG: the warning for a flag a read-only tool ignores.
_readonly_flag_notice() {
    (( LAMBOOT_READONLY_TOOL )) || return 0
    warn "$LAMBOOT_TOOL_NAME makes no changes: $1 has no effect"
}

# parse_common_flag FLAG: consume one common flag if FLAG is one. Return codes:
# 0 not a common flag, 1 consumed (shift 1), 2 --help, 3 --version,
# 5 --offline (the tool reads its DISK argument), 6 a bare "--" (end of
# options: the tool stops parsing and keeps the rest as positional words),
# 8 --backup-dir (the tool reads its DIR argument into LAMBOOT_BACKUP_DIR_OPT).
# --json-schema prints the
# envelope schema and exits 0 here, so a tool that has not been updated still
# answers it correctly (the old rc 4 branch in a tool is dead code).
parse_common_flag() {
    case "$1" in
        --help|-h)    return 2 ;;
        --version)    return 3 ;;
        --json-schema)
            if [[ "$LAMBOOT_TOOL_NAME" != "unknown-tool" ]]; then
                print_tool_schema "$LAMBOOT_TOOL_NAME" 2>/dev/null || print_json_schema
            else
                print_json_schema
            fi
            exit 0 ;;
        --dump-registry|--dump-registry=json|--dump-registry=records)
            _lamboot_dump_registry "${1#--dump-registry}"; exit $? ;;
        --json)       LAMBOOT_JSON=1; return 1 ;;
        --verbose|-v) LAMBOOT_VERBOSE=1; return 1 ;;
        --quiet|-q)   LAMBOOT_QUIET=1; return 1 ;;
        --no-color)   LAMBOOT_NO_COLOR=1
                      LAMBOOT_COLOR_ERROR=""
                      LAMBOOT_COLOR_WARN=""
                      LAMBOOT_COLOR_OK=""
                      LAMBOOT_COLOR_INFO=""
                      LAMBOOT_COLOR_RESET=""
                      return 1 ;;
        --dry-run)    LAMBOOT_DRY_RUN=1; return 1 ;;
        --yes|-y)     _readonly_flag_notice "$1"; LAMBOOT_YES=1; LAMBOOT_YES_EXPLICIT=1; return 1 ;;
        --force)      _readonly_flag_notice "$1"; LAMBOOT_FORCE=1; return 1 ;;
        --auto)       _readonly_flag_notice "$1"
                      LAMBOOT_AUTO=1
                      LAMBOOT_YES=1
                      return 1 ;;
        --offline)    return 5 ;;
        --)           return 6 ;;
        --backup-dir) return 8 ;;
        # The suggestion is a read-only answer, so a tool that changes things
        # must not do so while producing it.
        --suggest-next-command) LAMBOOT_SUGGEST_NEXT=1; LAMBOOT_DRY_RUN=1; return 1 ;;
        --with-remediation) LAMBOOT_REMEDIATION_LEVEL=2; return 1 ;;
        *)            return 0 ;;
    esac
}

# _lamboot_dump_registry FORM: print the tool's help registry (FORM "" or
# "=json": JSON; "=records": the record envelope registry-to-man reads) and
# return. The tool's _register_subcommands runs first when nothing is
# registered yet; the help library is loaded through the trusted loader when
# the tool did not source it (the dispatcher sources only this library).
_lamboot_dump_registry() {
    if ! declare -F dump_registry_json >/dev/null; then
        source_lib_file lamboot-toolkit-help.sh || return 7
    fi
    if [[ -z "${LAMBOOT_HELP_REGISTRY:-}" ]] && declare -F _register_subcommands >/dev/null; then
        _register_subcommands
    fi
    if [[ "$1" == "=records" ]]; then dump_registry_records; else dump_registry_json; fi
}

# offline_form_exists SUBCOMMAND: does SUBCOMMAND (a name or an alias in the
# tool's help registry) have an offline form, i.e. work with --offline DISK?
# Exit 0 yes, 1 no (a subcommand registered without --offline-capable counts as
# no), 2 not registered. Runs the tool's _register_subcommands first when the
# registry is still empty. The registry is the single source: the website's
# per-tool list and the --offline refusals both read it.
offline_form_exists() {
    local want="${1:-}" name aliases rest offline a
    local fs=$'\x1f'
    if [[ -z "${LAMBOOT_HELP_REGISTRY:-}" ]] && declare -F _register_subcommands >/dev/null; then
        _register_subcommands
    fi
    while IFS="$fs" read -r name aliases rest; do
        [[ -n "$name" ]] || continue
        local matched=0
        [[ "$name" == "$want" ]] && matched=1
        if (( ! matched )); then
            local -a alias_arr
            IFS=',' read -ra alias_arr <<< "$aliases"
            for a in ${alias_arr[@]+"${alias_arr[@]}"}; do
                [[ "$a" == "$want" ]] && matched=1
            done
        fi
        (( matched )) || continue
        # Field 9 of the record is offline_capable; REST starts at field 3.
        IFS="$fs" read -r _ _ _ _ _ _ offline _ <<< "$rest"
        [[ "$offline" == "true" ]]
        return $?
    done <<< "${LAMBOOT_HELP_REGISTRY:-}"
    return 2
}

# require_offline_form SUBCOMMAND [REASON]: call after the options are parsed.
# With --offline DISK given and no offline form for SUBCOMMAND (or one the
# registry doesn't know), exit 6 (EXIT_NOT_APPLICABLE) naming the tool, the
# subcommand and REASON. A flag a tool can't honor is refused, never accepted
# and ignored. Returns 0 when --offline wasn't given or a form exists.
require_offline_form() {
    local sub="${1:-}" reason="${2:-}"
    [[ -n "$LAMBOOT_OFFLINE_DISK" ]] || return 0
    offline_form_exists "$sub" && return 0
    die_not_applicable "$LAMBOOT_TOOL_NAME $sub has no offline form, so --offline can't be used${reason:+ ($reason)}"
}

# Words after a bare "--" end up here, untouched.
LAMBOOT_POSITIONAL=()

# lamboot_prescan_json "$@": set --json when the exact word --json is anywhere
# on the command line (before a bare "--"), so an error raised while the words
# are still being parsed is already a JSON envelope. lamboot_parse_args calls it
# first; a tool with its own option loop calls it as its first statement.
lamboot_prescan_json() {
    local w
    for w in "$@"; do
        [[ "$w" == "--" ]] && return 0
        if [[ "$w" == "--json" ]]; then LAMBOOT_JSON=1; return 0; fi
    done
    return 0
}

# lamboot_parse_args HANDLER "$@": the shared option loop. Common flags are
# handled here; every other word goes to `HANDLER "$@"` with the word at $1.
# HANDLER sets its own variables and returns how many words it consumed (at
# least 1); returning 0 means "not mine" and the loop dies with exit 1. It calls
# `need_value "$@"` for options that take a value. A handler that claims more
# words than remain is an error, so no handler can make the loop spin. After a
# bare "--" all remaining words go to LAMBOOT_POSITIONAL. --help calls the
# tool's _register_subcommands (if defined) then dispatch_help; --offline stores
# its DISK in LAMBOOT_OFFLINE_DISK (the tool calls offline_setup afterwards).
#
# --option=value: a word of that shape the handler doesn't recognize as it
# stands is offered again as `--option value`, so every value flag has both
# forms without the handler knowing. A handler that already reads --option=*
# itself is called once and keeps the word as it came. A flag that takes no
# value, given one, is a usage error naming the flag. --offline=DISK and
# --backup-dir=DIR are handled here.
#
# --json anywhere on the line is known before the first word is parsed
# (lamboot_prescan_json), so a usage error is already an envelope.
#
# A tool that owns --backup-dir with its own meaning (lamboot-migrate: "rollback
# --backup-dir DIR" restores exactly DIR) sets LAMBOOT_TOOL_OWNS_BACKUP_DIR=1
# before it calls this function. The word then goes to its handler, in both
# forms, and LAMBOOT_BACKUP_DIR_OPT stays empty, so the store the library
# writes to is still the default. Any other value (or none) keeps the common
# meaning.
lamboot_parse_args() {
    local handler="$1"; shift
    LAMBOOT_POSITIONAL=()
    lamboot_prescan_json "$@"
    local rc consumed name
    local owns_backup=0
    [[ "${LAMBOOT_TOOL_OWNS_BACKUP_DIR:-0}" -eq 1 ]] && owns_backup=1
    while [[ $# -gt 0 ]]; do
        if [[ "$1" == "--" ]]; then
            shift
            LAMBOOT_POSITIONAL=("$@")
            return 0
        fi
        case "$1" in
            --offline=*)    LAMBOOT_OFFLINE_DISK="${1#*=}"; shift; continue ;;
            --backup-dir=*) if (( ! owns_backup )); then LAMBOOT_BACKUP_DIR_OPT="${1#*=}"; shift; continue; fi ;;
        esac
        rc=0
        parse_common_flag "$1" || rc=$?
        case $rc in
            1) shift; continue ;;
            2) declare -F _register_subcommands >/dev/null && _register_subcommands
               dispatch_help; exit 0 ;;
            3) printf '%s %s (lamboot-tools %s)\n' \
                   "$LAMBOOT_TOOL_NAME" "$LAMBOOT_TOOL_VERSION" "$LAMBOOT_TOOLKIT_VERSION"
               exit 0 ;;
            5) need_value "$@"; LAMBOOT_OFFLINE_DISK="$2"; shift 2; continue ;;
            8) if (( ! owns_backup )); then
                   need_value "$@"; LAMBOOT_BACKUP_DIR_OPT="$2"; shift 2; continue
               fi ;;
        esac
        consumed=0
        "$handler" "$@" || consumed=$?
        if [[ $consumed -eq 0 && "$1" == --*=* ]]; then
            name="${1%%=*}"
            set -- "$name" "${1#*=}" "${@:2}"
            consumed=0
            "$handler" "$@" || consumed=$?
            if [[ $consumed -eq 1 ]]; then
                die_usage "$name takes no value"
            fi
            # consumed is now counted over the rewritten words (the flag and its
            # value, then the rest); an unknown flag gets its original word back.
            if [[ $consumed -eq 0 ]]; then
                set -- "$name=$2" "${@:3}"
            fi
        fi
        if [[ $consumed -eq 0 ]]; then
            case "$1" in
                -*) die_usage "unknown option: $1" ;;
                *)  die_usage "unknown argument: $1" ;;
            esac
        fi
        if [[ $consumed -gt $# ]]; then
            die_usage "internal error: the handler for $1 consumed $consumed words, only $# remain"
        fi
        shift "$consumed"
    done
}

# ────────────────────────────────────────────────────────────────────────────
# Backups on other disks: live media, where the running system's are lost
# ────────────────────────────────────────────────────────────────────────────

# target_probe_dir VAR: a private directory to mount a candidate on. The
# preflight subcommand runs each check in a subshell, where the library makes
# no temporary objects; the session directory already exists there.
target_probe_dir() {
    local __d
    if [[ "$BASHPID" == "$$" ]]; then
        make_temp_dir __d bios-probe || die "couldn't create a private temporary directory"
    else
        __d=$(mktemp -d -- "${LAMBOOT_SESSION_TMP:?}/bios-probe.$_LAMBOOT_MKTEMP_SUFFIX") || die "couldn't create a private temporary directory"
    fi
    printf -v "$1" '%s' "$__d"
}

# device_tag DEVICE TAG: one blkid value, empty when there is none.
device_tag() { blkid -s "$2" -o value "$1" 2>/dev/null || true; }

# target_volumes: the partitions of the target disk and the volumes open on
# them, as "DEVICE PARTNUM" lines; a volume has no number.
target_volumes() {
    local dev num type
    while read -r dev num; do
        [[ "$num" =~ ^[0-9]+$ && "$num" -gt 0 ]] && printf '%s %s\n' "$dev" "$num"
    done < <(disk_partitions "${OPT_DISK:-}")
    while read -r dev type _; do
        case "$type" in lvm|crypt|raid*) printf '%s -\n' "$dev" ;; esac
    done < <(lsblk -lnpo NAME,TYPE,FSTYPE "${OPT_DISK:-}" 2>/dev/null)
}

_detect_running_from_live_media() {
    # Common live-media markers: overlay rootfs, /run/initramfs populated,
    # or kernel cmdline mentioning boot=live / live media identifiers.
    [[ -d /run/initramfs/live ]] && return 0
    grep -qE 'boot=live|rd\.live\.image|live-media' /proc/cmdline 2>/dev/null && return 0
    root_is_live
}

# migrate_disk_backups MOUNT_OPTS DISK: call migrate_found_backup DIR DISK for
# each to-uefi backup of DISK that a filesystem on DISK holds. Each filesystem is
# mounted read-only on a private directory and unmounted again.
migrate_disk_backups() {
    local ro="$1" disk="$2" dir part num opts real p
    # shellcheck disable=SC2034  # read by target_volumes through dynamic scope
    local OPT_DISK="$disk"
    target_probe_dir dir
    while read -r part num; do
        case "$(device_tag "$part" TYPE)" in
            ext2|ext3|ext4) opts="$ro" ;;
            btrfs) opts="ro,subvolid=5" ;;
            xfs) opts="ro" ;;
            *) continue ;;
        esac
        mount -o "$opts" "$part" "$dir" 2>/dev/null || continue
        real=$(realpath -e -- "$dir")
        for p in "$dir"/{,*/}{var/,}backups/lamboot-migrate-* "$dir"/lamboot-migrate-*; do
            # A link on the disk must not lead into the running system.
            [[ -d "$p" && ! -L "$p" && "$(realpath -e -- "$p" 2>/dev/null)" == "$real"/* ]] || continue
            validate_run_id "${p##*/lamboot-migrate-}" || continue
            [[ "$(stat -c '%u %a' -- "$p" 2>/dev/null)" == "$EUID 700" ]] || continue
            disk_identity_compare "$p/disk-identity.txt" "$disk" "$p/post-conversion.txt" >/dev/null 2>&1 || continue
            migrate_found_backup "$p" "$disk"
        done
        umount "$dir" 2>/dev/null || warn "couldn't unmount $dir"
    done < <(target_volumes)
}

# migrate_other_disks: --disk, or every disk that doesn't hold the running root.
migrate_other_disks() {
    local name type rc
    while read -r name type; do
        [[ "$type" == disk && -n "$name" ]] || continue
        rc=0
        disk_backs_path "$name" / || rc=$?
        [[ $rc -eq 0 ]] || printf '%s\n' "$name"
    done < <(if [[ -n "${OPT_DISK:-}" ]]; then printf '%s disk\n' "$OPT_DISK"; else lsblk -dnrpo NAME,TYPE 2>/dev/null; fi)
}

# migrate_unmount_probes: a refusal or Ctrl-C while a filesystem is looked at
# leaves it mounted on a directory of this run.
migrate_unmount_probes() {
    local d m
    [[ -n "$LAMBOOT_SESSION_TMP" ]] || return 0
    for d in "$LAMBOOT_SESSION_TMP"/*/; do
        for m in "${d}boot" "${d%/}"; do
            ! mountpoint -q "$m" 2>/dev/null || umount "$m" 2>/dev/null || umount -l "$m" 2>/dev/null || true
        done
    done
}

# ────────────────────────────────────────────────────────────────────────────
# Shell options — every tool inherits these by sourcing this library
# ────────────────────────────────────────────────────────────────────────────

set -u
set -o pipefail

# Generate a run ID on source — tools don't have to remember to
generate_run_id
