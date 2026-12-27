#!/usr/bin/env bats
# Every address a tool prints for a finding leads to a page. The first group
# walks the ids the tools can emit, the second reads real tool output, and the
# third reads the committed sample outputs. A finding id that has no page and
# no family fails here, so a new emit site can't ship a link that returns 404.

bats_require_minimum_version 1.5.0
load fixtures/small/diagnose-common/harness
load fixtures/small/repair-harness/helpers

REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
CATALOG="$REPO_ROOT/docs/findings/catalog.json"
PAGES="$REPO_ROOT/docs/findings"
BASE="https://lamco.ai/products/lamboot-tools/findings"

load support/dev-only

setup() {
    lbt_need jq
    export LAMBOOT_LIB_DIR="$REPO_ROOT/lib"
    # shellcheck disable=SC1091
    source "$REPO_ROOT/lib/lamboot-toolkit-lib.sh"
}

# assert_page_for URL: URL is BASE/<page-id>/ and docs/findings/<page-id>.md exists.
assert_page_for() {
    local url="$1" rel
    [[ "$url" == "$BASE/"*/ ]] || { echo "not base/page-id/: $url" >&2; return 1; }
    rel="${url#"$BASE"/}"
    rel="${rel%/}"
    [[ "$rel" != */* ]] || { echo "page id has a slash: $url" >&2; return 1; }
    [ -f "$PAGES/$rel.md" ] || { echo "no page for $url (docs/findings/$rel.md)" >&2; return 1; }
}

# assert_output_urls_have_pages: every finding id in $output (an envelope) and
# every doc_url in it leads to a page.
assert_output_urls_have_pages() {
    local id url n=0
    printf '%s' "$output" | jq -e '.findings | length > 0' >/dev/null || { echo "no findings in: ${output:0:300}" >&2; return 1; }
    while IFS= read -r id; do
        assert_page_for "$(finding_doc_url "$id")" || { echo "finding $id" >&2; return 1; }
        n=$((n + 1))
    done < <(printf '%s' "$output" | jq -r '.findings[].id' | sort -u)
    while IFS= read -r url; do
        [ -n "$url" ] || continue
        assert_page_for "$url" || return 1
        n=$((n + 1))
    done < <(printf '%s' "$output" | jq -r '.findings[].remediation.doc_url? // empty' | sort -u)
    [ "$n" -gt 0 ]
}

# Two or more realistic instances of each family: what a real host produces.
FAMILY_SAMPLES=(
    "bls.ENTRY.valid:bls.6.12.0-1.fc45.x86_64.valid bls.fedora-rescue.valid bls.0-rescue-4f0c.valid"
    "bootloader.NAME.present:bootloader.grub.present bootloader.systemd-boot.present bootloader.zfsbootmenu.present"
    "bootloader.NAME.pe_format:bootloader.refind.pe_format bootloader.limine.pe_format bootloader.windows.pe_format"
    "esp.inventory.bootloader.NAME:esp.inventory.bootloader.grub esp.inventory.bootloader.shim esp.inventory.bootloader.zfsbootmenu"
    "ukibuild.inspect.sectionNAME:ukibuild.inspect.section.linux ukibuild.inspect.section.initrd ukibuild.inspect.section.osrel"
    "fleet.vm.VMID.integration:fleet.vm.101.integration fleet.vm.9001.integration"
    "fleet.vm.VMID.hookscript_unavailable:fleet.vm.101.hookscript_unavailable fleet.vm.9001.hookscript_unavailable"
    "fleet.verify.VMID:fleet.verify.101 fleet.verify.129"
    "fleet.audit.VMID.migration:fleet.audit.101.migration fleet.audit.9001.migration"
    "keys.status.var_NAME:keys.status.var_PK keys.status.var_dbx keys.status.var_MokListRT"
    "nvram.CATEGORY:nvram.duplicate nvram.dead-os nvram.a-category-from-the-future"
    "claim.NAME:claim.rust_no_std claim.trust_log_exists claim.a_claim_added_later"
    "capcheck.domain.DOMAIN.CHECK:capcheck.domain.secure-boot.state capcheck.domain.firmware-id.smbios-type-0 capcheck.domain.a-new-domain.a-new-check"
    "capcheck.quirk.QUIRK:capcheck.quirk.q35-shpchp capcheck.quirk.hyperv-gen2.legacy-nvram"
)

@test "every catalog id, family and listed instance maps to its own page" {
    local id
    while IFS= read -r id; do
        [ "$(finding_doc_url "$id")" = "$BASE/$id/" ] || { echo "$id: $(finding_doc_url "$id")" >&2; return 1; }
        assert_page_for "$BASE/$id/"
    done < <(jq -r '.ids[].id, .families[].id, (.families[].instances[]?)' "$CATALOG")
}

@test "the realistic instances of every family map to a page: its own, or the family's" {
    local entry fam id n=0 fams
    fams=$(jq -r '.families[].id' "$CATALOG" | sort)
    for entry in "${FAMILY_SAMPLES[@]}"; do
        fam="${entry%%:*}"
        grep -qxF -- "$fam" <<< "$fams" || { echo "the sample table names $fam, which isn't a catalog family" >&2; return 1; }
        local count=0
        for id in ${entry#*:}; do
            count=$((count + 1))
            n=$((n + 1))
            assert_page_for "$(finding_doc_url "$id")" || { echo "instance $id of $fam" >&2; return 1; }
        done
        [ "$count" -ge 2 ] || { echo "$fam has fewer than two samples" >&2; return 1; }
    done
    [ "$(printf '%s\n' "${FAMILY_SAMPLES[@]}" | wc -l)" -eq "$(jq '.families | length' "$CATALOG")" ] || { echo "a family has no sample line" >&2; return 1; }
    [ "$n" -ge 30 ]
}

@test "an instance the code doesn't list links to the family page, not to a page that doesn't exist" {
    [ "$(finding_doc_url fleet.vm.101.integration)" = "$BASE/fleet.vm.VMID.integration/" ]
    [ ! -e "$PAGES/fleet.vm.101.integration.md" ]
    [ "$(finding_doc_url nvram.a-category-from-the-future)" = "$BASE/nvram.CATEGORY/" ]
}

@test "diagnose: every finding and doc_url from every diagnose fixture has a page" {
    local name
    dc_isolate
    for name in diagnose-arch-101-grub diagnose-arch-392-lamboot-entries diagnose-arch-392-uki \
                diagnose-debian-370-shim-grub diagnose-fedora-140-setupmode diagnose-fedora-201 \
                diagnose-fedora-391-sdboot diagnose-opensuse-130-btrfs diagnose-ubuntu-120; do
        rm -rf "$BATS_TEST_TMPDIR/fx"
        dc_materialize "$name" "$BATS_TEST_TMPDIR/fx"
        dc_host_stubs "$name" "$BATS_TEST_TMPDIR/fx"
        dc_scan_overrides "$BATS_TEST_TMPDIR/fx"
        dc_driver lamboot-diagnose "$DC_OVERRIDES"
        run --separate-stderr lamboot-diagnose-driver --json --esp "$BATS_TEST_TMPDIR/fx/esp"
        [ "$status" -eq 0 ] || [ "$status" -eq 2 ]
        assert_output_urls_have_pages || { echo "fixture $name" >&2; return 1; }
    done
}

@test "esp: check and inventory output has a page for every finding and doc_url" {
    local sub
    rh_setup
    rh_esp_installed
    export RH_ESP_DEV="$BATS_TEST_TMPDIR/dev-esp1"
    : > "$RH_ESP_DEV"
    rh_mount_esp "ro,relatime"
    export STUB_FSCK_N_RC=1
    for sub in check inventory; do
        run --separate-stderr timeout 20 bash "$RH_ASROOT" "$RH_ESPTOOL" "$sub" --esp "$RH_ESP" --json
        assert_output_urls_have_pages || { echo "esp $sub" >&2; return 1; }
    done
}

@test "the committed sample outputs print only addresses that have a page" {
    lbt_dev_only docs/handoff
    local f url n=0
    for f in "$REPO_ROOT"/docs/handoff/samples/*.txt; do
        while IFS= read -r url; do
            assert_page_for "$url" || { echo "in ${f##*/}" >&2; return 1; }
            n=$((n + 1))
        done < <(grep -oE 'https://[^ "]*/findings/[^ "]*' "$f" | sort -u)
    done
    [ "$n" -ge 3 ]
}

@test "the sample outputs and the pages name no other findings address" {
    run grep -rIn -E 'github\.com/lamco-admin/lamboot-tools/blob/[^ ]*/docs/findings' "$PAGES" $(ls -d "$REPO_ROOT/docs/handoff" 2>/dev/null)
    [ "$status" -eq 1 ]
}

@test "every page's metadata has the fields the site needs, and its url is the library's base plus the page id" {
    run python3 -I - "$REPO_ROOT" <<'PY'
import json, os, re, sys
root = sys.argv[1]
lib = open(os.path.join(root, "lib/lamboot-toolkit-lib.sh"), encoding="utf-8").read()
base = re.search(r'^LAMBOOT_DOC_BASE="([^"]+)"$', lib, re.M).group(1)
d = os.path.join(root, "docs/findings")
bad, n = [], 0
for fn in sorted(os.listdir(d)):
    if not fn.endswith(".md") or fn in ("INDEX.md", "README.md"):
        continue
    page = fn[:-3]
    text = open(os.path.join(d, fn), encoding="utf-8").read()
    meta = json.loads(re.search(r"<!-- finding-meta\n(.*?)\n-->", text, re.S).group(1))
    n += 1
    for key in ("id", "kind", "title", "tool", "tools", "url"):
        if not meta.get(key):
            bad.append("%s: no %s" % (page, key))
    if meta.get("id") != page and meta.get("kind") != "instance":
        bad.append("%s: id is %r" % (page, meta.get("id")))
    if meta.get("url") != "%s/%s/" % (base, page):
        bad.append("%s: url is %r" % (page, meta.get("url")))
    if meta["kind"] in ("finding", "family", "instance") and not meta.get("severities"):
        bad.append("%s: no severities" % page)
    if meta["kind"] in ("finding", "family", "instance") and "since" not in meta:
        bad.append("%s: no since" % page)
print("\n".join(bad[:20]))
print("pages checked: %d" % n, file=sys.stderr)
sys.exit(1 if bad or n < 390 else 0)
PY
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
}

@test "the page ids use only letters, digits, dot, underscore and hyphen" {
    local f id
    for f in "$PAGES"/*.md; do
        id="${f##*/}"; id="${id%.md}"
        case "$id" in INDEX|README) continue ;; esac
        [[ "$id" =~ ^[A-Za-z0-9._-]+$ ]] || { echo "page id with another character: $id" >&2; return 1; }
    done
}
