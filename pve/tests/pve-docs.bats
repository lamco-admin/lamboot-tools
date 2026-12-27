#!/usr/bin/env bats
# Every command-line flag the Proxmox README and specs show exists in one of
# the tools (the bash tools' registries, the monitor's and the OVMF builder's
# help), except the ones a document names as not existing or as future work.

load support/pve-harness

setup() {
    lbt_need jq
    export LAMBOOT_LIB_DIR="$PVE_REPO/lib"
}

known_flags() {
    local t
    for t in "$PVE_SETUP" "$PVE_FLEET" "$PVE_MIGRATE" "$PVE_REPO/pve/tools/lamboot-pve-monitor" "$PVE_REPO/pve/tools/lamboot-pve-ovmf-vars"; do
        "$t" --dump-registry 2>/dev/null | jq -r '.subcommands[].args[]?.name' | grep -oE -- '--[a-z][a-z0-9-]*'
        "$t" --dump-registry 2>/dev/null | jq -r '.subcommands[].syntax' | grep -oE -- '--[a-z][a-z0-9-]*'
    done
    # The universal flags every tool takes.
    printf '%s\n' --help --version --json --json-schema --dump-registry --dry-run --yes --force --quiet --verbose --no-color --offline --backup-dir --auto
}

# Named in the text as not existing, as future work, or flags of Proxmox's own
# commands (pvesm --content, qm --args).
NOT_FLAGS='--auto-fix --content --args'
# Flags of other programs the text names: the guest tool (--esp-disk), qm
# (--timeout), pvesh (--type), and systemctl (--now), and the verb the lab may add (--to-4m).
OTHER_PROGRAMS='--esp-disk --timeout --type --to-4m --to-version --now'

@test "every flag the Proxmox README and specs show is a flag some tool has" {
    known="$(known_flags | sort -u)"
    local doc flag bad=0
    for doc in "$PVE_REPO/pve/README.md" "$PVE_REPO"/pve/docs/*.md; do
        while IFS= read -r flag; do
            [[ " $NOT_FLAGS $OTHER_PROGRAMS " == *" $flag "* ]] && continue
            grep -qxF -- "$flag" <<< "$known" || { echo "$doc: $flag isn't a flag of any pve tool" >&2; bad=1; }
        done < <(grep -oE -- '--[a-z][a-z0-9-]*' "$doc" | sort -u)
    done
    [ "$bad" -eq 0 ]
}

@test "the README lists every tool that ships" {
    local t
    for t in "$PVE_REPO"/pve/tools/*; do
        grep -q "\`$(basename "$t")\`" "$PVE_REPO/pve/README.md"
    done
}

@test "the logrotate snippet is accepted by logrotate" {
    # logrotate is in sbin, which a plain user's PATH doesn't have.
    local PATH="$PATH:/usr/sbin:/sbin"
    lbt_need logrotate
    run logrotate -d -s "$BATS_TEST_TMPDIR/state" "$PVE_REPO/pve/samples/lamboot-logrotate"
    [ "$status" -eq 0 ]
}

@test "every sample file the README names is there" {
    local f
    for f in fleet.toml.example lamboot-doctor-fleet.service lamboot-doctor-fleet.timer lamboot-logrotate; do
        [ -f "$PVE_REPO/pve/samples/$f" ]
    done
    grep -q 'pve/samples/' "$PVE_REPO/pve/README.md"
}
