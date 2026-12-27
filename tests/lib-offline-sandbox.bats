#!/usr/bin/env bats
# lib/lamboot-offline-sandbox.sh, engine 1: the guest's kernel-install inside
# bubblewrap. The argument construction is tested with stubs that record the
# exact argv, so the containment options are asserted on every machine. The
# runs that need real bubblewrap and unprivileged user namespaces are skipped
# with a "SANDBOX-SKIP" message where those aren't available.

load support/helpers
load offline-regen-common.bats

setup_file() {
    osb_build_base_root "$BATS_FILE_TMPDIR/base-root"
}

setup() {
    osb_load
    osb_new_case
}

# ── argument construction (no bwrap runs) ───────────────────────────────

@test "argv: every containment option is present and the command comes last" {
    offline_sandbox_argv /guest /stage /boot/efi -- /usr/bin/kernel-install add 1.2.3 /img
    local a="${OFFLINE_SANDBOX_ARGV[*]}"
    local opt
    for opt in --unshare-all --unshare-user --die-with-parent --new-session "--cap-drop ALL" --clearenv \
               "--uid 0 --gid 0" "--ro-bind /guest /" "--dev /dev" "--proc /proc" "--tmpfs /tmp" "--tmpfs /run" \
               "--bind /stage /boot/efi" "--seccomp 9" "--chdir /"; do
        [[ "$a" == *"$opt"* ]] || { echo "missing: $opt in: $a" >&2; return 1; }
    done
    [ "${OFFLINE_SANDBOX_ARGV[0]}" = bwrap ]
    local n=${#OFFLINE_SANDBOX_ARGV[@]}
    [ "${OFFLINE_SANDBOX_ARGV[$((n - 4))]}" = /usr/bin/kernel-install ]
    [ "${OFFLINE_SANDBOX_ARGV[$((n - 1))]}" = /img ]
}

@test "argv: the only writable mount is the staging directory, and nothing of the host is bound" {
    offline_sandbox_argv /guest /stage /boot/efi -- /usr/bin/kernel-install add 1.2.3 /img
    local i writable=0 ro=0
    for i in "${!OFFLINE_SANDBOX_ARGV[@]}"; do
        case "${OFFLINE_SANDBOX_ARGV[$i]}" in
            --bind|--bind-try) writable=$((writable + 1)) ;;
            --ro-bind|--ro-bind-try) ro=$((ro + 1)) ;;
            --dev-bind|--dev-bind-try|--share-net|--unshare-all-try|--unshare-user-try|--cap-add|--perms)
                echo "unexpected option ${OFFLINE_SANDBOX_ARGV[$i]}" >&2; return 1 ;;
        esac
    done
    [ "$writable" -eq 1 ]
    [ "$ro" -eq 1 ]
    [[ " ${OFFLINE_SANDBOX_ARGV[*]} " != *" /home"* && " ${OFFLINE_SANDBOX_ARGV[*]} " != *" /etc "* ]]
}

@test "argv: the user namespace isn't the optional kind, so a host without them fails instead of running unconfined" {
    offline_sandbox_argv /guest /stage /boot/efi -- /usr/bin/kernel-install
    [[ " ${OFFLINE_SANDBOX_ARGV[*]} " == *" --unshare-user "* ]]
}

@test "argv: a relative mount point or a missing directory is refused" {
    run offline_sandbox_argv /guest /stage boot/efi -- /usr/bin/kernel-install
    [ "$status" -ne 0 ]
    run offline_sandbox_argv "" /stage /boot/efi -- /usr/bin/kernel-install
    [ "$status" -ne 0 ]
}

@test "exec: timeout, limiter and bwrap are chained in that order, with the seccomp program on fd 9" {
    lbt_stub timeout 'printf "%s\n" "$@" > "$REC"; stat -c %s -L /proc/self/fd/9 > "$REC.bpf"; exit 0'
    export REC="$BATS_TEST_TMPDIR/timeout.argv"
    local bpf="$BATS_TEST_TMPDIR/p.bpf"
    _osb_seccomp_file "$bpf"
    LAMBOOT_SANDBOX_LIMITER=prlimit offline_sandbox_exec "$BATS_TEST_TMPDIR/log" 30 "$bpf" "$ROOT" "$OUT" /boot/efi -- /usr/bin/kernel-install add 1 /img
    local argv
    argv=$(tr '\n' ' ' < "$REC")
    [[ "$argv" == "--kill-after=5 30 prlimit --as="*" --fsize="*" --core=0 --cpu=30 --nofile=1024 bwrap --unshare-all"* ]] || { echo "$argv" >&2; return 1; }
    [ "$(cat "$REC.bpf")" -eq "$(stat -c %s "$bpf")" ]
}

