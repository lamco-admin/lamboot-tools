# shellcheck shell=bash
# Shared helpers for the diagnose and doctor tests that run a tool against a
# fixture tree instead of the machine. Nothing here touches the real system:
# files are copied into BATS_TEST_TMPDIR, commands are stubs on PATH, and the
# tool runs in a driver that has had its final `main` call removed so the test
# can replace the functions that read the system.

DC_REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
DC_FIXTURES="$DC_REPO/tests/fixtures/small"
DC_BIN="$BATS_TEST_TMPDIR/dc-bin"

dc_isolate() {
    export TMPDIR="$BATS_TEST_TMPDIR/tmp"
    export XDG_RUNTIME_DIR="$BATS_TEST_TMPDIR/xdg"
    export LAMBOOT_LOCK_FILE="$BATS_TEST_TMPDIR/lamboot-tools.lock"
    export LAMBOOT_STRICT_JSON=1
    export LAMBOOT_LIB_DIR="$DC_REPO/lib"
    mkdir -p "$TMPDIR" "$XDG_RUNTIME_DIR" "$DC_BIN"
    chmod 0700 "$XDG_RUNTIME_DIR"
}

# dc_materialize FIXTURE DEST: build DEST/{esp,root,efivars,sys} from a
# fixture directory. Files that must look like UEFI binaries get a PE32+ stub
# (plus the label from the second column of esp.list when there is one, so two
# files with the same label have the same bytes and the same hash, and no two
# others do). esp.mount (default /boot/efi) says where the real machine mounts
# its ESP; when that is /boot, root/boot is the ESP itself.
dc_materialize() {
    local fix="$DC_FIXTURES/$1" dest="$2" rel label where mount
    mount=/boot/efi
    [[ -r "$fix/esp.mount" ]] && mount=$(< "$fix/esp.mount")
    mkdir -p "$dest/esp" "$dest/root/etc" "$dest/efivars" "$dest/sys"
    if [[ "$mount" == /boot ]]; then
        ln -sfn "$dest/esp" "$dest/root/boot"
    else
        mkdir -p "$dest/root/boot"
    fi
    [[ -d "$fix/etc" ]] && cp -r "$fix/etc/." "$dest/root/etc/"
    # The scan looks for the ESP's mount point in fstab, and the fixture ESP
    # is not mounted where the real one was.
    awk -v m="$dest/esp" -v mp="$mount" '$0 !~ /^[[:space:]]*#/ && $2 == mp { $2 = m } { print }' "$fix/etc/fstab" > "$dest/root/etc/fstab"
    while IFS=$'\t' read -r rel label; do
        [[ -n "$rel" ]] || continue
        mkdir -p "$dest/esp/$(dirname "$rel")"
        case "$rel" in
            *.efi|*.EFI) { cat "$DC_FIXTURES/diagnose-common/pe32plus.efi"; printf '%s\n' "${label:-$rel}"; } > "$dest/esp/$rel" ;;
            */boot.json) printf '{"schema_version":1,"lamboot_version":"0.17.1"}\n' > "$dest/esp/$rel" ;;
            *) : > "$dest/esp/$rel" ;;
        esac
    done < "$fix/esp.list"
    while IFS= read -r rel; do
        [[ -n "$rel" ]] || continue
        mkdir -p "$dest/root/$(dirname "$rel")"
        : > "$dest/root/$rel"
    done < "$fix/boot.list"
    # Binaries that carry a signature (a certificate table), as the distro's
    # shim and the copy of it at the fallback path do on a Secure Boot guest.
    if [[ -r "$fix/signed.list" ]]; then
        local label_line
        while IFS= read -r rel; do
            [[ -f "$dest/esp/$rel" ]] || continue
            label_line=$(tail -n 1 "$dest/esp/$rel" | tr -d '\0')
            python3 -I "$DC_FIXTURES/make-stub.py" "$dest/esp/$rel" --signed --stub-version ""
            printf '%s\n' "$label_line" >> "$dest/esp/$rel"
        done < "$fix/signed.list"
    fi
    if [[ -d "$fix/bls/esp" || -d "$fix/bls/root" ]]; then
        [[ -d "$fix/bls/esp" ]] && cp -r "$fix/bls/esp/." "$dest/esp/"
        [[ -d "$fix/bls/root" ]] && cp -r "$fix/bls/root/." "$dest/root/"
    elif [[ -r "$fix/bls.where" ]]; then
        where=$(< "$fix/bls.where")
        if [[ "$where" == esp ]]; then
            mkdir -p "$dest/esp/loader/entries"
            cp "$fix"/bls/*.conf "$dest/esp/loader/entries/"
        else
            mkdir -p "$dest/root/boot/loader/entries"
            cp "$fix"/bls/*.conf "$dest/root/boot/loader/entries/"
        fi
    fi
    local name val
    while read -r name val; do
        [[ -n "$name" ]] || continue
        dc_write_efivar "$dest/efivars" "$name" "$val"
    done < "$fix/efivars.txt"
    # Signature databases: one line per variable, NAME then its lists (see dc_set_keys).
    if [[ -r "$fix/efivars.keys" ]]; then
        local -a specs
        while read -r -a specs; do
            [[ ${#specs[@]} -gt 0 ]] || continue
            dc_set_keys "$dest/efivars" "${specs[@]}"
        done < "$fix/efivars.keys"
    fi
}

# dc_write_efivar DIR NAME VALUE: one variable file as efivarfs shows it, four
# attribute bytes and then the data. A number is one byte; LamBootVersion takes
# X.Y.Z and is the packed little-endian u32 (major << 16 | minor << 8 | patch).
dc_write_efivar() {
    local dir="$1" name="$2" val="$3" f a b c
    f="$dir/$name-$(dc_guid "$name")"
    printf '\x07\x00\x00\x00' > "$f"
    if [[ "$name" == LamBootVersion ]]; then
        IFS=. read -r a b c <<< "$val"
        printf "\\x$(printf '%02x' "$c")\\x$(printf '%02x' "$b")\\x$(printf '%02x' "$a")\\x00" >> "$f"
    else
        printf "\\x$(printf '%02x' "$val")" >> "$f"
    fi
}

dc_guid() {
    case "$1" in
        SecureBoot|SetupMode|AuditMode|DeployedMode|PK|KEK) printf '8be4df61-93ca-11d2-aa0d-00e098032b8c' ;;
        db|dbx) printf 'd719b2cb-3d3a-4596-a3bc-dad00e67656f' ;;
        SbatLevelRT) printf '605dab50-e046-4300-abb6-3dd810dd8b23' ;;
        *) printf '4c414d42-4f4f-5400-0000-000000000001' ;;
    esac
}

# dc_stub NAME BODY: an executable stub first on PATH.
dc_stub() {
    printf '#!/bin/bash\n%s\n' "$2" > "$DC_BIN/$1"
    chmod +x "$DC_BIN/$1"
    case ":$PATH:" in *":$DC_BIN:"*) ;; *) PATH="$DC_BIN:$PATH" ;; esac
}

# dc_host_stubs FIXTURE_NAME DEST: the commands a scan calls, answering from the
# fixture. mokutil prints MOK_LIST (default: the real wording for an empty list).
dc_host_stubs() {
    local fix="$DC_FIXTURES/$1" dest="$2"
    dc_stub efibootmgr "cat '$fix/efibootmgr.txt'"
    dc_stub mokutil "case \"\$1\" in --sb-state) cat '$fix/mokutil-sb-state.txt' ;; --list-enrolled) printf '%s\n' \"\${DC_MOK_LIST:-MokListRT is empty}\"; exit \${DC_MOK_RC:-1} ;; esac"
    dc_stub findmnt "case \"\$*\" in *FSTYPE*) echo vfat ;; *SOURCE*) echo /dev/sda1 ;; esac"
    dc_stub lsblk "case \"\$*\" in *PARTUUID*) cat '$fix/esp.partuuid' 2>/dev/null ;; *PARTTYPE*) echo c12a7328-f81f-11d2-ba4b-00a0c93ec93b ;; *PTTYPE*) echo gpt ;; esac"
    dc_stub blkid "echo gpt"
    dc_stub systemd-detect-virt "echo kvm"
    dc_stub systemctl "exit 1"
    # Only the fixture's /boot is ever asked about; DC_BOOT_UNMOUNTED=1 says it
    # isn't mounted.
    dc_stub mountpoint "case \"\$*\" in */fx/root/boot) [ -z \"\${DC_BOOT_UNMOUNTED:-}\" ]; exit \$? ;; esac; exit 1"
    dc_stub fsck.fat "exit 0"
    # A signature check that accepts what carries a signature; a test of the
    # check itself puts its own sbverify in front.
    dc_stub sbverify "exit 0"
}

