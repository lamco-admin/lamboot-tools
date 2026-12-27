#!/usr/bin/env bats
# The reader bridge against a reader that behaves as the real one did on the
# lab's Fedora and openSUSE guests (LAB-06): `lamboot-reader default` with no
# paths looked only at /boot/grub/grub.cfg and failed with "could not read
# grub.cfg ... No such file or directory". The bridge names the files itself,
# so a Fedora layout works, and a reader that fails is reported as unable to
# answer, with its reason, never as a fact about GRUB.

bats_require_minimum_version 1.5.0
load fixtures/small/diagnose-common/harness

setup() {
    command -v jq >/dev/null 2>&1 || skip "jq not installed"
    command -v python3 >/dev/null 2>&1 || skip "python3 not installed"
    dc_isolate
    cat > "$BATS_TEST_TMPDIR/lamboot-reader" <<STUB
#!/bin/bash
printf '%s\n' "\$*" >> '$BATS_TEST_TMPDIR/reader.args'
cfg=""
while [ \$# -gt 0 ]; do case "\$1" in --grub-cfg) cfg="\$2"; shift ;; esac; shift; done
if [ -n "\${READER_STUB_FAIL:-}" ] || [ ! -f "\$cfg" ]; then
    echo "lamboot-reader: could not read grub.cfg at \${cfg:-/boot/grub/grub.cfg}: No such file or directory (os error 2)" >&2
    exit 1
fi
if [ -n "\${READER_STUB_BLSCFG:-}" ]; then
    echo "lamboot-reader: [blscfg-unread] words that may change" >&2
    exit 1
fi
if [ -n "\${READER_STUB_WARN:-}" ]; then
    echo "lamboot-reader: warning: unsupported construct: blscfg (grub.cfg line 9)" >&2
fi
case "\$*" in
    *compare-cmdline*) echo '{"matches":true,"effective":"ro quiet","expected":"ro quiet","extra_in_effective":[],"missing_from_effective":[]}' ;;
    *) echo '{"entry":{"title":"Fedora Linux 45","id":"f45","kernel":"/boot/vmlinuz-6.18","cmdline":"ro quiet"},"reason":"saved_entry"}' ;;
esac
STUB
    chmod +x "$BATS_TEST_TMPDIR/lamboot-reader"
    export LAMBOOT_DIAGNOSE_READER="$BATS_TEST_TMPDIR/lamboot-reader"
    dc_prepare diagnose-debian-370-shim-grub
    ROOT="$BATS_TEST_TMPDIR/fx/root"
    mkdir -p "$ROOT/etc/default"
    printf 'GRUB_DEFAULT=saved\n' > "$ROOT/etc/default/grub"
}

f() { printf '%s' "$output" | jq -r --arg id "$1" ".findings[] | select(.id == \$id) | $2"; }

@test "a Fedora layout, grub.cfg under /boot/grub2, is read with that path named" {
    rm -rf "$ROOT/boot/grub"
    mkdir -p "$ROOT/boot/grub2"
    : > "$ROOT/boot/grub2/grub.cfg"
    dc_run --category bootloader
    [ "$(f bootloader.grub.default_entry '"\(.severity) \(.status)"')" = "info pass" ]
    [ "$(f bootloader.grub.default_entry '.context.title')" = "Fedora Linux 45" ]
    grep -q -- "--grub-cfg $ROOT/boot/grub2/grub.cfg" "$BATS_TEST_TMPDIR/reader.args"
    [ "$status" -eq 0 ]
}

@test "a reader that fails the way the real one did is a skip with its reason, never a fact about GRUB" {
    rm -rf "$ROOT/boot/grub"
    mkdir -p "$ROOT/boot/grub2"
    : > "$ROOT/boot/grub2/grub.cfg"
    READER_STUB_FAIL=1 dc_run --category bootloader
    [ "$(f bootloader.grub.default_entry '"\(.severity) \(.status)"')" = "info skip" ]
    [[ "$(f bootloader.grub.default_entry '.message')" == *"could not read grub.cfg"* ]]
    [[ "$(f bootloader.grub.default_entry '.context.reason')" == *"could not read grub.cfg"* ]]
    [ "$(f bootloader.grub.cmdline_drift '.status')" = skip ]
    [[ "$(f bootloader.grub.cmdline_drift '.context.reason')" == *"could not read grub.cfg"* ]]
    [ "$status" -eq 0 ]
}

@test "GRUB is installed but no grub.cfg is found: both checks are skips that say where it looked" {
    rm -rf "$ROOT/boot/grub" "$ROOT/boot/grub2"
    dc_run --category bootloader
    [ "$(f bootloader.grub.default_entry '.status')" = skip ]
    [[ "$(f bootloader.grub.default_entry '.message')" == *"/boot/grub/grub.cfg"* ]]
    [[ "$(f bootloader.grub.default_entry '.message')" == *"/boot/grub2/grub.cfg"* ]]
    [ "$(f bootloader.grub.cmdline_drift '.status')" = skip ]
    [ ! -e "$BATS_TEST_TMPDIR/reader.args" ]
    [ "$status" -eq 0 ]
}

@test "the reader's blscfg refusal is matched by its tag and reported as not readable here" {
    READER_STUB_BLSCFG=1 dc_run --category bootloader
    [ "$(f bootloader.grub.default_entry '"\(.severity) \(.status) \(.context.reason)"')" = "info skip blscfg-unread" ]
    [ "$(f bootloader.grub.cmdline_drift '"\(.severity) \(.status) \(.context.reason)"')" = "info skip blscfg-unread" ]
    [ "$status" -eq 0 ]
}

@test "a warning on stderr beside a successful answer is not a selector that matched nothing" {
    READER_STUB_WARN=1 dc_run --category bootloader
    [ "$(f bootloader.grub.default_entry '"\(.severity) \(.status)"')" = "info pass" ]
    [[ "$(f bootloader.grub.default_entry '.message')" == *"lamboot-reader warned: unsupported construct: blscfg"* ]]
}
