#!/usr/bin/env bats
# scripts/run-all-tests.sh against a small repository of its own: it reports one
# line per suite and a final PASS or FAIL, fails on a failing test, ends a suite
# that hangs, and kills what a suite leaves behind (and fails for it).

bats_require_minimum_version 1.5.0

load support/gone

setup() {
    lbt_need setsid
    lbt_need bats
    FAKE="$BATS_TEST_TMPDIR/fake"
    mkdir -p "$FAKE/scripts" "$FAKE/tests" "$FAKE/pve/tests" "$FAKE/tools/tests" "$BATS_TEST_TMPDIR/tmp"
    cp "$BATS_TEST_DIRNAME/../scripts/run-all-tests.sh" "$FAKE/scripts/"
    mkdir -p "$FAKE/tests/support"
    cp "$BATS_TEST_DIRNAME/support/power-fence.bash" "$FAKE/tests/support/"
    printf '@test "fine" { true; }\n' > "$FAKE/tests/ok.bats"
    printf '@test "fine too" { true; }\n' > "$FAKE/pve/tests/ok.bats"
    printf 'def test_a():\n    assert True\n' > "$FAKE/tools/tests/test_a.py"
    printf '#!/bin/bash\necho "All claims backed."\n' > "$FAKE/scripts/verify-claims.sh"
    chmod +x "$FAKE/scripts/verify-claims.sh"
    export TMPDIR="$BATS_TEST_TMPDIR/tmp"
    # bats's own `bats` on PATH inside a test is the libexec one, which needs a function only the wrapper exports
    BATS_WRAPPER=$(type -ap bats | grep -v '/libexec/' | head -n 1)
    [ -n "$BATS_WRAPPER" ] || skip "no installed bats wrapper on PATH"
    mkdir -p "$BATS_TEST_TMPDIR/wrapper-bin"
    ln -s "$BATS_WRAPPER" "$BATS_TEST_TMPDIR/wrapper-bin/bats"
    export PATH="$BATS_TEST_TMPDIR/wrapper-bin:$PATH"
}

@test "every suite passes: one line each, a final PASS and exit 0" {
    run --separate-stderr timeout 120 "$FAKE/scripts/run-all-tests.sh" --jobs 2
    [ "$status" -eq 0 ] || { echo "$output"; echo "$stderr"; return 1; }
    [[ "$output" == *"PASS bats-tests"*"1 ok, 0 not ok"* ]]
    [[ "$output" == *"PASS bats-pve"* ]]
    [[ "$output" == *"PASS pytest"*"1 passed"* ]]
    [[ "$output" == *"PASS verify-claims"*"All claims backed."* ]]
    [[ "$output" == *"PASS run-all-tests"* ]]
}

@test "a failing test fails the run: FAIL line, the failing test named, exit 1" {
    printf '@test "broken" { false; }\n' > "$FAKE/tests/bad.bats"
    run --separate-stderr timeout 120 "$FAKE/scripts/run-all-tests.sh" --only bats-tests
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL bats-tests"* ]]
    [[ "$output" == *"FAIL run-all-tests"* ]]
    [[ "$stderr" == *"not ok"*"broken"* ]]
}

@test "a suite that hangs is ended at --suite-timeout and fails" {
    printf '@test "waits" {\n    sleep 600 3>&- &\n    echo $! > "%s"\n    wait\n}\n' "$BATS_TEST_TMPDIR/hung.pid" > "$FAKE/tests/hang.bats"
    run --separate-stderr timeout 120 "$FAKE/scripts/run-all-tests.sh" --only bats-tests --suite-timeout 4
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL bats-tests"*"timed out after 4s"* ]]
    # it says what the suite was waiting on before it kills it
    [[ "$stderr" == *"exceeded its 4s bound; what it was waiting on"* ]] || { echo "$stderr"; return 1; }
    [[ "$stderr" == *"sleep 600"* ]] || { echo "$stderr"; return 1; }
    local pid i
    pid=$(cat "$BATS_TEST_TMPDIR/hung.pid")
    for i in 1 2 3 4 5; do gone "$pid" && break; sleep 0.2; done
    gone "$pid"
}

