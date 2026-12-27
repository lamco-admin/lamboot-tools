#!/usr/bin/env bats
# Every command lamboot-repair or lamboot-esp suggests exists. The three
# finding pages that showed a command the toolkit didn't have were
# `lamboot-esp repair`, `lamboot-repair --reset-counter` and `lamboot-esp
# recreate`; the first two are built (E3, R1) and the third belongs to
# lamboot-diagnose and the 0.11.0 ESP lifecycle. This runs both tools over
# fixtures that make them suggest things and checks each suggested command line
# against the registries the pages are checked against.

load fixtures/small/repair-harness/helpers

setup() {
    rh_repair_setup
    RO_OPTS="ro,relatime,fmask=0077,dmask=0077,codepage=437,iocharset=ascii,shortname=mixed,utf8,errors=remount-ro"
    RUNS="$BATS_TEST_TMPDIR/runs"
    mkdir -p "$RUNS"
    N=0
}

save() { N=$((N + 1)); printf '%s' "$output" > "$RUNS/$N.json"; }
repair_run() { rh_repair "$@" --json </dev/null; save; }
esp_run() { run --separate-stderr timeout 20 bash "$RH_ASROOT" "$RH_ESPTOOL" "$@" --json </dev/null; save; }

@test "every remediation command either tool emits in these runs parses against the registries" {
    # repair: a missing fallback, a bare LamBoot fallback, fs errors, no fstab line, a crash loop, an unmounted ESP
    rm "$RH_ESP/EFI/BOOT/BOOTX64.EFI"; repair_run --dry-run
    rh_fake_lamboot "$RH_ESP/EFI/BOOT/BOOTX64.EFI" BARE; repair_run --dry-run
    rh_mount_esp "$RO_OPTS"; STUB_FSCK_N_RC=1 repair_run --dry-run
    rh_mount_esp
    printf '/dev/vda1 / ext4 defaults 0 1\n' > "$LAMBOOT_ETC_ROOT/etc/fstab"; repair_run --dry-run
    printf '\x07\x00\x00\x00\x03' > "$LAMBOOT_EFIVARS_DIR/LamBootCrashCount-4c414d42-4f4f-5400-0000-000000000001"
    printf '\x07\x00\x00\x00\x01' > "$LAMBOOT_EFIVARS_DIR/LamBootState-4c414d42-4f4f-5400-0000-000000000001"
    repair_run --dry-run
    repair_run rollback --dry-run
    # esp: stale files, a clean preview, a missing --src, a refused mount, a small ESP
    printf 'T\n' > "$RH_ESP/EFI/LamBoot/x.efi.lamboot-tmp.1"
    esp_run check --esp "$RH_ESP"
    esp_run clean --esp "$RH_ESP"
    esp_run clean --esp "$RH_ESP" --category dead-bls,empty-dirs,orphan-vendor-dirs
    esp_run deploy --esp "$RH_ESP"
    : > "$RH_MNT"; STUB_ESP_UNMOUNTED_DEV="$RH_ESP_DEV" RH_ESP_UNMOUNTED=1 STUB_FSCK_N_RC=1 esp_run mount --esp "$RH_ESP"
    run python3 -I - "$RH_REPO" "$RUNS" <<'PY'
import importlib.util, json, os, sys
root, runs = sys.argv[1], sys.argv[2]
spec = importlib.util.spec_from_file_location("g", os.path.join(root, "scripts/gen-findings-index.py"))
g = importlib.util.module_from_spec(spec); spec.loader.exec_module(g)
regs = g.dump_registries(root, None, None)
bad, checked = [], 0
for fn in sorted(os.listdir(runs)):
    try:
        doc = json.load(open(os.path.join(runs, fn)))
    except ValueError:
        bad.append("%s: not JSON" % fn); continue
    for f in doc.get("findings", []):
        rem = f.get("remediation") or {}
        cmd = rem.get("command") or ""
        if not g.runnable(cmd):
            continue
        checked += 1
        for problem in g.validate_command(cmd, regs):
            bad.append("%s: %s: %s: %s" % (fn, f["id"], cmd, problem))
print("\n".join(bad))
print("commands checked: %d" % checked, file=sys.stderr)
sys.exit(1 if bad or checked < 8 else 0)
PY
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
}

@test "the commands the pages name for these tools exist: lamboot-esp repair and lamboot-repair --reset-counter" {
    run python3 -I - "$RH_REPO" <<'PY'
import importlib.util, json, os, sys
root = sys.argv[1]
spec = importlib.util.spec_from_file_location("g", os.path.join(root, "scripts/gen-findings-index.py"))
g = importlib.util.module_from_spec(spec); spec.loader.exec_module(g)
regs = g.dump_registries(root, None, None)
bad = []
for c in ("sudo lamboot-esp repair", "sudo lamboot-repair --reset-counter", "sudo lamboot-esp mount", "sudo lamboot-esp list --files",
          "sudo lamboot-repair rollback", "sudo lamboot-repair run --category esp", "sudo lamboot-repair preview"):
    bad += ["%s: %s" % (c, p) for p in g.validate_command(c, regs)]
print("\n".join(bad))
sys.exit(1 if bad else 0)
PY
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
}
