#!/usr/bin/env bats
# What tests/setup_suite.bash promises every test: stdin is /dev/null, a test that
# blocks is killed by the per-test timeout, and a process a test leaves behind is
# found and killed at the end of the suite, which then fails. Each case runs a
# small suite of its own (a copy of the same setup files) so a regression shows
# here and never hangs the run: every nested run sits under `timeout`.

bats_require_minimum_version 1.5.0

load support/gone

setup() {
    lbt_need ps
    MINI="$BATS_TEST_TMPDIR/mini"
    mkdir -p "$MINI/support" "$BATS_TEST_TMPDIR/ntmp"
    cp "$BATS_TEST_DIRNAME/setup_suite.bash" "$MINI/"
    cp "$BATS_TEST_DIRNAME/support/suite.bash" "$BATS_TEST_DIRNAME/support/power-fence.bash" \
        "$BATS_TEST_DIRNAME/support/sleep-shim.sh" "$MINI/support/"
    mkfifo "$BATS_TEST_TMPDIR/never"
}

# nested [ENV=VALUE...] -- BATS_ARGS...: a bats run in a clean environment whose
# stdin is a pipe that never reaches end of file (a fifo this shell holds open
# for both reading and writing).
nested() {
    local -a envs=()
    while [ "$1" != "--" ]; do envs+=("$1"); shift; done
    shift
    # inside a test, PATH leads with bats's libexec directory, whose `bats` needs
    # a function that only the installed wrapper exports
    local bin
    bin=$(type -ap bats | grep -v '/libexec/' | head -n 1)
    [ -n "$bin" ] || skip "no installed bats wrapper on PATH"
    run --separate-stderr bash -c '
        exec 5<>"$1"; shift
        env -i HOME="$HOME" PATH="$PATH" TMPDIR="$1" "${@:2}" <&5' _ \
        "$BATS_TEST_TMPDIR/never" "$BATS_TEST_TMPDIR/ntmp" \
        "${envs[@]}" timeout 180 "$bin" "$@"
}

@test "every test gets /dev/null as stdin, serial or parallel, whatever the caller held" {
    printf '@test "stdin" {\n    [ "$(readlink /proc/$$/fd/0)" = /dev/null ]\n}\n' > "$MINI/probe-a.bats"
    cp "$MINI/probe-a.bats" "$MINI/probe-b.bats"
    lbt_need parallel
    nested -- "$MINI"
    [ "$status" -eq 0 ] || { echo "$output"; echo "$stderr"; return 1; }
    nested -- --jobs 2 "$MINI"
    [ "$status" -eq 0 ] || { echo "$output"; echo "$stderr"; return 1; }
}

@test "a test that blocks is killed at BATS_TEST_TIMEOUT and reported, with its child gone" {
    printf '@test "blocks" {\n    sleep 600 3>&- &\n    echo $! > "%s"\n    wait\n}\n' "$BATS_TEST_TMPDIR/blocked.pid" > "$MINI/hang.bats"
    # Long enough that a busy machine has written the pid before the kill, and
    # far shorter than the sleep it has to cut short.
    nested BATS_TEST_TIMEOUT=10 -- "$MINI"
    [ "$status" -ne 0 ]
    [[ "$output" == *"not ok 1 blocks"*"timeout after 10s"* ]] || { echo "$output"; return 1; }
    # The kill is sent before bats returns; the process is gone a moment later,
    # and on a loaded machine that moment can outlast the return.
    local pid i
    pid=$(cat "$BATS_TEST_TMPDIR/blocked.pid")
    for i in $(seq 60); do gone "$pid" && break; sleep 0.5; done
    gone "$pid" || { ps -o pid,ppid,stat,etimes,args -p "$pid"; echo "$output"; echo "$stderr"; return 1; }
}

@test "a job that hasn't started its program when the suite ends is found all the same" {
    # A fork of a test's shell has bats's own command line until it execs. One of
    # these execs only after the test has ended, the other one never does.
    printf '@test "leaks" {\n    ( exec 9<> "%s"; read -r -t 3 -u 9 _ || true; exec "$(type -ap sleep | tail -n 1)" 602 ) 3>&- >/dev/null 2>&1 &\n    echo $! > "%s"\n    ( exec 9<> "%s"; read -r -t 600 -u 9 _ ) 3>&- >/dev/null 2>&1 &\n    echo $! > "%s"\n}\n' \
        "$BATS_TEST_TMPDIR/never" "$BATS_TEST_TMPDIR/late.pid" "$BATS_TEST_TMPDIR/never" "$BATS_TEST_TMPDIR/fork.pid" > "$MINI/fork.bats"
    nested -- "$MINI"
    [ "$status" -ne 0 ]
    [[ "$output$stderr" == *"still alive at its end"* ]] || { echo "$output"; echo "$stderr"; return 1; }
    local f pid i
    for f in late fork; do
        pid=$(cat "$BATS_TEST_TMPDIR/$f.pid")
        for i in 1 2 3 4 5 6 7 8 9 10; do gone "$pid" && break; sleep 0.2; done
        gone "$pid" || { ps -o pid,ppid,stat,etimes,args -p "$pid"; return 1; }
    done
}

