#!/usr/bin/env bats
# A test file uses the standard tools: sd, rg and fd aren't on a stock system
# or on the CI runner. A program a test needs beyond those goes through
# lbt_need, which names it in the skip.

load support/helpers

# A call in command position: at the start of a line, after a pipe, a list
# operator, $( or then/do, or as the command of run or xargs.
CALL='(^|[|;&(]|\$\(|[[:space:]](then|do|!)|(^|[[:space:]])(run|xargs)([[:space:]]+-[^[:space:]]+|[[:space:]]+!)*)[[:space:]]*(sd|rg|fd)[[:space:]]+[^=[:space:]]'

@test "no test file calls sd, rg or fd" {
    cd "$LBT_REPO"
    local hits
    hits=$(find tests pve/tests tools/tests -type f \( -name '*.bats' -o -name '*.bash' -o -name '*.sh' \) ! -name suite-standard-tools.bats -exec grep -nHE "$CALL" {} + | grep -vE '^[^:]+:[0-9]+:[[:space:]]*#' || true)
    [ -z "$hits" ] || { echo "$hits"; return 1; }
}

# The same for what ships. A tool that pipes through sd works on the machine it
# was written on and silently loses its output everywhere else: lamboot-migrate's
# preflight did, and every check's own finding went missing on a stock system.
@test "no shell program or library that ships calls sd, rg or fd" {
    cd "$LBT_REPO"
    local f hits=""
    while IFS= read -r f; do
        case "$f" in *.py|*.md|*.json|*.toml|*.tsv|*.txt|*.1|*.pl) continue ;; esac
        case "$(head -c 64 "$f" | head -n 1)" in
            '#!'*python*|'#!'*perl*) continue ;;
            '#!'*sh*) ;;
            *) case "$f" in *.sh|*.bash|Makefile|*/Makefile) ;; *) continue ;; esac ;;
        esac
        # "(fd %s)" is text in a printf format of the suite runner, not a call.
        hits+=$(grep -nHE "$CALL" "$f" | grep -vE '^[^:]+:[0-9]+:[[:space:]]*#' | grep -vF '(fd %s)' || true)
    done < <(find tools lib pve/tools pve/lib pve/share scripts publish contrib systemd packaging Makefile \
                 -type f ! -path 'tools/tests/*' 2>/dev/null)
    [ -z "$hits" ] || { echo "$hits"; return 1; }
}

@test "the check sees each form of a call" {
    local line
    for line in 'sd a b f' '  x | rg -v y' 'n=$(fd . dir)' 'run rg -c x f' 'run --separate-stderr sd a b' 'xargs -0 rg x' 'true && sd a b f'; do
        grep -qE "$CALL" <<< "$line" || { echo "missed: $line"; return 1; }
    done
    for line in 'for fd in 1 2' 'local fd=3' 'command -v sd' 'echo "$fd"' 'exec {fd}>&-'; do
        ! grep -qE "$CALL" <<< "$line" || { echo "false hit: $line"; return 1; }
    done
}

@test "lbt_need names the missing program" {
    run bash -c 'skip() { echo "skip: $*"; exit 0; }; lbt_need sh lbt-no-such-program; echo ran'
    [ "$output" = "skip: needs lbt-no-such-program, which isn't installed" ]
}