# dc_driver TOOL OVERRIDES_FILE: write $DC_BIN/<tool>-driver, which sources the
# tool without its final main call, then the overrides, then runs main.
dc_driver() {
    local tool="$1" overrides="$2" copy="$BATS_TEST_TMPDIR/$1.under-test"
    grep -v '^main "\$@"$' "$DC_REPO/tools/$tool" > "$copy"
    cat > "$DC_BIN/$tool-driver" <<DRV
#!/bin/bash
export LAMBOOT_LIB_DIR='$DC_REPO/lib'
source '$copy'
[[ -r '$overrides' ]] && source '$overrides'
main "\$@"
DRV
    chmod +x "$DC_BIN/$tool-driver"
    # The doctor won't start without its three sibling tools. A machine that
    # has the toolkit installed supplies them by accident; a clean one doesn't.
    # A test that needs a sibling to do something puts its own stub in place.
    if [[ "$tool" == lamboot-doctor ]]; then
        local sibling
        for sibling in lamboot-diagnose lamboot-repair lamboot-esp; do
            [[ -x "$DC_BIN/$sibling" ]] || dc_stub "$sibling" 'echo "not stubbed in this test" >&2; exit 99'
        done
    fi
}

# dc_scan_overrides DEST: write the overrides that aim an online scan at DEST
# (path in DC_OVERRIDES). Call it directly, not in $( ), so the export sticks.
dc_scan_overrides() {
    local dest="$1" f="$BATS_TEST_TMPDIR/overrides.sh"
    DC_OVERRIDES="$f"
    cat > "$f" <<OVR
_scan_root() { printf '%s' '$dest/root'; }
_efi_sysfs_dir() { printf '%s' '$dest/sys'; }
_sys_class_dir() { printf '%s' '$dest/sys/class'; }
OVR
    # The strings a Proxmox OVMF guest gives (the host's own would make every
    # run differ by machine); a test of the check writes its own.
    mkdir -p "$dest/sys/class/dmi/id"
    printf '%s\n' "Proxmox distribution of EDK II" > "$dest/sys/class/dmi/id/bios_vendor"
    printf '%s\n' "4.2026.08-1" > "$dest/sys/class/dmi/id/bios_version"
    printf '%s\n' "Standard PC (Q35 + ICH9, 2009)" > "$dest/sys/class/dmi/id/product_name"
    export LAMBOOT_EFIVARS_DIR="$dest/efivars"
}

