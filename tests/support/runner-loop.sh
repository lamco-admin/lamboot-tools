#!/bin/bash
# runner-loop.sh N: run scripts/run-all-tests.sh N times against the small fake
# repository that tests/suite-runner.bats builds for its serial-file test, each
# time under a bound, under CPU load of its own, and when one run is still going
# after 15 seconds, record what every process of it is waiting on (process tree,
# wait channels, descriptors, and who holds the pipes a bats reads) before killing it.
#
#   LOOP_BATS_TEST_TIMEOUT=300  export BATS_TEST_TIMEOUT to the run (the merge gate does)
#   LOOP_PLAIN=1                no tests/setup_suite.bash in the fake repository
#   LOOP_LOAD=N                 N busy loops during the run (default 16)
#   LOOP_KEEP=DIR               where the diagnostics go (default a new directory under TMPDIR)
set -u
N=${1:-20}
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
W=${LOOP_KEEP:-${TMPDIR:-/var/tmp}/runner-loop.$$.$RANDOM}
mkdir -p "$W"
pids=()
for ((i = 0; i < ${LOOP_LOAD:-8}; i++)); do
    ( while :; do :; done ) &
    pids+=($!)
done
trap 'kill "${pids[@]}" 2>/dev/null' EXIT


fail=0
for ((i = 1; i <= N; i++)); do
    F=$W/f$i
    mkdir -p "$F/scripts" "$F/tests" "$F/pve/tests" "$F/tools/tests" "$F/tmp"
    cp "$REPO/scripts/run-all-tests.sh" "$F/scripts/"
    mkdir -p "$F/tests/support"
    cp "$REPO/tests/support/power-fence.bash" "$F/tests/support/"
    if [[ -z "${LOOP_PLAIN:-}" ]]; then
        # the layout of the real repository: the suite's own setup and its sleep stand-in
        cp "$REPO/tests/setup_suite.bash" "$F/tests/"
        cp "$REPO/tests/support/suite.bash" "$REPO/tests/support/sleep-shim.sh" "$F/tests/support/"
    fi
    printf '@test "fine" { true; }\n' > "$F/tests/ok.bats"
    printf '# bats file_tags=serial\n# serial: shares a fixed name\n@test "alone" { true; }\n' > "$F/tests/alone.bats"
    envs=(TMPDIR="$F/tmp")
    [[ -n "${LOOP_BATS_TEST_TIMEOUT:-}" ]] && envs+=(BATS_TEST_TIMEOUT="$LOOP_BATS_TEST_TIMEOUT")
    start=$SECONDS
    env "${envs[@]}" timeout -k 3 60 setsid bash "$F/scripts/run-all-tests.sh" --only bats-tests --jobs 3 \
        --keep-logs "$F/logs" < /dev/null > "$F/out" 2>&1 &
    p=$!
    for ((t = 0; t < 150; t++)); do kill -0 "$p" 2>/dev/null || break; sleep 0.1; done
    if kill -0 "$p" 2>/dev/null; then
        {
            echo "=== iteration $i still running after 15 s"
            pstree -ap "$p"
            for q in $(pstree -p "$p" | grep -o '([0-9]*)' | tr -d '()'); do
                echo "--- $q wchan=$(cat /proc/$q/wchan 2>/dev/null) $(tr '\0' ' ' < /proc/$q/cmdline | cut -c1-110)"
                ino=$(readlink /proc/$q/fd/0 2>/dev/null | grep -o 'pipe:\[[0-9]*\]')
                [[ -n "$ino" ]] || continue
                echo "    reads $ino; every process holding it:"
                for h in /proc/[0-9]*; do
                    for fd in "$h"/fd/*; do
                        [[ "$(readlink "$fd" 2>/dev/null)" == "$ino" ]] || continue
                        hp=${h#/proc/}
                        echo "      pid $hp fd ${fd##*/} ppid=$(awk '/^PPid/ {print $2}' "$h/status" 2>/dev/null) wchan=$(cat "$h/wchan" 2>/dev/null) children=[$(pgrep -P "$hp" | tr '\n' ' ')] $(tr '\0' ' ' < "$h/cmdline" 2>/dev/null | cut -c1-90)"
                    done
                done
            done
        } > "$W/diag$i.txt" 2>&1
    fi
    wait "$p"; rc=$?
    if [[ $rc -ne 0 ]]; then
        echo "iteration $i: exit $rc after $((SECONDS - start)) s"
        fail=$((fail + 1))
        cp "$F/out" "$W/out$i.txt" 2>/dev/null
    fi
    rm -rf "$F"
done
echo "runner-loop: $N iterations, $fail not clean (diagnostics in $W)"
[[ $fail -eq 0 ]]
