#!/usr/bin/env bats
# git doesn't carry an empty directory. A fixture tree with one in a developer's
# working copy passes there and fails in a clean checkout (three Python tests did
# exactly that), so every directory under the test trees must hold at least one
# file git tracks (a .gitkeep counts), and a test or fixture must not create a
# directory inside the repository that its own run leaves empty.

bats_require_minimum_version 1.5.0

setup() {
    REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
    cd "$REPO"
    git rev-parse --is-inside-work-tree >/dev/null 2>&1 || skip "not a git work tree"
}

@test "every directory in the test and fixture trees holds a tracked file" {
    local dir bad=""
    while IFS= read -r dir; do
        git check-ignore -q "$dir" && continue
        [ -n "$(git ls-files -- "$dir" | head -n 1)" ] || bad+="$dir"$'\n'
    done < <(find tests pve/tests tools/tests -type d ! -name __pycache__ ! -name .pytest_cache ! -path '*/__pycache__/*' ! -path '*/.pytest_cache/*' | sort)
    [ -z "$bad" ] || { printf 'directories git would not carry (add a .gitkeep):\n%s' "$bad"; return 1; }
}

@test "every fixture directory a test names exists in git, not only on disk" {
    # Paths written as tests/fixtures/... or fixtures/small/... in a .bats file or
    # a Python test must resolve to a tracked file or a directory with one.
    local ref bad="" path
    while IFS= read -r ref; do
        path="$ref"
        [ -e "$path" ] || [ -e "tests/$ref" ] || continue
        [ -e "$path" ] || path="tests/$ref"
        [ -n "$(git ls-files -- "$path" | head -n 1)" ] || bad+="$path"$'\n'
    done < <(grep -rhoE '(tests/)?fixtures/small/[A-Za-z0-9_./-]+' tests/*.bats tests/integration pve/tests tools/tests 2>/dev/null | sed -E 's|[./]+$||' 2>/dev/null | sort -u)
    [ -z "$bad" ] || { printf 'named by a test and untracked:\n%s' "$bad"; return 1; }
}