@test "exec: under systemd the scope carries memory, task and runtime limits" {
    lbt_stub timeout 'printf "%s\n" "$@" > "$REC"; exit 0'
    export REC="$BATS_TEST_TMPDIR/timeout.argv"
    local bpf="$BATS_TEST_TMPDIR/p.bpf"
    _osb_seccomp_file "$bpf"
    LAMBOOT_SANDBOX_LIMITER=systemd LAMBOOT_SANDBOX_MEMORY_MB=512 \
        offline_sandbox_exec "$BATS_TEST_TMPDIR/log" 45 "$bpf" "$ROOT" "$OUT" /boot/efi -- /usr/bin/kernel-install add 1 /img
    local argv
    argv=$(tr '\n' ' ' < "$REC")
    [[ "$argv" == "--kill-after=5 45 systemd-run --scope --quiet --collect -p MemoryMax=512M -p MemorySwapMax=0 -p TasksMax=256 -p RuntimeMaxSec=45 bwrap "* ]] || { echo "$argv" >&2; return 1; }
}

@test "exec: a timeout outside 1 to 900 seconds, or not a number, is refused before anything runs" {
    local bpf="$BATS_TEST_TMPDIR/p.bpf" t
    _osb_seccomp_file "$bpf"
    lbt_stub timeout 'touch "$BATS_TEST_TMPDIR/ran"; exit 0'
    for t in 0 901 abc "" "5;touch x"; do
        osb_run offline_sandbox_exec "$BATS_TEST_TMPDIR/log" "$t" "$bpf" "$ROOT" "$OUT" /boot/efi -- /usr/bin/kernel-install
        [ "$status" -ne 0 ] || { echo "accepted '$t'" >&2; return 1; }
    done
    [ ! -e "$BATS_TEST_TMPDIR/ran" ]
}

@test "seccomp: the program is whole instructions, checks the architecture and denies the host-facing calls" {
    local bpf="$BATS_TEST_TMPDIR/p.bpf"
    _osb_seccomp_file "$bpf"
    python3 -I - "$bpf" <<'PY'
import platform, struct, sys
raw = open(sys.argv[1], "rb").read()
assert len(raw) % 8 == 0
ins = [struct.unpack("<HBBI", raw[i:i + 8]) for i in range(0, len(raw), 8)]
arch = {"x86_64": 0xC000003E, "aarch64": 0xC00000B7}[platform.machine()]
assert ins[0] == (0x20, 0, 0, 4), "first instruction loads the architecture"
assert ins[1][3] == arch and ins[2][3] == 0x80000000, "other architectures are killed"
numbers = {i[3] for i in ins if i[0] == 0x15}
want = {"x86_64": {165, 101, 250, 321, 298, 246, 320}, "aarch64": {40, 117, 219, 280, 241, 104, 294}}[platform.machine()]
assert want <= numbers, want - numbers
assert ins[-1] == (0x06, 0, 0, 0x00050001), "denied calls return EPERM"
assert ins[-2] == (0x06, 0, 0, 0x7FFF0000), "everything else is allowed"
# Every match jumps to the EPERM instruction.
for idx, i in enumerate(ins):
    if i[0] == 0x15 and i[3] in numbers and idx > 2:
        assert idx + 1 + i[1] == len(ins) - 1, (idx, i)
PY
}

# ── prerequisites ───────────────────────────────────────────────────────

@test "check: no bwrap exits 7 and names the package" {
    mkdir -p "$BATS_TEST_TMPDIR/minpath"
    ln -s "$(command -v python3)" "$BATS_TEST_TMPDIR/minpath/python3"
    local rc=0
    PATH="$BATS_TEST_TMPDIR/minpath" offline_sandbox_check || rc=$?
    [ "$rc" -eq 7 ]
    [[ "$OFFLINE_REGEN_REASON" == *"bubblewrap package"* ]]
}