# dc_canned_diagnose FINDINGS_JSON [AFTER_JSON]: a lamboot-diagnose stub that
# prints an envelope holding the given findings array (compact, one line, as
# the real tool prints it). A second call, such as the doctor's verification
# scan, gets AFTER_JSON when it is given, so a fix can "work".
dc_canned_diagnose() {
    local findings="$1" after="${2:-$1}" dir="$BATS_TEST_TMPDIR"
    local which
    for which in first after; do
        local f="$findings"
        [[ $which == after ]] && f="$after"
        jq -nc --argjson f "$f" '{schema_version:"v1",tool:"lamboot-diagnose",version:"0",toolkit_version:"0",
            timestamp:"2026-01-01T00:00:00Z",host:"h",run_id:"2026-01-01T00-00-00-abcdef",command:"lamboot-diagnose",
            dry_run:false,exit_code:0,summary:{status:"pass",findings_total:($f|length),
            findings_by_severity:{critical:0,error:0,warning:0,info:0}},findings:$f,actions_taken:[],backup_dir:null}' \
            > "$dir/canned-diagnose.$which.json"
    done
    rm -f "$dir/canned-diagnose.called"
    dc_stub lamboot-diagnose "printf '%s\\n' \"\$*\" >> '$dir/diagnose-args.log'
if [ -e '$dir/canned-diagnose.called' ]; then cat '$dir/canned-diagnose.after.json'; else cat '$dir/canned-diagnose.first.json'; : > '$dir/canned-diagnose.called'; fi
exit 2"
}

# dc_recording_stub NAME [RC]: a stub that appends its arguments, each in
# brackets, to $BATS_TEST_TMPDIR/NAME.log and exits RC.
dc_recording_stub() {
    dc_stub "$1" "{ printf '[%s]' \"\$@\"; printf '\\n'; } >> '$BATS_TEST_TMPDIR/$1.log'; exit ${2:-0}"
}

