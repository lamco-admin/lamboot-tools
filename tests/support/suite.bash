# Suite-wide setup and teardown, shared by tests/setup_suite.bash,
# tests/integration/setup_suite.bash and pve/tests/setup_suite.bash.
#
# bats runs setup_suite once, in the process that later starts every test file,
# so what it exports and what it does to that process's descriptors reaches every
# test, whether the files run one after another or under --jobs.
#
#   stdin       /dev/null for the whole suite. A serial `bats` run hands tests
#               the caller's stdin (a terminal, or a pipe that never closes), and
#               the library's confirmation prompts read it: a test that reaches
#               one without feeding it input would wait forever.
#   timeout     none here. bats's own BATS_TEST_TIMEOUT is no longer set: its
#               watchdog can lose a race with a very short test and leave an orphan
#               that holds bats's output pipe open for the whole timeout. The runner
#               (scripts/run-all-tests.sh --test-timeout) bounds each test instead.
#               A caller who sets BATS_TEST_TIMEOUT anyway is covered by the sleep
#               stand-in below.
#   sudo        a stand-in first on PATH. A developer machine often has
#               passwordless sudo, and a test that reached the real one would
#               run a tool as root. Tests that stub sudo put theirs ahead of it.
#   power       no test can restart, power off or halt the machine, or start or
#               stop a real unit: see power-fence.bash. The suite also refuses
#               to start on a machine marked as not for tests.
#   root        the suite is for an ordinary user and refuses to start as root.
#               As root the tools ignore the variables that point them at a
#               test's own directories (LAMBOOT_EFIVARS_DIR, LAMBOOT_BACKUP_ROOT
#               and others), so hundreds of tests would fail and some would read
#               the machine itself. LBT_ALLOW_ROOT=1 starts it anyway, for the
#               few tests that need root, on a machine that's there for that.
#   sleep       a stand-in for bats's own watchdog sleep (sleep-shim.sh), which
#               otherwise outlives a very short test and holds bats's output pipe
#               open for the whole timeout.
#   lock file   one per suite run, not /run/user/UID/lamboot-tools.lock, which
#               every concurrent run of the suite on the machine would share.
#   no cores    a child of a test that aborts writes no core file. bats itself
#               does: it stops each test's timeout watchdog with SIGABRT, and a
#               test that ends before the watchdog has set its trap leaves a core.
#   neutral     HOME and the XDG directories in the suite directory, one locale,
#               time zone and umask, the checkout's library, and no installed
#               lamboot program on PATH: see lbt_suite_neutral_env.
#   sweep       every process the suite starts inherits LBT_SUITE_DIR, so at the
#               end whatever is still alive is found by that variable, killed and
#               reported as a failure of teardown_suite.

# shellcheck source=tests/support/power-fence.bash
source "${BASH_SOURCE[0]%/*}/power-fence.bash"
LBT_SUITE_CHECKOUT=$(cd "${BASH_SOURCE[0]%/*}/../.." && pwd -P)

# lbt_need PROGRAM...: skip the test, by name, unless every program is
# installed. A test never passes without having run what it claims.
lbt_need() {
    local p
    for p in "$@"; do
        command -v "$p" >/dev/null 2>&1 || skip "needs $p, which isn't installed"
    done
}

# lbt_flip_byte FILE OFFSET: damage FILE at OFFSET. A fixed letter is already the
# byte there once in 256 archives, and then nothing is damaged; this one differs.
lbt_flip_byte() {
    local was
    was=$(od -An -tu1 -j "$2" -N 1 -- "$1") && [[ -n "$was" ]] || return 1
    printf "\\$(printf '%03o' $(( (was + 1) % 256 )))" | dd of="$1" bs=1 seek="$2" conv=notrunc status=none
}

# lbt_suite_neutral_env: nothing of the developer's account or machine reaches a
# test through the environment. A test that needs another value sets its own.
lbt_suite_neutral_env() {
    export HOME="$LBT_SUITE_DIR/home"
    export XDG_CONFIG_HOME="$HOME/.config" XDG_STATE_HOME="$HOME/.local/state"
    export XDG_CACHE_HOME="$HOME/.cache" XDG_DATA_HOME="$HOME/.local/share"
    export XDG_RUNTIME_DIR="$LBT_SUITE_DIR/run"
    mkdir -p "$XDG_CONFIG_HOME" "$XDG_STATE_HOME" "$XDG_CACHE_HOME" "$XDG_DATA_HOME" || return 1
    mkdir -m 0700 "$XDG_RUNTIME_DIR" || return 1
    export LC_ALL=C.UTF-8 LANG=C.UTF-8 TZ=UTC
    unset LANGUAGE
    umask 022
    export LAMBOOT_LIB_DIR="$LBT_SUITE_CHECKOUT/lib"
    lbt_suite_hide_installed
}

# lbt_suite_hide_installed: a PATH directory outside the checkout that holds a
# lamboot-* program is replaced by a directory of links to everything else in
# it, so an installed copy can't answer for the checkout.
lbt_suite_hide_installed() {
    local d real shadow out="" n=0
    local -a dirs
    IFS=: read -r -a dirs <<< "$PATH"
    for d in "${dirs[@]}"; do
        [[ -n "$d" ]] || continue
        if real=$(cd "$d" 2>/dev/null && pwd -P) && [[ "$real/" != "$LBT_SUITE_CHECKOUT/"* ]] \
                && compgen -G "$real/lamboot-*" >/dev/null; then
            shadow="$LBT_SUITE_DIR/shadow/$((n++))"
            mkdir -p "$shadow" || return 1
            find "$real" -mindepth 1 -maxdepth 1 ! -name 'lamboot-*' -exec ln -s -t "$shadow" -- {} + || return 1
            d="$shadow"
        fi
        out+="${out:+:}$d"
    done
    export PATH="$out"
    hash -r
}

