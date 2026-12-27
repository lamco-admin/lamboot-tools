#!/usr/bin/env bats
# What the toolkit's own shipped files call the bootloader's source. A user has
# the public repository, lamboot; the private development one is nothing to them.

load support/helpers

@test "the toolkit's own shipped text says LamBoot, not the private repository" {
    cd "$LBT_REPO"
    local d have=()
    for d in Makefile lib tools pve man scripts packaging contrib systemd policy-default.toml README.md; do
        [ -e "$d" ] && have+=("$d")
    done
    # The excluded files are mirrored byte for byte from the bootloader's source
    # and are changed there. The script names that hold the repository's name
    # are names, not text.
    run bash -c 'grep -rnI "lamboot-dev" "$@" --exclude=esp-deploy.sh --exclude=lamboot-inspect --exclude=lamboot-pve-monitor \
        --exclude=lamboot-pve-ovmf-vars --exclude=lamboot-hookscript.pl --exclude-dir=lamboot_inspect --exclude-dir=systemd --exclude-dir=__pycache__ \
        | grep -vE "(mirror[a-z*-]*|from)-lamboot-dev"' _ "${have[@]}"
    [ "$status" -eq 1 ] || { echo "$output" >&2; false; }
}

@test "the changelog links no document the public repository lacks" {
    run grep -nE 'docs/[A-Z][A-Z0-9_-]*\.md' "$LBT_REPO/CHANGELOG.md"
    [ "$status" -eq 1 ] || { echo "$output" >&2; false; }
}
