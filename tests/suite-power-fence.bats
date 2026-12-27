#!/usr/bin/env bats
# The power fence (tests/support/power-fence.bash): no test can restart, power
# off or halt the machine it runs on. These tests prove the fence without ever
# having a real power command in reach: the "real" programs here are fakes in a
# scratch directory, declared as the system directory, that only write a marker.

load support/helpers

setup() {
    FAKE="$BATS_TEST_TMPDIR/system-bin"
    MARK="$BATS_TEST_TMPDIR/real-was-called"
    mkdir -p "$FAKE"
    for n in systemctl reboot shutdown poweroff halt kexec; do
        printf '#!/bin/bash\necho "%s $*" >> "%s"\n' "$n" "$MARK" > "$FAKE/$n"
        chmod +x "$FAKE/$n"
    done
    export LBT_POWER_FENCE_SYSTEM_DIRS="$FAKE"
    BASHBIN=$(command -v bash)
}

@test "in the suite every power command resolves to a stand-in, and the functions exist" {
    for n in systemctl reboot shutdown poweroff halt kexec init telinit; do
        [ "$(type -P "$n")" = "$LBT_POWER_FENCE_DIR/$n" ] || { echo "$n resolves to $(type -P "$n")"; return 1; }
    done
    for n in systemctl reboot shutdown poweroff halt kexec; do
        [ "$(type -t "$n")" = function ] || { echo "no function for $n"; return 1; }
    done
}

@test "the stand-ins on PATH refuse every power command with exit 97 and record it" {
    for call in "systemctl reboot" "systemctl poweroff" "systemctl --no-block reboot" "systemctl start x.service" "systemctl daemon-reload" "reboot" "shutdown -r now" "poweroff" "halt" "kexec -e"; do
        # sh has no exported functions, so only the PATH layer is in play.
        run env PATH="$LBT_POWER_FENCE_DIR:$FAKE" /bin/sh -c "$call"
        [ "$status" -eq 97 ] || { echo "$call exited $status: $output"; return 1; }
        [[ "$output" == *"test fence: refused"* ]]
    done
    [ ! -e "$MARK" ]
    grep -q '^systemctl reboot$' "$LBT_POWER_FENCE_LOG"
    grep -q '^shutdown -r now$' "$LBT_POWER_FENCE_LOG"
}

@test "a tool that resets PATH to the system directory still can't reach a real power command" {
    for call in "systemctl reboot" "reboot" "shutdown -r now" "poweroff" "halt" "kexec -e"; do
        run "$BASHBIN" -c 'PATH="$1"; '"$call" _ "$FAKE"
        [ "$status" -eq 97 ] || { echo "$call exited $status: $output"; return 1; }
    done
    [ ! -e "$MARK" ]
}

@test "the library's own runner can't reach a real systemctl reboot when a harness forgot the stand-in" {
    run "$BASHBIN" -c 'source "$1"; PATH="$2"; LAMBOOT_DRY_RUN=0; lamboot_run systemctl reboot' _ "$LBT_LIB" "$FAKE"
    [ "$status" -eq 97 ]
    [ ! -e "$MARK" ]
}

@test "a test's own recording stub ahead on PATH still gets the call" {
    mkdir -p "$BATS_TEST_TMPDIR/stubs"
    printf '#!/bin/bash\necho "systemctl $*" >> "%s"\n' "$BATS_TEST_TMPDIR/stub.log" > "$BATS_TEST_TMPDIR/stubs/systemctl"
    chmod +x "$BATS_TEST_TMPDIR/stubs/systemctl"
    run "$BASHBIN" -c 'PATH="$1:$PATH"; systemctl reboot' _ "$BATS_TEST_TMPDIR/stubs"
    [ "$status" -eq 0 ]
    grep -q '^systemctl reboot$' "$BATS_TEST_TMPDIR/stub.log"
    [ ! -e "$MARK" ]
}

@test "a read-only systemctl verb goes through to the program behind the fence" {
    run env PATH="$LBT_POWER_FENCE_DIR:$FAKE" /bin/sh -c 'systemctl is-system-running'
    [ "$status" -eq 0 ]
    grep -q '^systemctl is-system-running$' "$MARK"
}

@test "the check fails when a power command resolves to a real program" {
    run "$BASHBIN" -c 'source "$1"; PATH="$2"; lbt_power_fence_check' _ "$LBT_REPO/tests/support/power-fence.bash" "$FAKE"
    [ "$status" -eq 1 ]
    [[ "$output" == *"resolves to the real program"* ]]
}