@test "sleep in a suite that runs inside another one is the real sleep" {
    [ "$(command -v sleep)" = "$LBT_SUITE_DIR/bin/sleep" ] || skip "this run has no suite stand-in for sleep"
    # The stand-in is a script called sleep, so its name says nothing; the program does.
    cat > "$MINI/sleeps.bats" <<'MINI'
@TEST@ "sleeps" {
    sleep 603 3>&- &
    local p=$! i bash_exe
    bash_exe=$(readlink -f /bin/bash)
    for i in $(seq 100); do
        [ "$(readlink /proc/$p/exe)" = "$bash_exe" ] || break
        read -r -t 0.1 -u 9 _ 9<> "$BATS_TEST_DIRNAME/../never" || true
    done
    echo "runs: $(readlink /proc/$p/exe)"
    [ "$(readlink /proc/$p/exe)" != "$bash_exe" ]
    kill $p
}
MINI
    sed -i 's/^@TEST@/@test/' "$MINI/sleeps.bats"
    nested -- "$MINI"
    [ "$status" -eq 0 ] || { echo "$output"; echo "$stderr"; return 1; }
}

@test "a dead child nobody has reaped counts as gone, and a live one doesn't" {
    local z parent listed dead live
    # The parent execs into a program that never waits, so its dead child stays.
    bash -c 'sleep 0.1 & echo $! > "$1"; exec sleep 30' _ "$BATS_TEST_TMPDIR/z.pid" 3>&- &
    parent=$!
    sleep 1
    z=$(cat "$BATS_TEST_TMPDIR/z.pid")
    listed=0 dead=0 live=0
    kill -0 "$z" && listed=1
    gone "$z" && dead=1
    gone "$parent" || live=1
    kill "$parent"; wait "$parent" || true
    [ "$listed$dead$live" = 111 ]
}

@test "a process a test leaves behind is killed at the end of the suite and fails it" {
    # the real sleep, not the suite's stand-in (which is a script for a moment before it execs)
    printf '@test "leaks" {\n    "$(type -ap sleep | tail -n 1)" 601 3>&- >/dev/null 2>&1 &\n    echo $! > "%s"\n}\n' "$BATS_TEST_TMPDIR/leaked.pid" > "$MINI/leak.bats"
    nested -- "$MINI"
    [ "$status" -ne 0 ]
    [[ "$output$stderr" == *"still alive at its end"*"sleep 601"* ]] || { echo "$output"; echo "$stderr"; return 1; }
    local pid i
    pid=$(cat "$BATS_TEST_TMPDIR/leaked.pid")
    for i in 1 2 3 4 5; do gone "$pid" && break; sleep 0.2; done
    gone "$pid"
}

@test "the real sudo is out of reach: a test that calls it gets a refusal" {
    run --separate-stderr sudo -n true
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"real sudo"* ]]
}

@test "bats's watchdog and its sleep can't outlive their test holding bats's output pipe" {
    # With BATS_TEST_TIMEOUT set, bats forks a watchdog that runs `sleep $BATS_TEST_TIMEOUT
    # &`. A very short test can end before the watchdog is ready, and then the watchdog
    # and its sleep stay behind with bats's output pipes open, so the bats that reads
    # them waits for the whole timeout (the runner's own test sat for minutes). The
    # suite's sleep stand-in lets go of those descriptors and ends with the test.
    [ "$(command -v sleep)" = "$LBT_SUITE_DIR/bin/sleep" ] || skip "this run has no suite stand-in for sleep"
    printf '#!/bin/bash\nsleep "$BATS_TEST_TIMEOUT" & echo $! > "$1"\nwait\n' > "$BATS_TEST_TMPDIR/watchdog.sh"
    exec 7> "$BATS_TEST_TMPDIR/held"
    BATS_TEST_TIMEOUT=300 bash -c '(exec -a bats-exec-test bash "$1" "$2") & wait' _ \
        "$BATS_TEST_TMPDIR/watchdog.sh" "$BATS_TEST_TMPDIR/sleep.pid" 3>&- &
    local test_shell=$! i pid
    for i in $(seq 50); do [ -s "$BATS_TEST_TMPDIR/sleep.pid" ] && break; sleep 0.1; done
    pid=$(cat "$BATS_TEST_TMPDIR/sleep.pid")
    sleep 0.3
    # it holds neither bats's pipes nor this test's descriptor 7
    ! ls -l "/proc/$pid/fd" | grep -e '/held' -e 'pipe:' -e 'socket:'
    # the test ends (killed outright, so nothing is cleaned up)
    kill -KILL "$test_shell"
    wait "$test_shell" 2>/dev/null || true
    for i in $(seq 40); do gone "$pid" && break; sleep 0.1; done
    gone "$pid"
    exec 7>&-
}

@test "bats's watchdog that starts after its test has ended doesn't keep bats's output pipe either" {
    # The other half of the same race: the test is gone before the watchdog reaches
    # its sleep, so the watchdog is already an orphan when the stand-in starts.
    [ "$(command -v sleep)" = "$LBT_SUITE_DIR/bin/sleep" ] || skip "this run has no suite stand-in for sleep"
    printf '#!/bin/bash\nsleep 1\nsleep "$BATS_TEST_TIMEOUT" & echo $! > "$1"\nwait\n' > "$BATS_TEST_TMPDIR/late-watchdog.sh"
    BATS_TEST_TIMEOUT=300 bash -c '(exec -a bats-exec-test bash "$1" "$2") & exit 0' _ \
        "$BATS_TEST_TMPDIR/late-watchdog.sh" "$BATS_TEST_TMPDIR/late.pid" 3>&-
    local i pid
    for i in $(seq 60); do [ -s "$BATS_TEST_TMPDIR/late.pid" ] && break; sleep 0.1; done
    pid=$(cat "$BATS_TEST_TMPDIR/late.pid")
    for i in $(seq 40); do gone "$pid" && break; sleep 0.1; done
    gone "$pid"
}
