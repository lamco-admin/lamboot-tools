#!/usr/bin/env bats
# The help architecture of lamboot-migrate: the registry is the one source, and
# `--help`, `help`, `help <subcommand>`, `lamboot-toolkit help lamboot-migrate
# <subcommand>`, `--dump-registry` and the man page agree with it. The audit
# (tests/support/migrate-help-audit.py) prints one line per gap and nothing when
# there is none: every subcommand has a summary, syntax, a parsing example, the
# offline and root markers, a valid maturity and see-also names that exist; every
# flag the parser accepts is in a registry entry and the other way around; every
# flag a subcommand takes is in that subcommand's entry; the help says plainly
# what --yes answers, what needs a typed word and that --remove-grub arms; and
# no text in the tool names a private path, repository or internal id.

bats_require_minimum_version 1.5.0

REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
TOOL="$REPO/tools/lamboot-migrate"
AUDIT="$REPO/tests/support/migrate-help-audit.py"

setup() {
    command -v python3 >/dev/null 2>&1 || skip "python3 not installed"
    export LAMBOOT_LIB_DIR="$REPO/lib"
    export LAMBOOT_TOOLKIT_TOOL_PATH="$REPO/tools"
}

@test "the help audit finds no gap in lamboot-migrate" {
    run python3 -I "$AUDIT" "$REPO"
    echo "$output"
    [ "$status" -eq 0 ]
    [ -z "$output" ]
}

@test "the audit notices a flag the parser accepts and no entry shows, an example that doesn't parse, and a stale sentence" {
    mkdir -p "$BATS_TEST_TMPDIR/r/tools"
    ln -s "$REPO/lib" "$BATS_TEST_TMPDIR/r/lib"
    cp "$REPO/tools/lamboot-toolkit" "$BATS_TEST_TMPDIR/r/tools/"
    python3 - "$TOOL" "$BATS_TEST_TMPDIR/r/tools/lamboot-migrate" <<'PY'
import re, sys
s = open(sys.argv[1]).read()
s = re.sub(r'\n[^\n]*--arg "--capcheck-gate:[^\n]*', '', s)
s = s.replace(' [--capcheck-gate]', '')
s = re.sub(r'--example "(sudo )?lamboot-migrate status', lambda m: m.group(0) + ' --no-such-flag-4471', s, count=1)
s = s.replace('A backup made before 0.10.0', 'A backup made a while ago')
s = s.replace('Back up the system before running it.', 'Back up the system. (DANGEROUS)')
open(sys.argv[2], 'w').write(s)
PY
    chmod +x "$BATS_TEST_TMPDIR/r/tools/lamboot-migrate"
    run python3 -I "$AUDIT" "$BATS_TEST_TMPDIR/r"
    [[ "$output" == *"bad-example|"* ]]
    [[ "$output" == *"unlisted-flag|--capcheck-gate"* ]]
    [[ "$output" == *"missing-flag|preflight: --capcheck-gate"* ]]
    [[ "$output" == *"missing-text|verify:"* ]]
    [[ "$output" == *"stale|to-uefi:"* ]]
}

@test "--help lists every subcommand and exits 0" {
    run bash "$TOOL" --help </dev/null
    [ "$status" -eq 0 ]
    for s in to-uefi to-lamboot to-uki remove-grub remove-grub-armed verify rollback preflight status; do
        [[ "$output" == *"$s"* ]] || { echo "missing $s"; return 1; }
    done
}

@test "help and help SUBCOMMAND exit 0 for every subcommand, and --help after a subcommand shows its page" {
    run bash "$TOOL" help </dev/null
    [ "$status" -eq 0 ]
    for s in to-uefi to-lamboot to-uki remove-grub remove-grub-armed verify rollback preflight status; do
        run bash "$TOOL" help "$s" </dev/null
        [ "$status" -eq 0 ] || { echo "help $s: $status"; return 1; }
        [[ "$output" == *"SYNTAX:"* ]]
        run bash "$TOOL" "$s" --help </dev/null
        [ "$status" -eq 0 ] || { echo "$s --help: $status"; return 1; }
        [[ "$output" == *"SYNTAX:"* ]]
    done
}

@test "an unknown help topic is an error" {
    run bash "$TOOL" help no-such-subcommand </dev/null
    [ "$status" -ne 0 ]
}

@test "lamboot-toolkit help reaches every subcommand's page" {
    for s in to-uefi to-lamboot to-uki remove-grub remove-grub-armed verify rollback preflight status; do
        run bash "$REPO/tools/lamboot-toolkit" help lamboot-migrate "$s" </dev/null
        [ "$status" -eq 0 ] || { echo "toolkit help lamboot-migrate $s: $status"; return 1; }
        [[ "$output" == *"SYNTAX:"* ]]
    done
}

@test "--dump-registry lists the same subcommands as help" {
    run bash "$TOOL" --dump-registry </dev/null
    [ "$status" -eq 0 ]
    names=$(printf '%s' "$output" | jq -r '.subcommands[].name' | sort | tr '\n' ' ')
    [ "$names" == "boot-entry-armed preflight remove-grub remove-grub-armed rollback status to-lamboot to-uefi to-uki verify " ]
}

# The help pages wrap long notes at a column, so these read the registry text.
registry_text() { bash "$TOOL" --dump-registry </dev/null | jq -r --arg n "$1" '.subcommands[] | select(.name == $n) | [.notes, (.args[] | .description)] | join(" ")'; }

@test "the help says what --yes answers and what needs the typed word" {
    t=$(registry_text to-uefi)
    [[ "$t" == *"--yes, which is the unattended form"* ]]
    [[ "$t" == *"--auto and --force alone don't answer it"* ]]
    t=$(registry_text rollback)
    [[ "$t" == *"--yes answers the rollback prompt"* ]]
    [[ "$t" == *"restore-running-disk, which no flag answers"* ]]
    t=$(registry_text to-lamboot)
    [[ "$t" == *"arming asks nothing"* ]]
    [[ "$t" == *"only the typed word answers the immediate form"* ]]
    [[ "$t" == *"remove-grub-without-boot-test"* ]]
}

@test "the help says --remove-grub arms a removal for the first proven LamBoot boot" {
    t=$(registry_text to-lamboot)
    [[ "$t" == *"it happens at the first boot where LamBoot proves it booted this system, and nothing is removed now"* ]]
    [[ "$t" == *"grub-efi-amd64 and grub-efi-amd64-signed; shim stays"* ]]
    [[ "$t" == *"A proxmox-boot-tool host is refused (exit 4)"* ]]
}

@test "the file names no private path and the help names no internal id" {
    run grep -nE '~/lamboot[-]dev|/home/[a-z]|SDS-[0-9]|\bT[1-5]-[0-9]{2}\b|\bLAB[CNPR]?-[0-9]{2}\b' "$TOOL"
    [ "$status" -ne 0 ]
}

@test "the help says a rollback grows a shrunk filesystem back" {
    t=$(registry_text to-uefi)
    [[ "$t" == *"grows a filesystem it shrank back"* ]]
    [[ "$t" != *"smaller size"* ]]
}

@test "the status help says it shows the backup copies on converted disks" {
    t=$(registry_text status)
    [[ "$t" == *"live media"* && "$t" == *"copies"* && "$t" == *"--disk"* ]]
}