# dc_finding ID SEVERITY STATUS ARGV_JSON RISK [COMMAND]: one finding object.
dc_finding() {
    jq -nc --arg id "$1" --arg sev "$2" --arg st "$3" --argjson argv "$4" --arg risk "$5" --arg cmd "${6:-}" \
        '{id:$id,category:($id|split(".")[0]),severity:$sev,status:$st,title:("t " + $id),message:"m",context:{},
          remediation:({summary:"s",command:$cmd,doc_url:"u"} + (if ($argv|length)>0 then {action:{argv:$argv,risk:$risk}} else {} end))}'
}

# dc_doctor_overrides: the overrides that let a test run the doctor's plan
# without root and without a real sudo.
dc_doctor_overrides() {
    DC_OVERRIDES="$BATS_TEST_TMPDIR/doctor-overrides.sh"
    cat > "$DC_OVERRIDES" <<'OVR'
maybe_escalate() { :; }
require_root() { :; }
acquire_run_lock() { :; }
OVR
}

# dc_prepare NAME: materialize fixture NAME under $BATS_TEST_TMPDIR/fx, put the
# stubs on PATH and write the driver; the caller may change the tree before
# dc_run. Call it directly, not in $( ), so PATH and the exports stick.
dc_prepare() {
    rm -rf "$BATS_TEST_TMPDIR/fx"
    dc_materialize "$1" "$BATS_TEST_TMPDIR/fx"
    dc_host_stubs "$1" "$BATS_TEST_TMPDIR/fx"
    dc_scan_overrides "$BATS_TEST_TMPDIR/fx"
    dc_driver lamboot-diagnose "$DC_OVERRIDES"
}

# dc_run [ARGS...]: one scan of the prepared tree, stdout in $output, stderr in
# $stderr, exit status in $status.
dc_run() {
    run --separate-stderr lamboot-diagnose-driver --json --esp "$BATS_TEST_TMPDIR/fx/esp" "$@"
}

# dc_scan NAME [ARGS...]: dc_prepare, then dc_run.
dc_scan() {
    local name="$1"; shift
    dc_prepare "$name"
    dc_run "$@"
}

# dc_fjq FILTER: a jq filter over the findings of the last scan, e.g.
# dc_fjq 'select(.id == "kernel.count") | .title'.
dc_fjq() {
    printf '%s' "$output" | jq -r ".findings[] | $1"
}

# dc_run_human [ARGS...]: the same scan without --json, for the text a person reads.
dc_run_human() {
    run --separate-stderr lamboot-diagnose-driver --esp "$BATS_TEST_TMPDIR/fx/esp" "$@"
}

# dc_set_keys DIR NAME SPEC...: write the signature database NAME (PK, KEK, db
# or dbx) into the fixture's efivars directory. A SPEC is x509:NAME (a
# certificate from certs/) or sha256:N (N hashes); no SPEC removes the variable.
dc_set_keys() {
    local dir="$1" name="$2"; shift 2
    local f="$dir/$name-$(dc_guid "$name")"
    rm -f "$f"
    [[ $# -gt 0 ]] || return 0
    python3 -I "$DC_FIXTURES/diagnose-common/make-esl.py" "$f" "$@"
}

# dc_set_text_var DIR NAME TEXT: a variable whose data is TEXT (SbatLevelRT).
dc_set_text_var() {
    local f="$1/$2-$(dc_guid "$2")"
    printf '\x07\x00\x00\x00' > "$f"
    printf '%s' "$3" >> "$f"
}

# dc_set_loader_info DIR TEXT: LoaderInfo, the UTF-16 string the loader that
# started this boot sets; no TEXT removes it.
dc_set_loader_info() {
    local f="$1/LoaderInfo-4a67b082-0a4c-41cf-b6c7-440b29bb8c4f"
    rm -f "$f"
    [[ -n "${2:-}" ]] || return 0
    printf '\x07\x00\x00\x00' > "$f"
    python3 -I -c 'import sys; sys.stdout.buffer.write((sys.argv[1] + "\0").encode("utf-16-le"))' "$2" >> "$f"
    # The volatile variable LamBoot writes for the boot it starts.
    local img="$1/LoaderImageIdentifier-4a67b082-0a4c-41cf-b6c7-440b29bb8c4f"
    rm -f "$img"
    [[ "$2" == LamBoot* ]] || return 0
    printf '\x06\x00\x00\x00' > "$img"
    python3 -I -c 'import sys; sys.stdout.buffer.write((sys.argv[1] + "\0").encode("utf-16-le"))' '\EFI\LamBoot\lambootx64.efi' >> "$img"
}
