# Shared by tests/uki-build-*.bats: synthetic stubs, sparse kernels, a driver
# that replaces offline_setup. Everything lives under BATS_TEST_TMPDIR.

UKI_REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
UKI_TOOL="$UKI_REPO/tools/lamboot-uki-build"
UKI_MAKE_STUB="$UKI_REPO/tests/fixtures/small/make-stub.py"
UKI_BASES=(0x0 0x140000000 0x14df90000)

uki_setup() {
    export LAMBOOT_LIB_DIR="$UKI_REPO/lib"
    export XDG_RUNTIME_DIR="$BATS_TEST_TMPDIR/xdg" TMPDIR="$BATS_TEST_TMPDIR/tmp"
    export LAMBOOT_LOCK_FILE="$BATS_TEST_TMPDIR/lock"
    export LAMBOOT_BACKUP_ROOT="$BATS_TEST_TMPDIR/backups"
    mkdir -p "$XDG_RUNTIME_DIR" "$TMPDIR" "$LAMBOOT_BACKUP_ROOT" "$BATS_TEST_TMPDIR/out"
    chmod 0700 "$XDG_RUNTIME_DIR" "$LAMBOOT_BACKUP_ROOT"
    cd "$BATS_TEST_TMPDIR"
}

uki_stub() {   # uki_stub NAME IMAGE_BASE [extra make-stub args]
    local name="$1" base="$2"; shift 2
    python3 "$UKI_MAKE_STUB" "$BATS_TEST_TMPDIR/$name.efi" --image-base "$base" "$@"
}

# uki_kernel NAME SIZE: a sparse file with recognizable bytes at both ends
# (never written out in full).
uki_kernel() {
    local name="$1" size="$2"
    truncate -s "$size" "$BATS_TEST_TMPDIR/$name"
    printf 'LBT-KERNEL-HEAD' | dd of="$BATS_TEST_TMPDIR/$name" conv=notrunc status=none
    printf 'LBT-KERNEL-TAIL' | dd of="$BATS_TEST_TMPDIR/$name" bs=1 seek=$(( $(stat -c %s "$BATS_TEST_TMPDIR/$name") - 15 )) conv=notrunc status=none
}

# uki_sections FILE: NAME VMA SIZE FILEOFF per section, from objdump.
uki_sections() {
    objdump -h "$1" | awk '$1 ~ /^[0-9]+$/ && $2 ~ /^\./ { print $2, $4, $3, $6 }'
}

# uki_driver OVERRIDES: a copy of the tool without its final main call, then
# the overrides, then main.
uki_driver() {
    local overrides="$1" copy="$BATS_TEST_TMPDIR/uki.under-test"
    grep -v '^main "\$@"$' "$UKI_TOOL" > "$copy"
    cat > "$BATS_TEST_TMPDIR/uki-driver" <<DRV
#!/bin/bash
export LAMBOOT_LIB_DIR='$UKI_REPO/lib'
source '$copy'
source '$overrides'
main "\$@"
DRV
    chmod +x "$BATS_TEST_TMPDIR/uki-driver"
}

uki_stub_on_path() {
    local name="$1" body="$2"
    mkdir -p "$BATS_TEST_TMPDIR/bin"
    printf '#!/bin/bash\n%s\n' "$body" > "$BATS_TEST_TMPDIR/bin/$name"
    chmod +x "$BATS_TEST_TMPDIR/bin/$name"
    case ":$PATH:" in *":$BATS_TEST_TMPDIR/bin:"*) ;; *) PATH="$BATS_TEST_TMPDIR/bin:$PATH" ;; esac
}

# ── A fixture system for install, build defaults and hooks ───────────────

UKI_MID=0123456789abcdef0123456789abcdef

# uki_root: a system tree at $ROOT, an ESP at $ESP, a staging directory at
# $STAGE and a driver ($DRV) that doesn't ask for root.
uki_root() {
    ROOT="$BATS_TEST_TMPDIR/root"; ESP="$BATS_TEST_TMPDIR/esp"; STAGE="$BATS_TEST_TMPDIR/stage"
    DRV="$BATS_TEST_TMPDIR/uki-driver"
    mkdir -p "$ROOT/etc/kernel" "$ROOT/boot" "$ROOT/usr/lib/systemd/boot/efi" "$ROOT/usr/lib/modules" "$ESP/EFI/Linux"
    printf '%s\n' "$UKI_MID" > "$ROOT/etc/machine-id"
    printf 'ID=lbt\nNAME="LamBoot test"\n' > "$ROOT/etc/os-release"
    printf 'root=UUID=aaaa ro quiet\n' > "$ROOT/etc/kernel/cmdline"
    python3 "$UKI_MAKE_STUB" "$ROOT/usr/lib/systemd/boot/efi/linuxx64.efi.stub" --image-base 0x140000000
    : > "$BATS_TEST_TMPDIR/empty.conf"
    printf 'require_root() { :; }\n' > "$BATS_TEST_TMPDIR/root-overrides.sh"
    uki_driver "$BATS_TEST_TMPDIR/root-overrides.sh"
    uki_secure_boot 0
    UKI_ARGS=(--root "$ROOT" --esp "$ESP" --stage-dir "$STAGE" --backend objcopy --config "$BATS_TEST_TMPDIR/empty.conf")
}

# uki_add_kernel VERSION [noinitrd]: the Debian layout.
uki_add_kernel() {
    local v="$1"
    truncate -s 1M "$ROOT/boot/vmlinuz-$v"
    printf 'LBT-KERNEL-%s' "$v" | dd of="$ROOT/boot/vmlinuz-$v" conv=notrunc status=none
    [[ "${2:-}" == noinitrd ]] || head -c 131072 /dev/urandom > "$ROOT/boot/initrd.img-$v"
}

# uki_running VERSION: `uname -r` answers VERSION.
uki_running() {
    uki_stub_on_path uname "if [ \"\$1\" = -r ]; then echo '$1'; exit 0; fi; exec /usr/bin/uname \"\$@\""
}

# uki_esp_listing: every path and the hash of every file, for before-and-after comparison.
uki_esp_listing() {
    (cd "$ESP" && { find . | sort; find . -type f -exec sha256sum {} + | sort -k2; })
}

# uki_keys: a throwaway key and certificate (db.key, db.crt) in the scratch folder.
uki_keys() {
    openssl req -x509 -newkey rsa:2048 -nodes -keyout "$BATS_TEST_TMPDIR/db.key" -out "$BATS_TEST_TMPDIR/db.crt" -subj /CN=lbt-uki -days 2 2>/dev/null
    chmod 0600 "$BATS_TEST_TMPDIR/db.key"
}

# uki_secure_boot VALUE: a SecureBoot variable of 0 or 1.
uki_secure_boot() {
    mkdir -p "$BATS_TEST_TMPDIR/efivars"
    printf '\x07\x00\x00\x00\x0'"$1" > "$BATS_TEST_TMPDIR/efivars/SecureBoot-8be4df61-93ca-11d2-aa0d-00e098032b8c"
    export LAMBOOT_EFIVARS_DIR="$BATS_TEST_TMPDIR/efivars"
}

# What a build needs, inside the root the hooks are written into.
root_can_build() {
    mkdir -p "$ROOT/usr/bin" "$ROOT/usr/lib/systemd/boot/efi"
    : > "$ROOT/usr/bin/ukify"; chmod +x "$ROOT/usr/bin/ukify"
    : > "$ROOT/usr/lib/systemd/boot/efi/linuxx64.efi.stub"
}
