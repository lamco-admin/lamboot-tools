#!/bin/bash
# lamboot-offline-sandbox.sh — the two engines that regenerate BLS entries for
# an offline guest, and the one gate their output passes
#
# `lamboot-repair --offline DISK` repairs a stopped guest's disk from the host.
# Regenerating boot entries used to chroot into the guest and run the guest's
# own kernel-install as host root. These engines replace that. Load through the
# trusted loader, after lamboot-toolkit-lib.sh:
#
#     source_lib_file lamboot-offline-sandbox.sh
#
# Engine 1 (sandbox): the guest's own kernel-install runs inside bubblewrap.
#   The guest root is the sandbox's read-only root; nothing of the host is
#   visible except a staging directory standing where the guest mounts its ESP.
# Engine 2 (host writer): tools/lamboot_toolkit/bls_writer.py reads the guest
#   tree as data and writes the entries. No guest code runs at all.
# The gate: whichever engine ran, bls_writer.py validate checks the staging
#   tree (regular files, entry names, known BLS keys, bounded sizes, a kernel
#   and an initrd that exist on the target) and only then does host code copy
#   the entries to the mounted ESP. One bad entry discards the whole run.
#
# Return codes follow the toolkit's table: 0 done, 3 nothing to write, 4 the
# run was discarded, 6 not applicable here, 7 a prerequisite is missing, 1 a
# usage error. The reason is in OFFLINE_REGEN_REASON and, where a caller loaded
# emit_finding, in a finding named repair.offline.regen.*.
#
# Needs lamboot-toolkit-lib.sh to be loaded, plus python3 and, for engine 1,
# bwrap (bubblewrap 0.8.0 or newer) with unprivileged user namespaces.

OSB_MIN_BWRAP="0.8.0"
OSB_DEFAULT_TIMEOUT=120
OSB_MAX_TIMEOUT=900
OSB_MEMORY_MB_DEFAULT=2048
OSB_FSIZE_MB=256

OFFLINE_REGEN_REASON=""
OFFLINE_REGEN_WROTE=0
OFFLINE_REGEN_ENGINE=""
OFFLINE_SANDBOX_ARGV=()
_OSB_BWRAP=""

# _osb_say LEVEL TEXT: one line through the library's printers, safe for a terminal.
_osb_say() {
    local level="$1"; shift
    case "$level" in
        warn)    if declare -F warn >/dev/null; then warn "$*"; else printf 'warning: %s\n' "$*" >&2; fi ;;
        verbose) if declare -F verbose >/dev/null; then verbose "$*"; fi ;;
        *)       if declare -F info >/dev/null; then info "$*"; else printf '%s\n' "$*" >&2; fi ;;
    esac
}

# _osb_finding ID SEVERITY STATUS TITLE MESSAGE: record a finding when the tool has
# a findings list. ID is written out at each call so the id catalog can read it.
_osb_finding() {
    if declare -F emit_finding >/dev/null; then
        emit_finding "$1" "repair_entries" "$2" "$3" "$4" "$5"
    fi
}

# _osb_refuse CODE ID TITLE REASON: set the reason, say it, return CODE.
_osb_refuse() {
    local code="$1" id="$2" title="$3"
    OFFLINE_REGEN_REASON="$4"
    _osb_say warn "$title: $4"
    _osb_finding "$id" warning fail "$title" "$4"
    return "$code"
}

# _osb_writer_path: print the trusted path of bls_writer.py; exit 1 when there is none.
_osb_writer_path() {
    local dir="${LAMBOOT_LIB_DIR:-/usr/lib/lamboot-tools}" here c
    here="$(cd "$(dirname "${BASH_SOURCE[0]}")" 2>/dev/null && pwd)"
    for c in "${LAMBOOT_BLS_WRITER:-}" "$dir/lamboot_toolkit/bls_writer.py" "$here/../tools/lamboot_toolkit/bls_writer.py"; do
        [[ -n "$c" && -f "$c" ]] || continue
        lamboot_path_trusted "$c" || continue
        printf '%s' "$c"
        return 0
    done
    return 1
}

