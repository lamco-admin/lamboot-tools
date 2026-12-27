# shellcheck shell=bash
# What only the development repository holds, and the one way a test of it is
# left out elsewhere (the public repository, the release tarball). In the
# development repository nothing here is skipped: a subject that is missing
# there fails the test.

LBT_DEV_ONLY_ROOT="$(cd "${BASH_SOURCE[0]%/*}/../.." && pwd)"

LBT_DEV_ONLY=(
    publish
    docs/handoff
    docs/findings/_source
    docs/SPEC-LAMBOOT-TOOLKIT-V1.md
    docs/SPEC-LAMBOOT-ESP.md
    .github/workflows/fleet-test.yml
)

# lbt_dev_repo [ROOT]: true when ROOT has the project notes or any of the
# subjects, none of which is published.
lbt_dev_repo() {
    local root="${1:-$LBT_DEV_ONLY_ROOT}" p
    for p in CLAUDE.md "${LBT_DEV_ONLY[@]}"; do
        [ -e "$root/$p" ] && return 0
    done
    return 1
}

# lbt_checkout_only PATH [ROOT]: for a file both repositories hold and the
# release tarball doesn't. A tree with .github, or a development one, is a
# checkout, and there a missing file fails.
lbt_checkout_only() {
    local path="$1" root="${2:-$LBT_DEV_ONLY_ROOT}"
    [ -e "$root/$path" ] && return 0
    if [ -d "$root/.github" ] || lbt_dev_repo "$root"; then
        echo "$path is missing from the repository" >&2
        return 1
    fi
    skip "$path is in the repository, not in the release tarball"
}

# lbt_unless_repacked PATH [ROOT]: for a file Debian's source leaves out
# (debian/copyright, Files-Excluded). Only a tree whose own debian/copyright
# names it, or a directory above it, may be without it.
lbt_unless_repacked() {
    local path="$1" root="${2:-$LBT_DEV_ONLY_ROOT}" p
    [ -e "$root/$path" ] && return 0
    p=$path
    while [ "$p" != . ]; do
        if grep -qxF " $p" "$root/debian/copyright" 2>/dev/null; then
            skip "$path is left out of the Debian main source"
        fi
        p=$(dirname "$p")
    done
    echo "$path is missing" >&2
    return 1
}

# lbt_dev_only PATH [ROOT]: go on when PATH is in the tree. Otherwise skip, or
# fail in the development repository.
lbt_dev_only() {
    local path="$1" root="${2:-$LBT_DEV_ONLY_ROOT}"
    [ -e "$root/$path" ] && return 0
    if lbt_dev_repo "$root"; then
        echo "$path is missing from the development repository" >&2
        return 1
    fi
    skip "dev-only: $path isn't published, it stays in the development repository"
}