@test "every run-as-root wrapper refuses to run a tool without the fence" {
    for w in "$LBT_REPO"/tests/fixtures/small/*/as-root.sh "$LBT_REPO"/pve/tests/support/as-root.sh; do
        run env -u LBT_POWER_FENCE_DIR "$BASHBIN" "$w" /nonexistent-tool --version
        [ "$status" -eq 98 ] || { echo "$w exited $status: $output"; return 1; }
    done
    run env -u LBT_POWER_FENCE_DIR python3 "$LBT_REPO/tests/fixtures/small/nvram-clone384/as-root.py" /dev/null --version
    [ "$status" -eq 98 ]
}

@test "the suite refuses to start on a machine marked as not for tests" {
    mkdir -p "$BATS_TEST_TMPDIR/fake/tests/support"
    cp "$LBT_REPO/tests/setup_suite.bash" "$BATS_TEST_TMPDIR/fake/tests/"
    cp "$LBT_REPO/tests/support/suite.bash" "$LBT_REPO/tests/support/power-fence.bash" "$BATS_TEST_TMPDIR/fake/tests/support/"
    printf '@test "never runs" { echo ran > "%s"; }\n' "$BATS_TEST_TMPDIR/ran" > "$BATS_TEST_TMPDIR/fake/tests/x.bats"
    echo "this is where the sessions run" > "$BATS_TEST_TMPDIR/no-tests"
    run env LBT_NO_TESTS_EXTRA="$BATS_TEST_TMPDIR/no-tests" bats "$BATS_TEST_TMPDIR/fake/tests/x.bats"
    [ "$status" -ne 0 ] || { echo "status=$status"; echo "$output"; return 1; }
    [[ "$output" == *"marked as not for tests"* ]] || { echo "status=$status"; echo "$output"; return 1; }
    [ ! -e "$BATS_TEST_TMPDIR/ran" ]
}

@test "the suite refuses to start as root, unless it is told to" {
    unshare -r true 2>/dev/null || skip "needs unprivileged user namespaces"
    mkdir -p "$BATS_TEST_TMPDIR/fake/tests/support"
    cp "$LBT_REPO/tests/setup_suite.bash" "$BATS_TEST_TMPDIR/fake/tests/"
    cp "$LBT_REPO/tests/support/"{suite.bash,power-fence.bash,sleep-shim.sh} "$BATS_TEST_TMPDIR/fake/tests/support/"
    printf '@test "runs" { echo ran > "%s"; }\n' "$BATS_TEST_TMPDIR/ran" > "$BATS_TEST_TMPDIR/fake/tests/x.bats"
    run unshare -r env -u LBT_ALLOW_ROOT bats "$BATS_TEST_TMPDIR/fake/tests/x.bats"
    [ "$status" -ne 0 ] || { echo "status=$status"; echo "$output"; return 1; }
    [[ "$output" == *"does not start as root"* ]] || { echo "status=$status"; echo "$output"; return 1; }
    [ ! -e "$BATS_TEST_TMPDIR/ran" ]
    run unshare -r env LBT_ALLOW_ROOT=1 bats "$BATS_TEST_TMPDIR/fake/tests/x.bats"
    [ "$status" -eq 0 ] || { echo "status=$status"; echo "$output"; return 1; }
    [ -e "$BATS_TEST_TMPDIR/ran" ]
}

@test "no test drops the fence: env -i and a bare PATH appear only where listed" {
    # Each of these runs a tool only with --version or --help, or a library
    # function that never reaches a power command. A new one needs a line here.
    allowed='tests/packaging-inline.bats tests/packaging-channels.bats tests/packaging-standalone.bats tests/packaging-install.bats tests/lib-json-safety.bats tests/lib-backup-mutation.bats tests/lib-run-lock-extras.bats tests/suite-stdin-timeout-sweep.bats tests/suite-power-fence.bats'
    cd "$LBT_REPO"
    bad=""
    while IFS=: read -r file _; do
        case " $allowed " in *" $file "*) continue ;; esac
        bad+="$file "
    done < <(grep -rnE 'env -i|PATH="?/[a-z]' tests pve/tests --include='*.bats' --include='*.bash' --include='*.sh' | grep -v 'PATH=.*\$\{\?PATH' | grep -vE 'PYTHONPATH|_PATH=')
    [ -z "$bad" ] || { echo "these reset PATH or the environment and aren't listed: $bad"; return 1; }
}