@test "a process a suite leaves behind is killed and fails the run" {
    printf '@test "leaks" {\n    sleep 602 3>&- >/dev/null 2>&1 &\n    echo $! > "%s"\n}\n' "$BATS_TEST_TMPDIR/leaked.pid" > "$FAKE/tests/leak.bats"
    run --separate-stderr timeout 120 "$FAKE/scripts/run-all-tests.sh" --only bats-tests
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL leftover"* ]]
    local pid i
    pid=$(cat "$BATS_TEST_TMPDIR/leaked.pid")
    for i in 1 2 3 4 5; do gone "$pid" && break; sleep 0.2; done
    gone "$pid"
}

@test "the logs are kept where --keep-logs says and nothing is left in TMPDIR" {
    run --separate-stderr timeout 120 "$FAKE/scripts/run-all-tests.sh" --jobs 2 --keep-logs "$BATS_TEST_TMPDIR/logs"
    [ "$status" -eq 0 ] || { echo "$output"; echo "$stderr"; return 1; }
    [ -s "$BATS_TEST_TMPDIR/logs/bats-tests.log" ]
    [ -s "$BATS_TEST_TMPDIR/logs/pytest.log" ]
    [ -z "$(find "$TMPDIR" -mindepth 1 -maxdepth 1)" ]
}

@test "a file tagged serial runs after the parallel ones, on its own" {
    printf '# bats file_tags=serial\n# serial: shares a fixed name\n@test "alone" { true; }\n' > "$FAKE/tests/alone.bats"
    run --separate-stderr timeout 120 "$FAKE/scripts/run-all-tests.sh" --only bats-tests --jobs 3 --keep-logs "$BATS_TEST_TMPDIR/logs"
    [ "$status" -eq 0 ] || { echo "$output"; echo "$stderr"; return 1; }
    [[ "$output" == *"2 ok, 0 not ok"* ]]
    [ "$(grep -n 'alone' "$BATS_TEST_TMPDIR/logs/bats-tests.log" | cut -d: -f1)" -gt "$(grep -n 'fine' "$BATS_TEST_TMPDIR/logs/bats-tests.log" | head -n 1 | cut -d: -f1)" ]
}

@test "a test that runs past --test-timeout is killed with what it started, and reported as failed" {
    printf '@test "blocks" {\n    sleep 603 3>&- &\n    echo $! > "%s"\n    wait\n}\n' "$BATS_TEST_TMPDIR/blocked.pid" > "$FAKE/tests/blocks.bats"
    run --separate-stderr timeout 120 "$FAKE/scripts/run-all-tests.sh" --only bats-tests --test-timeout 3
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL bats-tests"* ]]
    [[ "$stderr" == *"a test has run for"*"bound 3s"* ]] || { echo "$stderr"; return 1; }
    local pid i
    pid=$(cat "$BATS_TEST_TMPDIR/blocked.pid")
    for i in 1 2 3 4 5; do gone "$pid" && break; sleep 0.2; done
    gone "$pid"
}

@test "a bats run with no test running and no output is called stalled, and what it waits on is shown" {
    # Nothing but bats itself is running after the last test: the same signature as
    # bats waiting for end of file on a pipe that something left open.
    printf '@test "ends" { true; }\nteardown_file() {\n    sleep 604 &\n    echo $! > "%s"\n    wait\n}\n' "$BATS_TEST_TMPDIR/holder.pid" > "$FAKE/tests/holder.bats"
    run --separate-stderr timeout 120 "$FAKE/scripts/run-all-tests.sh" --only bats-tests --stall-timeout 4
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL bats-tests"*"stalled"* ]] || { echo "$output"; echo "$stderr"; return 1; }
    [[ "$stderr" == *"has had no test running and written nothing for 4s"* ]] || { echo "$stderr"; return 1; }
    [[ "$stderr" == *"sleep 604"* ]] || { echo "$stderr"; return 1; }
    local pid i
    pid=$(cat "$BATS_TEST_TMPDIR/holder.pid")
    for i in 1 2 3 4 5; do gone "$pid" && break; sleep 0.2; done
    gone "$pid"
}
