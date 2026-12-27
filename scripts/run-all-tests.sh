#!/bin/bash
# run-all-tests.sh: every test suite of the repository, safe to run unattended.
#
#   scripts/run-all-tests.sh [--jobs N] [--clean-checkout] [--keep-logs DIR]
#                            [--suite-timeout SECONDS] [--shuffle] [--only NAME[,NAME]]
#
# Suites (one summary line each, then a final PASS or FAIL line; exit 0 only
# when every suite passed and nothing was left running):
#
#   bats-tests    bats tests/*.bats
#   bats-pve      bats pve/tests/*.bats
#   pytest        python3 -m pytest tools/tests
#   verify-claims scripts/verify-claims.sh
#
# Each suite runs in its own session (setsid), so it has no controlling
# terminal and no tool can ask for one, with stdin from /dev/null, under a
# timeout. Every process the run starts inherits LBT_RUN_ID; when a suite ends
# its whole process group is killed, and a last sweep by that variable finds
# anything that left the group. A leftover fails the run.
#
# --jobs N          bats --jobs N (default: 4). Files tagged `serial` ("# bats
#                   file_tags=serial") run one after another, after the parallel files.
# --clean-checkout  test a fresh checkout of HEAD (git doesn't carry empty
#                   directories or ignored files, so what only a working copy has
#                   fails here as it would for a user), in a directory beside the
#                   repository, outside /tmp and /var/tmp, which some tests remap;
#                   it is removed afterwards. Uncommitted changes aren't tested.
# --keep-logs DIR   copy each suite's log to DIR (made if missing); a failing
#                   suite's log tail is always printed.
# --shuffle         run the test files in a random order (finds order dependence).
# --suite-timeout   seconds each suite may run (default 1200).
# --test-timeout    seconds one bats test may run before the runner kills it (default 300);
#                   bats reports it as failed. bats's own BATS_TEST_TIMEOUT isn't used.
# --stall-timeout   seconds a bats suite may have no test running and write nothing
#                   before the runner calls it stalled and kills it (default 30).

# A machine marked as not for tests runs none of this: see tests/support/power-fence.bash.
# shellcheck source=tests/support/power-fence.bash
source "$(cd "$(dirname "$0")/.." && pwd)/tests/support/power-fence.bash"
if _lbt_why=$(lbt_no_tests_reason); then
    printf 'This machine is marked as not for tests (%s). Run this in a test VM.\n' "$_lbt_why" >&2
    exit 3
fi

set -uo pipefail
set +m
shopt -s extglob

SELF=$(readlink -f "${BASH_SOURCE[0]}")
REPO=$(cd "$(dirname "$SELF")/.." && pwd)

JOBS=4
CLEAN=0
KEEP_LOGS=""
SHUFFLE=0
SUITE_TIMEOUT=${LBT_SUITE_TIMEOUT:-1200}
TEST_TIMEOUT=${LBT_TEST_TIMEOUT:-300}
STALL_SECONDS=${LBT_STALL_SECONDS:-30}
ONLY=""

usage() { awk 'NR > 1 && /^$/ { exit } NR > 1 { sub(/^# ?/, ""); print }' "$SELF"; }

while [[ $# -gt 0 ]]; do
    case "$1" in
        --jobs) JOBS="${2:?--jobs needs a number}"; shift 2 ;;
        --jobs=*) JOBS="${1#*=}"; shift ;;
        --clean-checkout) CLEAN=1; shift ;;
        --keep-logs) KEEP_LOGS="${2:?--keep-logs needs a directory}"; shift 2 ;;
        --keep-logs=*) KEEP_LOGS="${1#*=}"; shift ;;
        --suite-timeout) SUITE_TIMEOUT="${2:?--suite-timeout needs seconds}"; shift 2 ;;
        --test-timeout) TEST_TIMEOUT="${2:?--test-timeout needs seconds}"; shift 2 ;;
        --stall-timeout) STALL_SECONDS="${2:?--stall-timeout needs seconds}"; shift 2 ;;
        --shuffle) SHUFFLE=1; shift ;;
        --only) ONLY="${2:?--only needs suite names}"; shift 2 ;;
        -h|--help) usage; exit 0 ;;
        *) printf 'run-all-tests: unknown option %s\n' "$1" >&2; exit 1 ;;
    esac