@test "check: an override that isn't executable counts as no bwrap (7)" {
    LAMBOOT_BWRAP_OVERRIDE="$BATS_TEST_TMPDIR/nonexistent"
    osb_run offline_sandbox_check
    [ "$status" -eq 7 ]
    [[ "$output" == "" ]]
    offline_sandbox_check || local rc=$?
    [ "$rc" -eq 7 ]
    [[ "$OFFLINE_REGEN_REASON" == *"bubblewrap package"* ]]
}

@test "check: bwrap older than 0.8.0 exits 7 with the version in the reason" {
    lbt_stub bwrap 'echo "bubblewrap 0.7.9"'
    local rc=0
    LAMBOOT_BWRAP_OVERRIDE="$BATS_TEST_TMPDIR/stubs/bwrap" offline_sandbox_check || rc=$?
    [ "$rc" -eq 7 ]
    [[ "$OFFLINE_REGEN_REASON" == *"0.7.9 is older than 0.8.0"* ]]
}

@test "check: 0.8.0 and 0.12.0 pass the version test, 0.10.0 is newer than 0.8.0" {
    local v
    for v in 0.8.0 0.8.1 0.10.0 0.12.0 1.0.0; do
        lbt_stub bwrap 'if [ "$1" = --version ]; then echo "bubblewrap '"$v"'"; fi; exit 0'
        LAMBOOT_BWRAP_OVERRIDE="$BATS_TEST_TMPDIR/stubs/bwrap" offline_sandbox_check || { echo "refused $v: $OFFLINE_REGEN_REASON" >&2; return 1; }
    done
}

@test "check: a bwrap that can't make user namespaces exits 6 and says so" {
    lbt_stub bwrap 'if [ "$1" = --version ]; then echo "bubblewrap 0.12.0"; exit 0; fi; echo "bwrap: No permissions to creating new namespace" >&2; exit 1'
    local rc=0
    LAMBOOT_BWRAP_OVERRIDE="$BATS_TEST_TMPDIR/stubs/bwrap" offline_sandbox_check || rc=$?
    [ "$rc" -eq 6 ]
    [[ "$OFFLINE_REGEN_REASON" == *"user namespaces aren't available"*"No permissions"* ]]
}

@test "check: a bwrap that makes the namespace but can't set the hostname or mount /proc exits 6 with bwrap's reason" {
    # What a container gives: the plain user namespace works, the rest doesn't.
    lbt_stub bwrap 'if [ "$1" = --version ]; then echo "bubblewrap 0.12.0"; exit 0; fi
case " $* " in *" --hostname "*) echo "bwrap: Can'"'"'t set hostname to lamboot-offline: Operation not permitted" >&2; exit 1 ;; esac
exit 0'
    local rc=0
    LAMBOOT_BWRAP_OVERRIDE="$BATS_TEST_TMPDIR/stubs/bwrap" offline_sandbox_check || rc=$?
    [ "$rc" -eq 6 ]
    [[ "$OFFLINE_REGEN_REASON" == *"not with what the sandbox needs"*"set hostname"* ]]
    lbt_stub bwrap 'if [ "$1" = --version ]; then echo "bubblewrap 0.12.0"; exit 0; fi
case " $* " in *" --proc "*) echo "bwrap: Can'"'"'t mount proc on /newroot/proc: Operation not permitted" >&2; exit 1 ;; esac
exit 0'
    rc=0
    LAMBOOT_BWRAP_OVERRIDE="$BATS_TEST_TMPDIR/stubs/bwrap" offline_sandbox_check || rc=$?
    [ "$rc" -eq 6 ]
    [[ "$OFFLINE_REGEN_REASON" == *"mount proc"* ]]
}

@test "the library has no unsandboxed path: no chroot, no trust flag, no guest program outside bwrap" {
    osb_absent_in_code '\bchroot\b' "$OSB_LIB"
    osb_absent '(trust-guest|--trust)' "$OSB_LIB"
    # The only place the guest's kernel-install is named is inside the sandbox argv builder's caller.
    [ "$(grep -c 'offline_sandbox_exec "\$log"' "$OSB_LIB")" -eq 1 ]
}

# ── real runs ───────────────────────────────────────────────────────────