# _osb_py ARGS...: run bls_writer.py in isolated mode (no user site, no cwd on the path).
_osb_py() {
    local w
    w=$(_osb_writer_path) || { printf 'REFUSED\tbls_writer.py is missing or not trusted\n'; return 6; }
    python3 -I "$w" "$@"
}

# _osb_version_ge A B: exit 0 when version A is at least B.
_osb_version_ge() {
    [[ "$(printf '%s\n%s\n' "$2" "$1" | sort -V | head -n1)" == "$2" ]]
}

# ── Engine 1: the sandbox ───────────────────────────────────────────────

# offline_sandbox_check: exit 0 when bwrap can run the sandbox here.
# 7 when bwrap is missing or older than 0.8.0 (install bubblewrap); 6 when
# unprivileged user namespaces are unavailable or python3 is missing.
# Sets OFFLINE_REGEN_REASON.
offline_sandbox_check() {
    local bwrap ver out
    OFFLINE_REGEN_REASON=""
    command -v python3 >/dev/null 2>&1 \
        || { OFFLINE_REGEN_REASON="python3 is missing"; return 7; }
    bwrap=$(resolve_helper_binary "${LAMBOOT_BWRAP_OVERRIDE:-}" bwrap) \
        || { OFFLINE_REGEN_REASON="bwrap (bubblewrap) isn't installed or the override isn't trusted: install the bubblewrap package"; return 7; }
    ver=$("$bwrap" --version 2>/dev/null | awk '{print $NF; exit}')
    [[ "$ver" =~ ^[0-9]+(\.[0-9]+)+$ ]] \
        || { OFFLINE_REGEN_REASON="can't read bwrap's version"; return 7; }
    _osb_version_ge "$ver" "$OSB_MIN_BWRAP" \
        || { OFFLINE_REGEN_REASON="bwrap $ver is older than $OSB_MIN_BWRAP, which the sandbox options need"; return 7; }
    # The probe asks for what the sandbox itself asks for (offline_sandbox_argv):
    # every namespace, a hostname, a fresh /proc and the tmpfs mounts. Inside a
    # container the user namespace alone can work while the hostname or /proc
    # is refused, and a probe that asked for less sent the run on to fail once
    # for every kernel with bwrap's message and no reason of its own.
    out=$(timeout 20 "$bwrap" --unshare-all --unshare-user --die-with-parent --new-session \
            --cap-drop ALL --uid 0 --gid 0 --hostname lamboot-offline \
            --ro-bind / / --dev /dev --proc /proc --tmpfs /tmp --tmpfs /run true 2>&1) \
        || { out="${out%%$'\n'*}"
             OFFLINE_REGEN_REASON="unprivileged user namespaces aren't available here, or not with what the sandbox needs (bwrap says: ${out:-no output})"
             return 6; }
    _OSB_BWRAP="$bwrap"
    return 0
}

# _osb_seccomp_file OUT: write a classic-BPF denylist (mount, ptrace, keyctl,
# bpf, perf_event_open, kexec and the other host-facing calls) for bwrap --seccomp.
# Exit 6 on an architecture without a table: no silent unfiltered run.
_osb_seccomp_file() {
    python3 -I -c '
import platform, struct, sys
TABLE = {
 "x86_64": (0xC000003E, dict(mount=165, umount2=166, ptrace=101, keyctl=250, add_key=248, request_key=249,
            bpf=321, perf_event_open=298, kexec_load=246, kexec_file_load=320, pivot_root=155, swapon=167,
            swapoff=168, reboot=169, init_module=175, finit_module=313, delete_module=176, setns=308,
            unshare=272, open_tree=428, move_mount=429, fsopen=430, fsconfig=431, fsmount=432, fspick=433,
            mount_setattr=442), True),
 "aarch64": (0xC00000B7, dict(mount=40, umount2=39, ptrace=117, keyctl=219, add_key=217, request_key=218,
            bpf=280, perf_event_open=241, kexec_load=104, kexec_file_load=294, pivot_root=41, swapon=224,
            swapoff=225, reboot=142, init_module=105, finit_module=273, delete_module=106, setns=268,
            unshare=97, open_tree=428, move_mount=429, fsopen=430, fsconfig=431, fsmount=432, fspick=433,
            mount_setattr=442), False),
}
arch = platform.machine()
if arch not in TABLE:
    sys.exit(6)
audit, calls, has_x32 = TABLE[arch]
nums = sorted(calls.values())
def ins(code, jt, jf, k): return struct.pack("<HBBI", code, jt, jf, k)
LD, JEQ, JGE, RET = 0x20, 0x15, 0x35, 0x06
ALLOW, KILL, EPERM = 0x7FFF0000, 0x80000000, 0x00050001
prog = [ins(LD, 0, 0, 4), ins(JEQ, 1, 0, audit), ins(RET, 0, 0, KILL), ins(LD, 0, 0, 0)]
if has_x32:
    prog += [ins(JGE, 0, 1, 0x40000000), ins(RET, 0, 0, KILL)]
for i, n in enumerate(nums):
    prog.append(ins(JEQ, len(nums) - i, 0, n))
prog += [ins(RET, 0, 0, ALLOW), ins(RET, 0, 0, EPERM)]
open(sys.argv[1], "wb").write(b"".join(prog))
' "$1"
}