done
[[ "$JOBS" =~ ^[0-9]+$ && "$JOBS" -ge 1 ]] || { echo "run-all-tests: --jobs needs a positive number" >&2; exit 1; }
[[ "$TEST_TIMEOUT" =~ ^[0-9]+$ && "$STALL_SECONDS" =~ ^[0-9]+$ ]] || { echo "run-all-tests: --test-timeout and --stall-timeout need a number of seconds" >&2; exit 1; }
[[ "$SUITE_TIMEOUT" =~ ^[0-9]+$ ]] || { echo "run-all-tests: --suite-timeout needs a number of seconds" >&2; exit 1; }
command -v setsid >/dev/null 2>&1 || { echo "run-all-tests: setsid (util-linux) is required" >&2; exit 1; }

LBT_RUN_ID="lbt-run-$$-$(date +%s)"
export LBT_RUN_ID
RUN_TMP="${TMPDIR:-/tmp}/lbt-run.$$.$RANDOM"
mkdir -m 0700 "$RUN_TMP" || exit 1
CLEAN_DIR=""
declare -a GROUPS_STARTED=()
SWEPT=0
SWEPT_WHAT=""

# marked_pids [real]: the live processes that inherited LBT_RUN_ID, other than this
# shell. With "real", also leave out bats's per-test watchdog and its sleep: when a test
# ends before the watchdog has installed its signal handler, bats's own signal
# kills the watchdog and orphans its `sleep`, which is not something a test left.
marked_pids() {
    local file pid cmd
    while IFS= read -r file; do
        pid=${file#/proc/}; pid=${pid%/environ}
        [[ "$pid" == "$$" || "$pid" == "$BASHPID" ]] && continue
        cmd=$({ tr '\0' ' ' < "/proc/$pid/cmdline"; } 2>/dev/null)
        case "$cmd" in
            ''|'grep -alF '*) continue ;;
        esac
        if [[ "${1:-}" == real ]]; then
            [[ "$cmd" == *"sleep ${BATS_TEST_TIMEOUT:-300} " ]] && continue
            # the watchdog subshell itself is a fork of bats-exec-test and shows as one
            [[ "$cmd" == "bash /usr/libexec/bats-core/bats-exec-test "* || "$cmd" == *"/bats-core/bats-exec-test "* ]] && continue
        fi
        printf '%s\n' "$pid"
    done < <(grep -alF -- "LBT_RUN_ID=$LBT_RUN_ID" /proc/[0-9]*/environ 2>/dev/null)
}