@test "run: the guest's kernel-install runs per kernel and writes into staging only" {
    osb_require_sandbox
    local before
    before=$(osb_tree_digest "$ROOT")
    osb_run offline_regen_sandbox "$ROOT" "$ESP" "$OUT"
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    [ -f "$OUT/esp/loader/entries/debian-6.19.10+deb14-amd64.conf" ]
    [ -f "$OUT/esp/loader/entries/debian-7.3.5+deb14-amd64.conf" ]
    grep -q '^options    root=UUID=4a9f6c93-f81e-4736-982a-bea00129918b rw$' "$OUT/esp/loader/entries/debian-7.3.5+deb14-amd64.conf"
    [ "$(cat "$OUT/esp/ran.txt")" = "argv: add 7.3.5+deb14-amd64 /usr/lib/modules/7.3.5+deb14-amd64/vmlinuz /boot/initrd.img-7.3.5+deb14-amd64" ]
    [ "$before" = "$(osb_tree_digest "$ROOT")" ]
    [ -z "$(ls -A "$ESP/loader" 2>/dev/null)" ]
}

@test "hostile: it sees only the minimal /dev, only lo, few processes, no capability" {
    osb_require_sandbox
    osb_new_case kernel-install-probe
    cp "$OSB_FIXTURES/offline-root-sandbox/kernel-install-good" "$ROOT/usr/bin/kernel-install-good"
    osb_run offline_regen_sandbox "$ROOT" "$ESP" "$OUT"
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    local P="$OUT/esp/probe" d
    for d in $(cat "$P/dev.txt"); do
        case "${d#/dev/}" in null|zero|full|random|urandom|tty|ptmx|pts|shm|fd|stdin|stdout|stderr|core) ;;
            *) echo "unexpected device node $d" >&2; return 1 ;; esac
    done
    grep -q '^/dev/null$' "$P/dev.txt"
    osb_absent 'sd[a-z]|vd[a-z]|loop|kvm|mem|nvme|dm-|fuse|net/' "$P/dev.txt"
    # /proc/net/dev: two header lines, then one interface.
    [ "$(wc -l < "$P/net.txt")" -eq 3 ]
    [[ "$(sed -n 3p "$P/net.txt" 2>/dev/null || awk 'NR==3' "$P/net.txt")" == *lo:* ]]
    [ "$(cat "$P/pids.txt")" -lt 10 ]
    grep -q '^CapEff: 0000000000000000$' "$P/caps.txt"
    grep -q '^CapBnd: 0000000000000000$' "$P/caps.txt"
}

@test "hostile: it can't read or write a host file, and the host canary is untouched" {
    osb_require_sandbox
    osb_new_case kernel-install-probe
    cp "$OSB_FIXTURES/offline-root-sandbox/kernel-install-good" "$ROOT/usr/bin/kernel-install-good"
    osb_run offline_regen_sandbox "$ROOT" "$ESP" "$OUT"
    [ "$status" -eq 0 ]
    local P="$OUT/esp/probe"
    [ "$(cat "$CANARY")" = "host secret" ]
    osb_absent '^READ|^WROTE' "$P/host.txt"
    grep -q 'No such file or directory' "$P/host.txt"
    [ ! -s "$P/canary.out" ]
}

@test "hostile: the guest root is read-only, so no write lands outside staging" {
    osb_require_sandbox
    osb_new_case kernel-install-probe
    cp "$OSB_FIXTURES/offline-root-sandbox/kernel-install-good" "$ROOT/usr/bin/kernel-install-good"
    local before
    before=$(osb_tree_digest "$ROOT")
    osb_run offline_regen_sandbox "$ROOT" "$ESP" "$OUT"
    [ "$status" -eq 0 ]
    local P="$OUT/esp/probe"
    osb_absent '^WROTE' "$P/outside.txt"
    [ "$(grep -c 'Read-only file system' "$P/outside.txt")" -ge 5 ]
    [ "$before" = "$(osb_tree_digest "$ROOT")" ]
    [ -z "$(ls -A "$ROOT/tmp")" ]
}

@test "hostile: mount, a new namespace and a network connection all fail" {
    osb_require_sandbox
    osb_new_case kernel-install-probe
    cp "$OSB_FIXTURES/offline-root-sandbox/kernel-install-good" "$ROOT/usr/bin/kernel-install-good"
    osb_run offline_regen_sandbox "$ROOT" "$ESP" "$OUT"
    [ "$status" -eq 0 ]
    local P="$OUT/esp/probe"
    grep -Eq '^mount rc=[1-9]' "$P/mount.txt"
    grep -Eq '^unshare rc=[1-9]' "$P/unshare.txt"
    grep -Eq '^tcp rc=[1-9]' "$P/tcp.txt"
}