lbt_suite_up() {
    local why
    # A suite started from inside another one (the suite's own tests do that)
    # inherits its parent's LBT_SUITE_DIR. Forget it first, so a suite that
    # refuses to start never sweeps or removes its parent's directory.
    unset LBT_SUITE_DIR
    if why=$(lbt_no_tests_reason); then
        printf 'This machine is marked as not for tests, so the suite does not start (%s). Run it in a test VM.\n' "$why" >&2
        return 1
    fi
    if [[ $EUID -eq 0 && "${LBT_ALLOW_ROOT:-}" != 1 ]]; then
        printf 'The suite is for an ordinary user and does not start as root: As root the tools ignore the test directories. LBT_ALLOW_ROOT=1 starts it anyway, for single tests that need root in a test VM.\n' >&2
        return 1
    fi
    exec </dev/null
    ulimit -c 0

    LBT_SUITE_DIR="${TMPDIR:-/tmp}/lbt-suite.$$.$RANDOM"
    mkdir -m 0700 "$LBT_SUITE_DIR" || return 1
    export LBT_SUITE_DIR
    mkdir -p "$LBT_SUITE_DIR/bin"

    printf '#!/bin/sh\necho "sudo: a test reached the real sudo; stub it first on PATH" >&2\nexit 1\n' > "$LBT_SUITE_DIR/bin/sudo"
    chmod +x "$LBT_SUITE_DIR/bin/sudo"
    cp "${BASH_SOURCE[0]%/*}/sleep-shim.sh" "$LBT_SUITE_DIR/bin/sleep"
    mkfifo "$LBT_SUITE_DIR/bin/hold.fifo"
    export PATH="$LBT_SUITE_DIR/bin:$PATH"

    lbt_power_fence_install "$LBT_SUITE_DIR/bin" || return 1
    lbt_suite_neutral_env || return 1
    export -f lbt_need lbt_flip_byte
    lbt_power_fence_check || return 1

    : "${LAMBOOT_LOCK_FILE:=$LBT_SUITE_DIR/lamboot-tools.lock}"
    export LAMBOOT_LOCK_FILE
}

# lbt_suite_stragglers: PIDs of live processes that inherited this suite's
# LBT_SUITE_DIR, minus this shell and its ancestors and the bats machinery.
# With the argument "forks": only the forks of a test's own shell. Until such a
# fork starts a program it has the command line of bats-exec-test, so a job a test
# left behind can't be told from bats's watchdog, except that the watchdog ends.
lbt_suite_stragglers() {
    [[ -n "${LBT_SUITE_DIR:-}" ]] || return 0
    local file pid skip cmdline forks=${1:-}
    local -A ancestor=()
    pid=$$
    while [[ -n "$pid" && "$pid" != 0 ]]; do
        ancestor[$pid]=1
        pid=$(awk '/^PPid:/ { print $2 }' "/proc/$pid/status" 2>/dev/null)
    done
    # One grep across every environment; reading /proc/PID/environ is allowed
    # only for the caller's own processes, which is the set that matters.
    while IFS= read -r file; do
        pid=${file#/proc/}
        pid=${pid%/environ}
        skip=${ancestor[$pid]:-}
        [[ -z "$skip" ]] || continue
        cmdline=$(tr '\0' ' ' < "/proc/$pid/cmdline" 2>/dev/null) || continue
        [[ -n "$cmdline" ]] || continue
        if [[ -n "$forks" ]]; then
            [[ "$cmdline" != *bats-exec-test* ]] || printf '%s\n' "$pid"
            continue
        fi
        case "$cmdline" in
            *bats-core/*|*/parallel\ *|*bats-format*|'grep -alF '*) continue ;;
            # bats's own per-test watchdog (or its sleep stand-in, which ends within half a
            # second of its test), signalled away just after the test ends
            *"sleep ${BATS_TEST_TIMEOUT:-0} ") continue ;;
        esac
        printf '%s\n' "$pid"
    done < <(grep -alF -- "LBT_SUITE_DIR=$LBT_SUITE_DIR" /proc/[0-9]*/environ 2>/dev/null)
}

lbt_suite_down() {
    [[ -n "${LBT_SUITE_DIR:-}" ]] || return 0
    local -a left=()
    local -a forks=()
    local pid i cmd desc=""
    # Every test has ended, so a fork of a test's shell is a watchdog on its way
    # out, or a job that hasn't started its program yet, or one that never will.
    for ((i = 0; i < 75; i++)); do
        mapfile -t forks < <(lbt_suite_stragglers forks)
        ((${#forks[@]})) || break
        sleep 0.2
    done
    mapfile -t left < <(lbt_suite_stragglers)
    left+=("${forks[@]}")
    if ((${#left[@]})); then
        for pid in "${left[@]}"; do
            cmd=$(tr '\0' ' ' < "/proc/$pid/cmdline" 2>/dev/null)
            desc+="${pid}:$(cut -c1-100 <<< "${cmd//"$LBT_SUITE_DIR/"/}") "
        done
        kill -TERM "${left[@]}" 2>/dev/null || true
        for i in 1 2 3 4 5 6 7 8 9 10; do
            mapfile -t left < <(lbt_suite_stragglers; lbt_suite_stragglers forks)
            ((${#left[@]})) || break
            sleep 0.2
        done
        ((${#left[@]})) && kill -KILL "${left[@]}" 2>/dev/null
    fi
    rm -rf "$LBT_SUITE_DIR"
    if [[ -n "$desc" ]]; then
        printf 'processes started by the suite were still alive at its end (killed now): %s\n' "$desc" >&2
        return 1
    fi
    return 0
}
