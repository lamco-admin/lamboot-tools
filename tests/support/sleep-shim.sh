#!/bin/bash
# Installed as `sleep` first on PATH by tests/support/suite.bash.
#
# bats's per-test timeout (BATS_TEST_TIMEOUT) starts a watchdog subshell that runs
# `sleep $BATS_TEST_TIMEOUT &` and waits for it. When a test ends before the watchdog
# has installed its signal handler, bats's abort signal is lost, and the watchdog and
# its sleep outlive the test (both seen in the process table of a stuck run, the
# watchdog reparented to init). They inherit bats's output pipes, so the bats that
# reads them waits for end of file until the sleep ends, 300 seconds by default: a run
# that should take a second sat there.
#
# For that one call, this releases every inherited descriptor above 2 (bash's own 255
# for the script aside), points stdout and stderr at /dev/null, and ends as soon as
# the test the watchdog belongs to is gone, which also ends the watchdog. Every other
# sleep is the real one.
self_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# A suite that a test runs inside this one puts its own stand-in on PATH as well.
# Each has to pass over every stand-in, known by the fifo beside it: when it passed
# over only itself, the two handed the call to each other without end, and a process
# that is always between two programs is easily missed by the suite's clean-up.
real=""
while IFS= read -r real; do
    [[ -p "${real%/*}/hold.fifo" ]] || break
    real=""
done < <(type -ap sleep)
[[ -n "$real" ]] || { echo "sleep stand-in: no real sleep on PATH" >&2; exit 127; }

if [[ $# -eq 1 && "$1" == "${BATS_TEST_TIMEOUT:-}" && "$1" =~ ^[0-9]+$ ]]; then
    parent=$PPID
    case "$({ tr '\0' ' ' < "/proc/$parent/cmdline"; } 2>/dev/null)" in
        *bats-exec-test*)
            # The watchdog (parent) belongs to a test (grandparent). When the test is gone
            # the watchdog is reparented, so its own parent changes.
            read -r _ _ _ grand _ < "/proc/$parent/stat"
            # Already orphaned (its test ended before this started): nothing to wait for.
            case "$({ tr '\0' ' ' < "/proc/$grand/cmdline"; } 2>/dev/null)" in
                *bats-exec-test*) ;;
                *) exit 0 ;;
            esac
            for fd in /proc/$$/fd/*; do
                n=${fd##*/}
                [[ "$n" =~ ^[0-9]+$ ]] && (( n > 2 && n != 255 )) && eval "exec $n>&-" 2>/dev/null
            done
            exec 1>/dev/null 2>/dev/null
            # A read with a timeout on a fifo nothing writes to waits without a child
            # process, so bats's kill of this script leaves nothing behind.
            [[ -p "$self_dir/hold.fifo" ]] || exit 0
            exec 9<> "$self_dir/hold.fifo"
            end=$((SECONDS + $1))
            while (( SECONDS < end )); do
                read -r _ _ _ now _ < "/proc/$parent/stat" 2>/dev/null || exit 0
                [[ "$now" == "$grand" ]] || exit 0
                read -r -t 0.5 -u 9 _ || true
            done
            exit 0
            ;;
    esac
fi
exec "$real" "$@"