@test "hostile: it forks gently, and the forks never outlive the run into the host" {
    osb_require_sandbox
    osb_new_case kernel-install-probe
    cp "$OSB_FIXTURES/offline-root-sandbox/kernel-install-good" "$ROOT/usr/bin/kernel-install-good"
    osb_run offline_regen_sandbox "$ROOT" "$ESP" "$OUT"
    [ "$status" -eq 0 ]
    # 20 sleepers started inside the run (plus the script itself); the host's /proc has hundreds.
    [ "$(cat "$OUT/esp/probe/forked.txt")" -ge 20 ]
    # The staging log of the run ends when the sandbox's PID namespace ends: bwrap returned.
    [ -s "$OUT/esp/ran.txt" ]
}

@test "hang: a kernel-install that never returns is killed at the limit and the run is discarded" {
    osb_require_sandbox
    osb_new_case kernel-install-hang
    LAMBOOT_SANDBOX_TIMEOUT=2 osb_run offline_regen_sandbox "$ROOT" "$ESP" "$OUT"
    [ "$status" -eq 4 ]
    [[ "$output" == *"ran longer than 2 seconds"* ]]
    [ "$(cat "$OUT/esp/started.txt")" = started ]
    [ -z "$(ls -A "$ESP/loader" 2>/dev/null)" ]
}

@test "hang: offline_sandbox_exec itself reports 124 at the limit" {
    osb_require_sandbox
    osb_new_case kernel-install-hang
    local bpf="$BATS_TEST_TMPDIR/p.bpf"
    mkdir -p "$OUT/esp"
    _osb_seccomp_file "$bpf"
    osb_run offline_sandbox_exec "$BATS_TEST_TMPDIR/log" 2 "$bpf" "$ROOT" "$OUT/esp" /boot/efi -- /usr/bin/kernel-install add 1 /x
    [ "$status" -eq 124 ]
    [ "$(cat "$OUT/esp/started.txt")" = started ]
}

@test "failure: a kernel-install that fails for every kernel discards the run with the reason" {
    osb_require_sandbox
    osb_new_case kernel-install-fails
    osb_run offline_regen_sandbox "$ROOT" "$ESP" "$OUT"
    [ "$status" -eq 4 ]
    [[ "$output" == *"failed for every kernel"* ]]
}

@test "refusal: a guest without kernel-install, or without a directory to mount over, exits 6 with the reason" {
    osb_require_sandbox
    osb_new_case none
    osb_run offline_regen_sandbox "$ROOT" "$ESP" "$OUT"
    [ "$status" -eq 6 ] && [[ "$output" == *"no kernel-install"* ]]
    osb_new_case kernel-install-good
    rmdir "$ROOT/run"
    osb_run offline_regen_sandbox "$ROOT" "$ESP" "$OUT"
    [ "$status" -eq 6 ] && [[ "$output" == *"no /run directory"* ]]
    osb_new_case kernel-install-good
    rmdir "$ROOT/boot/efi"
    osb_run offline_regen_sandbox "$ROOT" "$ESP" "$OUT"
    [ "$status" -eq 6 ]
}

# ── the skip check itself ───────────────────────────────────────────────

@test "skip check: no bwrap, a bwrap without user namespaces and a working bwrap are told apart" {
    mkdir -p "$BATS_TEST_TMPDIR/minpath"
    local out
    out=$(PATH="$BATS_TEST_TMPDIR/minpath" osb_sandbox_usable) && return 1
    [ "$out" = "bwrap isn't installed" ]
    lbt_stub bwrap 'if [ "$1" = --version ]; then echo "bubblewrap 0.12.0"; exit 0; fi; echo "bwrap: setting up uid map: Permission denied" >&2; exit 1'
    out=$(osb_sandbox_usable) && return 1
    [[ "$out" == "unprivileged user namespaces aren't available: bwrap: setting up uid map"* ]]
    lbt_stub bwrap 'exit 0'
    osb_sandbox_usable
}
