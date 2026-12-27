#!/usr/bin/env bats
# Rules that keep the suite safe to run unattended and in parallel. The central
# pieces (tests/setup_suite.bash and tests/support/suite.bash) cover stdin, the
# per-test timeout and processes left behind; these tests find what they can't
# cover by looking at the test files themselves.

bats_require_minimum_version 1.5.0

setup() {
    REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
    cd "$REPO"
    # every test file and harness file, except this one (it names what it forbids)
    mapfile -t SUITE_FILES < <(find tests pve/tests -type f \( -name '*.bats' -o -name '*.bash' -o -name '*.sh' \) \
        ! -name 'suite-guards.bats' | sort)
}

@test "every directory of .bats files has a setup_suite.bash that loads the shared suite setup" {
    local dir
    while IFS= read -r dir; do
        [ -f "$dir/setup_suite.bash" ] || { echo "$dir has .bats files and no setup_suite.bash"; return 1; }
        grep -q 'support/suite.bash' "$dir/setup_suite.bash" || { echo "$dir/setup_suite.bash doesn't source support/suite.bash"; return 1; }
        grep -q 'lbt_suite_up' "$dir/setup_suite.bash" && grep -q 'lbt_suite_down' "$dir/setup_suite.bash" \
            || { echo "$dir/setup_suite.bash doesn't call lbt_suite_up and lbt_suite_down"; return 1; }
    done < <(find tests pve/tests -name '*.bats' -printf '%h\n' | sort -u)
}

@test "no test file or harness reaches the terminal or a pty tool (the suite's stdin is /dev/null)" {
    # A file that has to prove what a tool does on a real terminal says so with a
    # line "# pty-under-timeout: REASON". It may use script(1) only, and every
    # script line must sit under timeout, so a regression fails the test and
    # can't hang the suite. Everything else in it is held to the same rule.
    local hits="" f one
    for f in "${SUITE_FILES[@]}"; do
        if grep -qE '^# pty-under-timeout: .+' "$f"; then
            one=$(grep -nE '\bscript +-[a-z]*c' "$f" | grep -vE 'timeout [0-9]+ +script ' || true)
            [ -z "$one" ] || hits+="$f (script without timeout):"$'\n'"$one"$'\n'
            one=$(grep -nE '\bexpect +-|\bunbuffer\b|\bstty\b|<&0|</dev/stdin|\bsudo +-S\b' "$f" || true)
        else
            one=$(grep -nE '/dev/tty|\bscript +-[a-z]*c|\bexpect +-|\bunbuffer\b|\bstty\b|<&0|</dev/stdin|\bsudo +-S\b' "$f" || true)
        fi
        [ -z "$one" ] || hits+="$f:"$'\n'"$one"$'\n'
    done
    [ -z "$hits" ] || { printf 'terminal use in the test files:\n%s\n' "$hits"; return 1; }
}

@test "a passphrase fed to lamboot-signing-keys through a pipe or here-document runs under setsid" {
    # The tool asks on the controlling terminal (/dev/tty), not on stdin, so
    # feeding stdin doesn't answer it and with a terminal attached the test waits
    # for a person. setsid leaves no terminal to ask on: the tool then exits 7.
    local hits
    hits=$(grep -nE '(SK_TOOL|TOOL|lamboot-signing-keys)"? +generate.*(<<|<\()|\| *"?\$(SK_)?TOOL"? +generate|\| *(setsid +)?"?\$(SK_)?TOOL"? +generate' "${SUITE_FILES[@]}" | grep -v 'setsid' || true)
    [ -z "$hits" ] || { printf 'stdin fed to a tool that reads the terminal, without setsid:\n%s\n' "$hits"; return 1; }
}

@test "no run command has its own stdin closed (<&-) outside the quotes; use < /dev/null" {
    # With descriptor 0 closed, bats's `run` opens its capture pipe on the lowest
    # free descriptor, which is 0, so the command's stdin is its own stdout pipe.
    # A prompt that reads stdin then waits forever: the process is that pipe's own
    # writer, so there's never an end of file. A serial suite sat 20 minutes on it.
    # Closing stdin INSIDE the quoted command (bash -c 'tool <&-') is fine.
    local hits
    hits=$(grep -nE -e '^[[:space:]]*([A-Za-z_]+=[^ ]+[[:space:]]+)*run\b.*[[:space:]]0?<&-([[:space:]]+[0-9]*>(&[0-9-]+|[^ ]+))*[[:space:]]*$' "${SUITE_FILES[@]}" || true)
    [ -z "$hits" ] || { printf 'a `run` with stdin closed hangs on any read of stdin; write < /dev/null instead:\n%s\n' "$hits"; return 1; }
}

@test "a file that starts a background job also kills it and waits for it" {
    local f bad=""
    for f in "${SUITE_FILES[@]}"; do
        grep -qE '[^&|>]\s*&\s*(#.*)?$' "$f" || continue
        { grep -qE '\bkill\b' "$f" && grep -qE '\bwait\b' "$f"; } || bad+="$f "
    done
    [ -z "$bad" ] || { echo "background job without kill and wait: $bad"; return 1; }
}

@test "no test file or harness names a fixed port or a fixed lock or pid file under /tmp, /var/tmp or /run" {
    local hits
    hits=$(grep -nE '(--port|PORT=|:)[ =]?[0-9]{4,5}\b.*(listen|bind|serve|nc |socat|http)|/(tmp|var/tmp|run)/[A-Za-z0-9_.-]*\.(lock|pid|sock)\b' "${SUITE_FILES[@]}" || true)
    [ -z "$hits" ] || { printf 'a shared name under a world-shared directory:\n%s\n' "$hits"; return 1; }
}

@test "every file tagged serial says why, in a comment on the next line" {
    local f line bad=""
    for f in "${SUITE_FILES[@]}"; do
        grep -q '^# bats file_tags=.*serial' "$f" || continue
        line=$(grep -A1 '^# bats file_tags=.*serial' "$f" | tail -n 1)
        [[ "$line" == "# serial:"* ]] || bad+="$f "
    done
    [ -z "$bad" ] || { echo "serial tag with no '# serial: reason' line after it: $bad"; return 1; }
}
