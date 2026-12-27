#!/usr/bin/env bats
# systemd/lamboot-inspect.service: the post-boot verdict oneshot.
#
# The unit is a hardened, read-only oneshot that the toolkit packages enable on
# install. These tests read the unit as data, run `systemd-analyze verify` and
# the offline security score on a copy, and run the unit's own command line
# against lamboot-inspect when this checkout can find it. Nothing here starts,
# enables or installs a unit, and nothing touches the real ESP.
#
# What a unit file can't prove is whether Python still runs under the syscall
# filter and MemoryDenyWriteExecute: that is the lab's functional run (L48).

load support/helpers
load support/dev-only
load support/manpages

UNIT="$BATS_TEST_DIRNAME/../systemd/lamboot-inspect.service"
README="$BATS_TEST_DIRNAME/../systemd/README.md"

setup() {
    lbt_isolate_env
}

# The lines of one section, comments and blanks dropped.
section() {
    awk -v want="[$1]" '
        /^\[/ { in_sec = ($0 == want); next }
        in_sec && NF && $0 !~ /^[#;]/ { print }
    ' "$UNIT"
}

has_line() { section "$1" | grep -qxF -- "$2"; }

# Where lamboot-inspect lives for the functional tests, or skip.
find_inspect() {
    local c
    for c in "${LAMBOOT_INSPECT_BIN:-}" "$BATS_TEST_DIRNAME/../tools/lamboot-inspect" \
             "$BATS_TEST_DIRNAME/../../lamboot-dev/tools/lamboot-inspect"; do
        [ -n "$c" ] && [ -f "$c" ] && { INSPECT="$c"; return 0; }
    done
    skip "lamboot-inspect not found (set LAMBOOT_INSPECT_BIN to run the unit's command line)"
}

# The unit's ExecStart arguments, without the binary.
exec_args() {
    section Service | awk '/^ExecStart=/ { sub(/^ExecStart=[^ ]+ ?/, ""); print }'
}

# The number in "Overall exposure level for X: 0.9 SAFE".
overall_exposure() {
    awk '/Overall exposure level/ { for (i = 1; i <= NF; i++) if ($i ~ /^[0-9]+\.[0-9]+$/) { print $i; exit } }'
}

@test "the unit exists and has the three sections" {
    [ -f "$UNIT" ]
    grep -qx '\[Unit\]' "$UNIT"
    grep -qx '\[Service\]' "$UNIT"
    grep -qx '\[Install\]' "$UNIT"
}

@test "it is a oneshot that is wanted by multi-user.target" {
    has_line Service "Type=oneshot"
    has_line Install "WantedBy=multi-user.target"
}

@test "it runs the diagnose subcommand quietly at warning severity" {
    has_line Service "ExecStart=/usr/bin/lamboot-inspect diagnose --quiet --severity warn"
}

@test "exit codes 0, 2 and 3 are success and 1 is not" {
    has_line Service "SuccessExitStatus=0 2 3"
}

@test "a host without the binary or without a trust log skips the unit" {
    has_line Unit "ConditionPathExists=/usr/bin/lamboot-inspect"
    has_line Unit "ConditionFirmware=uefi"
}

@test "the trust log condition is an OR group over every ESP mount and both log names" {
    local mount name
    for mount in /boot/efi /efi /boot; do
        for name in loader/boot-trust.log EFI/LamBoot/reports/trust.log; do
            has_line Unit "ConditionPathExists=|$mount/$name"
        done
    done
}

@test "no plain condition on a trust log path, which would turn the OR into an AND" {
    run bash -c "awk '/^\\[Unit\\]/{u=1;next} /^\\[/{u=0} u && /^ConditionPathExists=[^|]/' '$UNIT' | grep -v '/usr/bin/lamboot-inspect'"
    [ "$status" -eq 1 ]
    [ -z "$output" ]
}

@test "every hardening directive of the measured unit is present" {
    local d
    for d in \
        "User=root" \
        "CapabilityBoundingSet=CAP_DAC_READ_SEARCH" \
        "NoNewPrivileges=yes" \
        "ProtectSystem=strict" \
        "ProtectHome=yes" \
        "PrivateTmp=yes" \
        "PrivateDevices=yes" \
        "PrivateNetwork=yes" \
        "ProtectKernelTunables=yes" \
        "ProtectKernelModules=yes" \
        "ProtectKernelLogs=yes" \
        "ProtectControlGroups=yes" \
        "ProtectClock=yes" \
        "ProtectHostname=yes" \
        "ProtectProc=invisible" \
        "RestrictAddressFamilies=AF_UNIX" \
        "RestrictNamespaces=yes" \
        "RestrictRealtime=yes" \
        "RestrictSUIDSGID=yes" \
        "LockPersonality=yes" \
        "MemoryDenyWriteExecute=yes" \
        "SystemCallArchitectures=native" \
        "SystemCallFilter=@system-service" \
        "SystemCallFilter=~@privileged @resources" \
        "UMask=0077" \
        "IPAddressDeny=any"; do
        has_line Service "$d" || { echo "missing: $d" >&2; return 1; }
    done
}

@test "/proc/sys stays visible so the verdict line can read the boot id" {
    ! section Service | grep -q '^ProcSubset=pid'
}

@test "output goes to the journal under the tool's own identifier" {
    has_line Service "StandardOutput=journal"
    has_line Service "StandardError=journal"
    has_line Service "SyslogIdentifier=lamboot-inspect"
}

@test "a hung read can't hold the boot: the unit has a start timeout" {
    section Service | grep -Eq '^TimeoutStartSec=[0-9]+s?$'
}

@test "nothing in the unit can write: no ReadWritePaths and no writable bind" {
    ! section Service | grep -Eq '^(ReadWritePaths|BindPaths|TemporaryFileSystem)='
}

@test "systemd-analyze verify accepts the unit" {
    lbt_unless_repacked man/lamboot-inspect.1
    lbt_need systemd-analyze
    local stub="$BATS_TEST_TMPDIR/bin"
    mkdir -p "$stub"
    printf '#!/bin/sh\nexit 0\n' > "$stub/lamboot-inspect"
    chmod +x "$stub/lamboot-inspect"
    # verify checks that ExecStart is executable; the installed path doesn't exist here.
    python3 -c '
import pathlib, sys
unit, out, stub = sys.argv[1:4]
text = pathlib.Path(unit).read_text().replace("ExecStart=/usr/bin/lamboot-inspect", "ExecStart=" + stub + "/lamboot-inspect")
pathlib.Path(out).write_text(text)' "$UNIT" "$BATS_TEST_TMPDIR/lamboot-inspect.service" "$stub"
    assert_documentation_pages "$UNIT"
    run systemd-analyze verify --man=no "$BATS_TEST_TMPDIR/lamboot-inspect.service"
    [ "$status" -eq 0 ]
    # Warnings about other units on this host aren't this unit's.
    ! grep -F "lamboot-inspect.service" <<< "$output"
}

@test "the offline security score is in systemd's SAFE band" {
    lbt_need systemd-analyze
    systemd-analyze security --help 2>&1 | grep -q -- '--offline' || skip "this systemd-analyze has no --offline mode"
    # --threshold is in tenths: 10 means "exposure of 1.0 or less", the SAFE band.
    run systemd-analyze security --offline=true --threshold=10 "$UNIT"
    echo "$output" >&2
    [ "$status" -eq 0 ]
    grep -q 'SAFE' <<< "$output"
}

@test "the measured exposure is 0.9 or less" {
    lbt_need systemd-analyze
    systemd-analyze security --help 2>&1 | grep -q -- '--offline' || skip "this systemd-analyze has no --offline mode"
    run systemd-analyze security --offline=true "$UNIT"
    local exposure
    exposure=$(overall_exposure <<< "$output")
    echo "exposure $exposure" >&2
    awk -v e="$exposure" 'BEGIN { exit !(e != "" && e + 0 <= 0.9) }'
}

@test "the subcommand and options in ExecStart exist in lamboot-inspect" {
    find_inspect
    run python3 "$INSPECT" diagnose --help
    [ "$status" -eq 0 ]
    grep -q -- '--quiet' <<< "$output"
    grep -q -- '--severity' <<< "$output"
}

@test "the unit's own command line is a silent no-op on a host with no trust log" {
    find_inspect
    local esp="$BATS_TEST_TMPDIR/esp"
    mkdir -p "$esp/EFI"
    # shellcheck disable=SC2046
    run --separate-stderr python3 "$INSPECT" $(exec_args) --esp "$esp"
    [ "$status" -eq 3 ]
    [ -z "$output" ]
    [ -z "$stderr" ]
}

@test "the unit's own command line prints the one-line verdict for a real boot" {
    find_inspect
    local esp="$BATS_TEST_TMPDIR/esp"
    mkdir -p "$esp/loader"
    cat > "$esp/loader/boot-trust.log" <<'EOF'
{"seq":0,"event":"boot_start","path":"","size":0,"sha256":"","verified_via":"","status":"","note":"version=0.17.1 arch=x86_64 sb=Disabled crash_counter=0"}
{"seq":1,"event":"lvm_lv_open_failed","path":"","size":0,"sha256":"","verified_via":"","status":"","note":"lv_name=root source=gpt_typed error_token=unsupported reason=no_such_lv"}
{"seq":2,"event":"image_verified","path":"\\boot\\vmlinuz-7.0.0-56-generic","size":0,"sha256":"63bd303c089e039b6719fc9f675a633cd3e1cace2a1a405907291f626046012d","verified_via":"degraded_trust_sb_off","status":"SKIPPED"}
{"seq":3,"event":"image_loaded_native","path":"\\boot\\vmlinuz-7.0.0-56-generic","size":0,"sha256":"63bd303c089e039b6719fc9f675a633cd3e1cace2a1a405907291f626046012d","verified_via":"degraded_trust_sb_off","status":"SUCCESS"}
EOF
    # shellcheck disable=SC2046
    run --separate-stderr python3 "$INSPECT" $(exec_args) --esp "$esp"
    [ "$status" -eq 0 ]
    head -1 <<< "$output" | grep -Eq '^lamboot-inspect: verdict=warn events=4 verified_via=degraded_trust_sb_off kernel_sha256=63bd303c089e boot=[0-9a-f-]+$'
    grep -q '^warning: trust.sb_off:' <<< "$output"
}

@test "the README says what the unit does, that the package enables it, and how to turn it off" {
    grep -q 'lamboot-inspect.service' "$README"
    grep -qi 'enabled' "$README"
    grep -q 'systemctl disable --now lamboot-inspect.service' "$README"
    grep -q 'systemctl mask lamboot-inspect.service' "$README"
    grep -q 'ConditionPathExists' "$README"
    grep -qi 'read-only' "$README"
}

# --- sample units for a central report (contrib/systemd) ------------------------

SAMPLES="$BATS_TEST_DIRNAME/../contrib/systemd"

@test "the sample report service appends JSON Lines under the log directory and sends nothing" {
    local f="$SAMPLES/lamboot-diagnose-report.service"
    [ -f "$f" ]
    grep -q '^ExecStart=.*lamboot-diagnose --json >> /var/log/lamboot/diagnose.jsonl' "$f"
    grep -q '^LogsDirectory=lamboot$' "$f"
    grep -q '^SuccessExitStatus=0 2$' "$f"
    # The upload is a commented line the operator adds.
    grep -q '^#ExecStartPost=.*curl --fail-with-body' "$f"
    ! grep -q '^ExecStartPost=' "$f"
}

@test "the sample timer runs after boot and is wanted by timers.target" {
    local f="$SAMPLES/lamboot-diagnose-report.timer"
    grep -q '^OnBootSec=' "$f"
    grep -q '^WantedBy=timers.target$' "$f"
}

@test "systemd-analyze verify accepts the sample units" {
    lbt_need systemd-analyze
    local d="$BATS_TEST_TMPDIR/samples"
    mkdir -p "$d/bin"
    printf '#!/bin/sh\nexit 0\n' > "$d/bin/lamboot-diagnose"
    chmod +x "$d/bin/lamboot-diagnose"
    python3 -c '
import pathlib, sys
src, dst, stub = sys.argv[1:4]
for name in ("lamboot-diagnose-report.service", "lamboot-diagnose-report.timer"):
    text = pathlib.Path(src, name).read_text().replace("/usr/bin/lamboot-diagnose", stub + "/lamboot-diagnose")
    pathlib.Path(dst, name).write_text(text)' "$SAMPLES" "$d" "$d/bin"
    assert_documentation_pages "$SAMPLES/lamboot-diagnose-report.service"
    run systemd-analyze verify --man=no "$d/lamboot-diagnose-report.service" "$d/lamboot-diagnose-report.timer"
    echo "$output" >&2
    [ "$status" -eq 0 ]
    ! grep -F "lamboot-diagnose-report" <<< "$output"
}