# offline_sandbox_argv ROOT ESP_STAGE ESP_MOUNT -- COMMAND [ARG...]: fill
# OFFLINE_SANDBOX_ARGV with the bwrap command line. The seccomp program is
# read from file descriptor 9; the caller opens it (offline_sandbox_exec does).
# Every option is here for a reason: see the list in the WP17 document.
offline_sandbox_argv() {
    local root="$1" stage="$2" mount="$3"
    shift 3
    [[ "${1:-}" == -- ]] && shift
    [[ -n "$root" && -n "$stage" && "$mount" == /* ]] || return 1
    OFFLINE_SANDBOX_ARGV=(
        "${_OSB_BWRAP:-bwrap}"
        --unshare-all --unshare-user
        --die-with-parent --new-session
        --cap-drop ALL --clearenv
        --uid 0 --gid 0 --hostname lamboot-offline
        --ro-bind "$root" /
        --dev /dev --proc /proc --tmpfs /tmp --tmpfs /run
        --bind "$stage" "$mount"
        --setenv PATH /usr/sbin:/usr/bin:/sbin:/bin
        --setenv HOME /tmp --setenv LANG C --setenv TERM dumb
        --setenv SYSTEMD_ESP_PATH "$mount" --setenv BOOT_ROOT "$mount"
        --setenv KERNEL_INSTALL_BOOT_ROOT "$mount"
        --setenv SYSTEMD_RELAX_ESP_CHECKS 1 --setenv SYSTEMD_RELAX_XBOOTLDR_CHECKS 1
        --seccomp 9
        --chdir /
        "$@"
    )
}

# _osb_limiter SECONDS: fill _OSB_LIMITER with the resource-limit wrapper.
# With systemd as root: a transient scope (cgroup memory, task count and
# runtime limits). Otherwise prlimit (address space, file size, CPU, no core
# file); a process-count limit isn't set there because RLIMIT_NPROC counts the
# user's processes on the whole host.
_osb_limiter() {
    local secs="$1" mode="${LAMBOOT_SANDBOX_LIMITER:-auto}" mem
    mem="${LAMBOOT_SANDBOX_MEMORY_MB:-$OSB_MEMORY_MB_DEFAULT}"
    [[ "$mem" =~ ^[0-9]+$ ]] || mem="$OSB_MEMORY_MB_DEFAULT"
    if [[ "$mode" == auto ]]; then
        if [[ $EUID -eq 0 && -d /run/systemd/system ]] && command -v systemd-run >/dev/null 2>&1; then
            mode=systemd
        else
            mode=prlimit
        fi
    fi
    case "$mode" in
        systemd)
            _OSB_LIMITER=(systemd-run --scope --quiet --collect
                -p "MemoryMax=${mem}M" -p MemorySwapMax=0 -p TasksMax=256 -p "RuntimeMaxSec=${secs}") ;;
        prlimit)
            _OSB_LIMITER=(prlimit "--as=$((mem * 1024 * 1024))" "--fsize=$((OSB_FSIZE_MB * 1024 * 1024))"
                --core=0 "--cpu=${secs}" --nofile=1024) ;;
        *) return 1 ;;
    esac
}

# offline_sandbox_exec LOG SECONDS SECCOMP_FILE ROOT ESP_STAGE ESP_MOUNT -- COMMAND...
# Run COMMAND in the sandbox with a wall-clock limit that also kills the
# sandbox's whole process tree (the PID namespace dies with bwrap). Output goes
# to LOG. Exit status: the command's, or 124 when the limit killed it.
offline_sandbox_exec() {
    local log="$1" secs="$2" bpf="$3" root="$4" stage="$5" mount="$6" rc=0
    shift 6
    [[ "$secs" =~ ^[0-9]+$ ]] && (( secs >= 1 && secs <= OSB_MAX_TIMEOUT )) || return 1
    offline_sandbox_argv "$root" "$stage" "$mount" "$@" || return 1
    _osb_limiter "$secs" || return 1
    timeout --kill-after=5 "$secs" "${_OSB_LIMITER[@]}" "${OFFLINE_SANDBOX_ARGV[@]}" \
        9<"$bpf" </dev/null >"$log" 2>&1 || rc=$?
    (( rc == 137 )) && rc=124
    return "$rc"
}

# _osb_log_excerpt LOG: the start of a sandbox log, made safe for a terminal.
_osb_log_excerpt() {
    [[ -s "$1" ]] || return 0
    local text
    text=$(head -c 2000 "$1")
    terminal_safe "$text" multi
}

# offline_regen_sandbox ROOT ESP OUT [ESP_AT]: run the guest's kernel-install
# once per kernel version, inside the sandbox, with OUT as the staging tree.
# 0 ran (the caller validates OUT), 4 killed at the limit or every run failed,
# 6 the guest has no kernel-install or lacks a mount point the sandbox needs,
# 7/6 from offline_sandbox_check.
offline_regen_sandbox() {
    local root="$1" esp="$2" out="$3" esp_at="${4:-}" rc
    local secs="${LAMBOOT_SANDBOX_TIMEOUT:-$OSB_DEFAULT_TIMEOUT}"
    local tool="" at="" kind a b c ran=0 failed=0 work log bpf
    local -a probe_args=(probe --root "$root")
    [[ -n "$esp_at" ]] && probe_args+=(--esp-at "$esp_at")
    offline_sandbox_check || return $?
    if ! [[ "$secs" =~ ^[0-9]+$ ]] || (( secs < 1 || secs > OSB_MAX_TIMEOUT )); then
        OFFLINE_REGEN_REASON="LAMBOOT_SANDBOX_TIMEOUT must be 1 to $OSB_MAX_TIMEOUT seconds"
        return 1
    fi

    local -A mp=()
    local -a kernels=()
    while IFS=$'\t' read -r kind a b c; do
        case "$kind" in
            TOOL) tool="$a" ;;
            ESPAT) at="$a" ;;
            MOUNTPOINT) mp["$a"]="$b" ;;
            KERNEL) [[ "$b" != - ]] && kernels+=("$a"$'\t'"$b"$'\t'"$c") ;;
            NEED) _osb_refuse 6 repair.offline.regen.need "Can't run the sandbox" "$a"; return 6 ;;
            SKIP) _osb_say warn "skipping kernel directory '$a': $b" ;;
        esac
    done < <(_osb_py "${probe_args[@]}")
    [[ -n "$tool" && "$tool" != - ]] \
        || { _osb_refuse 6 repair.offline.regen.no_kernel_install "Can't run the sandbox" "the guest has no kernel-install"; return 6; }
    local need
    for need in /dev /proc /tmp /run "$at"; do
        [[ "${mp[$need]:-missing}" == ok ]] \
            || { _osb_refuse 6 repair.offline.regen.no_mount_point "Can't run the sandbox" "the guest root has no $need directory to mount over"; return 6; }
    done
    (( ${#kernels[@]} )) \
        || { OFFLINE_REGEN_REASON="no kernel with a kernel image found"; return 3; }

    make_temp_dir work offline-sandbox \
        || { OFFLINE_REGEN_REASON="can't create a private work directory"; return 1; }
    bpf="$work/seccomp.bpf"
    _osb_seccomp_file "$bpf" \
        || { _osb_refuse 6 repair.offline.regen.no_seccomp "Can't run the sandbox" "no seccomp table for this architecture"; return 6; }
    _osb_py stage --root "$root" --esp "$esp" --out "$out" >/dev/null \
        || { OFFLINE_REGEN_REASON="can't stage the existing entries"; return 1; }

    local line ver image initrd
    for line in "${kernels[@]}"; do
        IFS=$'\t' read -r ver image initrd <<< "$line"
        local -a cmd=("$tool" add "$ver" "$image")
        [[ "$initrd" != - ]] && cmd+=("$initrd")
        log="$work/run-$ran.log"
        rc=0
        offline_sandbox_exec "$log" "$secs" "$bpf" "$root" "$out/esp" "$at" -- "${cmd[@]}" || rc=$?
        ran=$((ran + 1))
        case "$rc" in
            0) _osb_say verbose "kernel-install add $ver: ok" ;;
            124)
                _osb_refuse 4 repair.offline.regen.sandbox_timeout "The guest's kernel-install was killed" \
                    "it ran longer than ${secs} seconds for kernel $ver; the run is discarded and nothing was written"
                return 4 ;;
            *)
                failed=$((failed + 1))
                _osb_say warn "the guest's kernel-install exited $rc for kernel $ver: $(_osb_log_excerpt "$log")" ;;
        esac
    done
    if (( failed == ran )); then
        _osb_refuse 4 repair.offline.regen.sandbox_failed "The guest's kernel-install failed" "it failed for every kernel; nothing was written"
        return 4
    fi
    return 0
}

# ── Engine 2: the host writer ───────────────────────────────────────────

# offline_regen_writer ROOT ESP OUT [ESP_AT] [ROOT_UUID]: build the entries
# from the guest tree as data, into the staging tree OUT.
# 0 wrote, 3 nothing to write, 6 it can't tell (the reason names what's missing).
offline_regen_writer() {
    local root="$1" esp="$2" out="$3" esp_at="${4:-}" root_uuid="${5:-}" rc kind a b
    local -a args=(write --root "$root" --esp "$esp" --out "$out")
    [[ -n "$esp_at" ]] && args+=(--esp-at "$esp_at")
    [[ -n "$root_uuid" ]] && args+=(--root-uuid "$root_uuid")
    local need="" skips="" lines
    lines=$(_osb_py "${args[@]}"; printf 'RC\t%s\n' "$?")
    while IFS=$'\t' read -r kind a b; do
        case "$kind" in
            SKIP) _osb_say info "no entry for kernel $a: $b"; skips="${skips:+$skips; }$a: $b" ;;
            NOTE) _osb_say verbose "$a" ;;
            NEED) need="${need:+$need; }$a" ;;
            REFUSED) need="${need:+$need; }$a" ;;
            RC) rc="$a" ;;
        esac
    done <<< "$lines"
    case "$rc" in
        0) ;;
        3) OFFLINE_REGEN_REASON="${skips:-nothing to write}" ;;
        6) _osb_refuse 6 repair.offline.regen.need "The host writer wrote nothing" "$need"; return 6 ;;
        *) OFFLINE_REGEN_REASON="the host writer failed (exit $rc)"; return 1 ;;
    esac
    return "$rc"
}

# ── Choosing, gating, installing ────────────────────────────────────────

# offline_regen_choose MODE ROOT: set OFFLINE_REGEN_ENGINE to sandbox or writer.
# MODE is auto (the sandbox when bwrap works and the guest has kernel-install,
# else the writer), sandbox (refuses with 7 or 6 instead of falling back) or
# writer. Exit 1 for any other word.
offline_regen_choose() {
    local mode="$1" root="$2" rc tool
    OFFLINE_REGEN_ENGINE=""
    case "$mode" in
        writer) OFFLINE_REGEN_ENGINE=writer; return 0 ;;
        sandbox|auto) ;;
        *) OFFLINE_REGEN_REASON="--regen takes auto, sandbox or writer"; return 1 ;;
    esac
    rc=0
    offline_sandbox_check || rc=$?
    if (( rc == 0 )); then
        tool=$(_osb_py probe --root "$root" | awk -F'\t' '$1=="TOOL"{print $2}')
        if [[ -n "$tool" && "$tool" != - ]]; then
            OFFLINE_REGEN_ENGINE=sandbox
            return 0
        fi
        OFFLINE_REGEN_REASON="the guest has no kernel-install"
        rc=6
    fi
    if [[ "$mode" == sandbox ]]; then
        _osb_say warn "the sandboxed engine can't run: $OFFLINE_REGEN_REASON"
        return "$rc"
    fi
    _osb_say info "using the host writer: the sandbox isn't available ($OFFLINE_REGEN_REASON)"
    _osb_finding repair.offline.regen.sandbox_unavailable info skip "The sandbox isn't available" "$OFFLINE_REGEN_REASON; the host writer runs instead"
    OFFLINE_REGEN_ENGINE=writer
    return 0
}

# offline_regen_validate OUT ROOT ESP [ROOT_UUID]: the gate. 0 clean; 4 anything wrong
# (every problem is reported, none of the staging tree is used afterwards).
offline_regen_validate() {
    local out="$1" root="$2" esp="$3" root_uuid="${4:-}" lines rc kind a b bad=""
    lines=$(_osb_py validate --out "$out" --root "$root" --esp "$esp" ${root_uuid:+--root-uuid "$root_uuid"}; printf 'RC\t%s\n' "$?")
    while IFS=$'\t' read -r kind a b; do
        case "$kind" in
            BAD) bad="${bad:+$bad; }$a" ;;
            RC) rc="$a" ;;
        esac
    done <<< "$lines"
    if [[ "$rc" != 0 ]]; then
        _osb_refuse 4 repair.offline.regen.output_rejected "The generated entries were rejected" \
            "${bad:-the validator failed}; the whole run is discarded and nothing was written"
        return 4
    fi
    return 0
}

# offline_regen_install OUT ROOT ESP: copy the validated entries to the
# mounted target, atomically, never over an entry that differs. Under
# --dry-run it lists what it would write and writes nothing.
# 0 done, 4 rejected, 6 refused (a symlinked target directory), 1 other.
offline_regen_install() {
    local out="$1" root="$2" esp="$3" lines rc kind a b c wrote=0
    if [[ "${LAMBOOT_DRY_RUN:-0}" -eq 1 ]]; then
        while IFS=$'\t' read -r kind a b; do
            [[ "$kind" == OK ]] && _osb_say info "DRY-RUN: would write $a entry $b"
        done < <(_osb_py validate --out "$out" --root "$root" --esp "$esp")
        return 0
    fi
    lines=$(_osb_py install --out "$out" --root "$root" --esp "$esp"; printf 'RC\t%s\n' "$?")
    while IFS=$'\t' read -r kind a b c; do
        case "$kind" in
            WROTE) _osb_say info "wrote $a entry $b"; wrote=$((wrote + 1)) ;;
            UNCHANGED) _osb_say verbose "$a entry $b is already there" ;;
            KEPT) _osb_say warn "kept the existing $a entry $b: it differs from the generated one" ;;
            DUPLICATE) _osb_say info "skipped a duplicate: $b already names the same kernel" ;;
            BAD) OFFLINE_REGEN_REASON="$a" ;;
            REFUSED) OFFLINE_REGEN_REASON="$a" ;;
            ERROR) OFFLINE_REGEN_REASON="$a" ;;
            RC) rc="$a" ;;
        esac
    done <<< "$lines"
    OFFLINE_REGEN_WROTE="$wrote"
    local why="$OFFLINE_REGEN_REASON"
    case "$rc" in
        0) return 0 ;;
        4) _osb_refuse 4 repair.offline.regen.output_rejected "The generated entries were rejected" "${why:-the validator failed}"; return 4 ;;
        6) _osb_refuse 6 repair.offline.regen.target_refused "The target refused the entries" "${why:-a path was a symbolic link}"; return 6 ;;
        *) _osb_refuse 1 repair.offline.regen.target_error "Couldn't write the entries" "${why:-the target is not writable, is the ESP mounted read-only?}"; return 1 ;;
    esac
}

# offline_regen_run MODE ROOT ESP [ESP_AT] [ROOT_UUID]: the whole step.
# Picks the engine, runs it into a private staging tree, validates, and
# installs. 0 done (OFFLINE_REGEN_WROTE counts new files), 3 nothing to write,
# 4 the run was discarded, 6 not applicable, 7 sandbox forced and unavailable.
offline_regen_run() {
    local mode="$1" root="$2" esp="$3" esp_at="${4:-}" root_uuid="${5:-}" engine work out cmp rc=0
    OFFLINE_REGEN_REASON=""
    OFFLINE_REGEN_WROTE=0
    [[ -d "$root" && -d "$esp" ]] \
        || { OFFLINE_REGEN_REASON="the guest root and ESP must both be mounted"; return 6; }
    offline_regen_choose "$mode" "$root" || return $?
    engine="$OFFLINE_REGEN_ENGINE"
    make_temp_dir work offline-regen \
        || { OFFLINE_REGEN_REASON="can't create a private work directory"; return 1; }
    out="$work/out"
    mkdir -m 0700 "$out" || return 1

    if [[ "$engine" == sandbox ]]; then
        offline_regen_sandbox "$root" "$esp" "$out" "$esp_at" || rc=$?
    else
        offline_regen_writer "$root" "$esp" "$out" "$esp_at" "$root_uuid" || rc=$?
    fi
    (( rc == 0 )) || { rm -rf --one-file-system -- "$work"; return "$rc"; }

    # Under auto, entries of the sandbox that the gate would refuse give way to
    # the host writer's, which takes root= from the target.
    if [[ "$engine" == sandbox && "$mode" == auto ]] \
       && ! _osb_py validate --out "$out" --root "$root" --esp "$esp" ${root_uuid:+--root-uuid "$root_uuid"} >/dev/null 2>&1; then
        _osb_say warn "the entries of the guest's kernel-install were rejected; using the host writer"
        engine=writer
        OFFLINE_REGEN_ENGINE=writer
        out="$work/writer"
        mkdir -m 0700 "$out" || return 1
        offline_regen_writer "$root" "$esp" "$out" "$esp_at" "$root_uuid" || rc=$?
        (( rc == 0 )) || { rm -rf --one-file-system -- "$work"; return "$rc"; }
    fi

    offline_regen_validate "$out" "$root" "$esp" "$root_uuid" || rc=$?
    (( rc == 0 )) || { rm -rf --one-file-system -- "$work"; return "$rc"; }

    if [[ "$engine" == sandbox ]]; then
        cmp="$work/cmp"
        mkdir -m 0700 "$cmp"
        if _osb_py write --root "$root" --esp "$esp" --out "$cmp" >/dev/null 2>&1; then
            local diffs kind a
            diffs=$(_osb_py compare --a "$out" --b "$cmp" | while IFS=$'\t' read -r kind a; do [[ "$kind" == DIFF ]] && printf '%s; ' "$a"; done)
            if [[ -n "$diffs" ]]; then
                _osb_say warn "the sandbox's entries differ from the host writer's: ${diffs%; }"
                _osb_finding repair.offline.regen.engines_differ info fail "The two engines disagree" "${diffs%; }"
            fi
        fi
    fi

    offline_regen_install "$out" "$root" "$esp" || rc=$?
    rm -rf --one-file-system -- "$work"
    (( rc == 0 )) || return "$rc"
    if (( OFFLINE_REGEN_WROTE == 0 )) && [[ "${LAMBOOT_DRY_RUN:-0}" -ne 1 ]]; then
        OFFLINE_REGEN_REASON="every entry is already present"
        return 3
    fi
    return 0
}