# run_sweep [COUNT]: kill what the run started that is still alive, by session (GNU
# parallel gives each job a process group of its own, so a group kill misses
# them) and then by the marker every descendant inherited. With COUNT, first give
# bats's own helpers a moment to end by themselves (they are signaled away just
# as a suite finishes), then count what's left as leftovers.
run_sweep() {
    local pg i pid
    local -a left=()
    if [[ "${1:-}" == count ]]; then
        for i in 1 2 3 4 5 6 7 8 9 10; do
            mapfile -t left < <(marked_pids real)
            ((${#left[@]})) || break
            sleep 0.2
        done
        SWEPT=$((SWEPT + ${#left[@]}))
        for pid in "${left[@]}"; do
            SWEPT_WHAT+=" [$pid: $({ tr '\0' ' ' < "/proc/$pid/cmdline"; } 2>/dev/null | cut -c1-80)]"
        done
    fi
    for pg in "${GROUPS_STARTED[@]}"; do
        pkill -TERM -s "$pg" 2>/dev/null
    done
    mapfile -t left < <(marked_pids)
    ((${#left[@]})) && kill -TERM "${left[@]}" 2>/dev/null
    sleep 0.3
    for pg in "${GROUPS_STARTED[@]}"; do
        pkill -KILL -s "$pg" 2>/dev/null
    done
    mapfile -t left < <(marked_pids)
    ((${#left[@]})) && kill -KILL "${left[@]}" 2>/dev/null
    return 0
}

cleanup() {
    run_sweep
    [[ -z "$CLEAN_DIR" ]] || rm -rf "$CLEAN_DIR"
    rm -rf "$RUN_TMP"
}
trap 'cleanup; exit 130' INT TERM
trap cleanup EXIT

if (( CLEAN )); then
    git -C "$REPO" rev-parse --verify -q HEAD >/dev/null || { echo "run-all-tests: --clean-checkout needs a git repository with a commit" >&2; exit 1; }
    git -C "$REPO" diff --quiet HEAD -- 2>/dev/null || echo "run-all-tests: note: uncommitted changes aren't in a clean checkout of HEAD" >&2
    # Beside the repository, never under /tmp or /var/tmp (some tests remap those).
    CLEAN_DIR="$(dirname "$REPO")/.lbt-clean.$$.$RANDOM"
    mkdir -m 0700 "$CLEAN_DIR" || exit 1
    git clone -q --no-hardlinks --no-checkout "$REPO" "$CLEAN_DIR/repo" \
        && git -C "$CLEAN_DIR/repo" checkout -q --detach "$(git -C "$REPO" rev-parse HEAD)" \
        || { echo "run-all-tests: could not make the clean checkout" >&2; exit 1; }
    ROOT="$CLEAN_DIR/repo"
else
    ROOT="$REPO"
fi

# files_for DIR: the .bats files in DIR (parallel list, then serial list), optionally shuffled.
files_for() {
    local dir="$1" f
    local -a all=()
    while IFS= read -r f; do all+=("$f"); done < <(cd "$ROOT" && printf '%s\n' "$dir"/*.bats)
    if (( SHUFFLE )); then
        mapfile -t all < <(printf '%s\n' "${all[@]}" | shuf)
    fi
    for f in "${all[@]}"; do
        grep -q '^# bats file_tags=.*\bserial\b' "$ROOT/$f" || printf 'parallel %s\n' "$f"
    done
    for f in "${all[@]}"; do
        grep -q '^# bats file_tags=.*\bserial\b' "$ROOT/$f" && printf 'serial %s\n' "$f"
    done
}

# bats_script DIR: the command line of the bats suite for DIR, as a script body.
bats_script() {
    local dir="$1" kind f
    local -a par=() ser=()
    while read -r kind f; do
        if [[ "$kind" == parallel ]]; then par+=("$f"); else ser+=("$f"); fi
    done < <(files_for "$dir")
    printf 'rc=0\n'
    if ((${#par[@]})); then
        printf 'bats --tap --print-output-on-failure --jobs %q' "$JOBS"
        printf ' %q' "${par[@]}"
        printf ' || rc=1\n'
    fi
    if ((${#ser[@]})); then
        printf 'bats --tap --print-output-on-failure'
        printf ' %q' "${ser[@]}"
        printf ' || rc=1\n'
    fi
    printf 'exit $rc\n'
}

# run_suite NAME SCRIPT: a session of its own (so no controlling terminal), stdin
# from /dev/null, output to a file (RUN_TMP/NAME.log, never a pipe an orphan could
# hold open). Sets SUITE_RC and SUITE_SECONDS. The session leader writes its own
# pid, which is the id of the session the suite lives in, so the session can be
# inspected and killed.
#
# The runner never waits unbounded. It polls the suite instead of blocking in wait,
# and three things end a wait, each printing what the suite's processes were
# waiting on first (the kernel wait channel of each, from ps):
#   - the suite runs past SUITE_TIMEOUT: the session is killed, exit status 124;
#   - one test runs past TEST_TIMEOUT: that test's process tree is killed, and bats
#     reports it as failed (this is the per-test bound; it replaces bats's own
#     BATS_TEST_TIMEOUT, whose watchdog can orphan a process that holds bats's
#     output pipe open);
#   - a bats suite has no test running and has written nothing for STALL_SECONDS,
#     which means bats is waiting for end of file on a pipe something left open: the
#     session is killed, exit status 125.
# The timeout(1) around the suite is a last bound, 30 seconds after the first, in
# case the runner itself is stopped.
run_suite() {
    local name="$1" body="$2" log="$RUN_TMP/$1.log" pgfile="$RUN_TMP/$1.pgid" t0 pid pg deadline i
    local next_scan=0 last_active last_size size now
    mkdir -p "$RUN_TMP/tmp-$name"
    t0=$SECONDS
    deadline=$((SECONDS + SUITE_TIMEOUT))
    last_active=$SECONDS
    last_size=-1
    (
        cd "$ROOT" || exit 99
        export TMPDIR="$RUN_TMP/tmp-$name" BATS_TMPDIR="$RUN_TMP/tmp-$name" PYTHONDONTWRITEBYTECODE=1
        exec setsid bash -c 'echo $$ > "$1"; shift; exec timeout -k 15 "$@"' _ "$pgfile" \
            "$((SUITE_TIMEOUT + 30))" bash -c "$body" < /dev/null > "$log" 2>&1
    ) &
    pid=$!
    VERDICT=0
    while kill -0 "$pid" 2>/dev/null; do
        now=$SECONDS
        pg=$(cat "$pgfile" 2>/dev/null) || pg=$pid
        if (( now >= deadline )); then
            VERDICT=124
            show_waiting "$name" "$pg" "exceeded its ${SUITE_TIMEOUT}s bound"
        elif (( now >= next_scan )); then
            next_scan=$((now + 2))
            size=$(stat -c %s "$log" 2>/dev/null || echo 0)
            if scan_tests "$name" "$pg" || [[ "$size" != "$last_size" ]]; then
                last_active=$now
            fi
            last_size=$size
            if [[ "$name" == bats-* ]] && (( now - last_active >= STALL_SECONDS )); then
                VERDICT=125
                show_waiting "$name" "$pg" "has had no test running and written nothing for ${STALL_SECONDS}s (bats is waiting on a pipe something left open)"
            fi
        fi
        if (( VERDICT )); then
            for i in TERM KILL; do
                pkill "-$i" -s "$pg" 2>/dev/null
                sleep 0.5
            done
            break
        fi
        sleep 0.2
    done
    wait "$pid"
    SUITE_RC=$?
    (( VERDICT )) && SUITE_RC=$VERDICT
    SUITE_SECONDS=$((SECONDS - t0))
    pg=$(cat "$pgfile" 2>/dev/null) || pg=$pid
    GROUPS_STARTED+=("$pg")
    run_sweep count
}

# scan_tests NAME SESSION: kill the process tree of any bats test that has run longer
# than TEST_TIMEOUT. Exit 0 when a bats test process is running at all.
scan_tests() {
    local name="$1" pg="$2" pid ppid et args running=1 parent_args
    local -A argsof=() parentof=() age=()
    while read -r pid ppid et args; do
        [[ "$args" == *bats-core/bats-exec-test* ]] || continue
        argsof[$pid]=$args; parentof[$pid]=$ppid; age[$pid]=$et
        running=0
    done < <(ps -o pid=,ppid=,etimes=,args= -s "$pg" 2>/dev/null)
    for pid in "${!age[@]}"; do
        (( age[$pid] > TEST_TIMEOUT )) || continue
        # a forked subshell of a test (run, a command substitution) has a bats-exec-test parent
        parent_args=${argsof[${parentof[$pid]}]:-}
        [[ -z "$parent_args" ]] || continue
        printf 'run-all-tests: %s: a test has run for %ss (bound %ss), killing it and what it started: %s\n' \
            "$name" "${age[$pid]}" "$TEST_TIMEOUT" "$(cut -c1-160 <<< "${argsof[$pid]}")" >&2
        kill_tree "$pid"
    done
    return $running
}

# kill_tree PID: TERM, then KILL, for PID and everything below it.
kill_tree() {
    local -a all=("$1")
    local i=0 child
    while (( i < ${#all[@]} )); do
        for child in $(pgrep -P "${all[$i]}" 2>/dev/null); do all+=("$child"); done
        i=$((i + 1))
    done
    kill -TERM "${all[@]}" 2>/dev/null
    sleep 1
    kill -KILL "${all[@]}" 2>/dev/null
    return 0
}

# show_waiting NAME SESSION REASON: what the suite's processes are blocked on, on
# stderr, including who holds each pipe a process is reading.
show_waiting() {
    local pid ino h fd
    {
        printf 'run-all-tests: %s %s; what it was waiting on (kernel wait channel per process):\n' "$1" "$3"
        ps -o pid=,ppid=,stat=,etimes=,wchan:24=,args= -s "$2" 2>/dev/null | cut -c1-200 | head -n 40
        for pid in $(ps -o pid= -s "$2" 2>/dev/null); do
            ino=$(readlink "/proc/$pid/fd/0" 2>/dev/null)
            [[ "$ino" == pipe:* ]] || continue
            printf 'run-all-tests: process %s reads %s, which is also open in:' "$pid" "$ino"
            for h in /proc/[0-9]*; do
                for fd in "$h"/fd/*; do
                    [[ "$(readlink "$fd" 2>/dev/null)" == "$ino" ]] && printf ' %s(fd %s)' "${h#/proc/}" "${fd##*/}"
                done
            done
            printf '\n'
        done
        printf 'run-all-tests: the last lines the suite wrote:\n'
        tail -n 5 "$RUN_TMP/$1.log" 2>/dev/null | cut -c1-200
    } >&2
}

declare -A SUMMARY=()
FAILED=0

# summarize NAME: one line from the TAP (or text) log.
summarize() {
    local name="$1" log="$RUN_TMP/$1.log" ok not skip line
    case "$name" in
        bats-*)
            ok=$(grep -c '^ok ' "$log"); not=$(grep -c '^not ok ' "$log"); skip=$(grep -c '^ok .* # skip' "$log")
            line="$ok ok, $not not ok, $skip skipped"
            ;;
        pytest) line=$(tail -n 1 "$log" | tr -d '=') ; line=${line# } ;;
        *) line=$(tail -n 1 "$log" | cut -c1-100); line=${line//$'\033'\[*([0-9;])m/} ;;
    esac
    printf '%s' "$line"
}

want() { [[ -z "$ONLY" ]] || [[ ",$ONLY," == *",$1,"* ]]; }

run_one() {
    local name="$1" body="$2" status line
    want "$name" || return 0
    run_suite "$name" "$body"
    line=$(summarize "$name")
    status=PASS
    if (( SUITE_RC != 0 )); then
        status=FAIL
        FAILED=1
        [[ "$SUITE_RC" == 124 || "$SUITE_RC" == 137 ]] && line="$line (timed out after ${SUITE_TIMEOUT}s)"
        [[ "$SUITE_RC" == 125 ]] && line="$line (stalled: no test running and no output for ${STALL_SECONDS}s)"
    fi
    if [[ "$name" == bats-* ]] && grep -q '^not ok ' "$RUN_TMP/$name.log"; then status=FAIL; FAILED=1; fi
    if [[ "$name" == bats-* ]] && ! grep -q '^ok ' "$RUN_TMP/$name.log"; then status=FAIL; FAILED=1; line="$line (no test ran)"; fi
    printf '%-4s %-14s %4ss  %s\n' "$status" "$name" "$SUITE_SECONDS" "$line"
    if [[ "$status" == FAIL ]]; then
        { grep -E '^not ok ' "$RUN_TMP/$name.log" | head -n 20; echo "--- last lines of the $name log:"; tail -n 15 "$RUN_TMP/$name.log"; } >&2
    fi
    if [[ -n "$KEEP_LOGS" ]]; then
        mkdir -p "$KEEP_LOGS" && cp "$RUN_TMP/$name.log" "$KEEP_LOGS/$name.log"
    fi
}

START=$SECONDS
run_one bats-tests "$(bats_script tests)"
run_one bats-pve "$(bats_script pve/tests)"
run_one pytest 'python3 -m pytest tools/tests -q -p no:cacheprovider'
run_one verify-claims 'bash scripts/verify-claims.sh'

if (( SWEPT > 0 )); then
    printf 'FAIL leftover       %s process(es) started by the run were still alive and have been killed:%s\n' "$SWEPT" "$SWEPT_WHAT"
    FAILED=1
fi

if (( FAILED )); then
    printf 'FAIL run-all-tests (%ss, jobs %s%s)\n' "$((SECONDS - START))" "$JOBS" "$([[ $CLEAN == 1 ]] && printf ', clean checkout')"
    exit 1
fi
printf 'PASS run-all-tests (%ss, jobs %s%s)\n' "$((SECONDS - START))" "$JOBS" "$([[ $CLEAN == 1 ]] && printf ', clean checkout')"
exit 0
