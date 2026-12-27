#!/usr/bin/env bats
# An id that carries a run-time value (a VM id, a boot entry name, a PE section)
# is an instance of a family, and its finding links to the family's page. The
# table that says so is lib/lamboot-finding-families.tsv, generated from the
# catalog; finding_doc_url reads it once per process.

load support/helpers
load support/dev-only

setup() {
    lbt_isolate_env
    export LAMBOOT_LIB_DIR="$LBT_REPO/lib"
    lbt_load_lib
}

@test "an instance of a family links to the family's page" {
    [ "$(finding_doc_url fleet.vm.101.integration)" = "$LAMBOOT_DOC_BASE/fleet.vm.VMID.integration/" ]
    [ "$(finding_doc_url fleet.vm.9000.hookscript_unavailable)" = "$LAMBOOT_DOC_BASE/fleet.vm.VMID.hookscript_unavailable/" ]
    [ "$(finding_doc_url fleet.verify.129)" = "$LAMBOOT_DOC_BASE/fleet.verify.VMID/" ]
    [ "$(finding_doc_url ukibuild.inspect.section.linux)" = "$LAMBOOT_DOC_BASE/ukibuild.inspect.sectionNAME/" ]
    [ "$(finding_doc_url capcheck.quirk.q35-shpchp)" = "$LAMBOOT_DOC_BASE/capcheck.quirk.QUIRK/" ]
}

@test "a placeholder that can hold dots still ends where the id's fixed text ends" {
    [ "$(finding_doc_url bls.6.12.0-1.fc45.x86_64.valid)" = "$LAMBOOT_DOC_BASE/bls.ENTRY.valid/" ]
    [ "$(finding_doc_url capcheck.domain.firmware-id.a.check.with.dots)" = "$LAMBOOT_DOC_BASE/capcheck.domain.DOMAIN.CHECK/" ]
}

@test "a value the code lists keeps its own instance page, and an unlisted value falls to the family" {
    [ "$(finding_doc_url bootloader.grub.present)" = "$LAMBOOT_DOC_BASE/bootloader.grub.present/" ]
    [ "$(finding_doc_url bootloader.zfsbootmenu.present)" = "$LAMBOOT_DOC_BASE/bootloader.NAME.present/" ]
    [ "$(finding_doc_url bootloader.limine.pe_format)" = "$LAMBOOT_DOC_BASE/bootloader.NAME.pe_format/" ]
    [ "$(finding_doc_url nvram.orphan-bootorder)" = "$LAMBOOT_DOC_BASE/nvram.orphan-bootorder/" ]
    [ "$(finding_doc_url nvram.a-new-category)" = "$LAMBOOT_DOC_BASE/nvram.CATEGORY/" ]
}

@test "a fixed id that a family pattern would also match keeps its own page" {
    [ "$(finding_doc_url nvram.busy)" = "$LAMBOOT_DOC_BASE/nvram.busy/" ]
    [ "$(finding_doc_url fleet.vm.skipped)" = "$LAMBOOT_DOC_BASE/fleet.vm.skipped/" ]
    [ "$(finding_doc_url keys.status.mode)" = "$LAMBOOT_DOC_BASE/keys.status.mode/" ]
}

@test "an id no family matches and no page lists is its own page id, so a catalog gap shows" {
    [ "$(finding_doc_url zzz.no_such_finding)" = "$LAMBOOT_DOC_BASE/zzz.no_such_finding/" ]
    [ "$(finding_page_id zzz.no_such_finding)" = "zzz.no_such_finding" ]
}

@test "an id with a tab or newline in it is never looked up in the table" {
    local nl=$'\n'
    [ "$(finding_page_id "fleet.vm.1.integration${nl}page	fleet.verify.1")" = "fleet.vm.1.integration${nl}page	fleet.verify.1" ]
    [[ "$(finding_doc_url "a${nl}b")" == *"/a%0Ab/" ]]
}

@test "without the table every id is its own page, with no error and no output on stderr" {
    local empty="$BATS_TEST_TMPDIR/empty-lib"
    mkdir -p "$empty"
    run --separate-stderr bash -c 'LAMBOOT_LIB_DIR="$1"; source "$2"; finding_doc_url fleet.vm.101.integration' _ "$empty" "$LBT_LIB"
    [ "$status" -eq 0 ]
    [ "$output" = "https://lamco.ai/products/lamboot-tools/findings/fleet.vm.101.integration/" ]
    [ -z "$stderr" ]
}

@test "the table is read once per process: removing the file after the first call changes nothing" {
    local copy="$BATS_TEST_TMPDIR/lib-copy"
    mkdir -p "$copy"
    cp "$LBT_REPO/lib/lamboot-finding-families.tsv" "$copy/"
    run bash -c 'LAMBOOT_LIB_DIR="$1"; source "$2"; a=$(finding_doc_url fleet.vm.1.integration); rm "$1/lamboot-finding-families.tsv"; b=$(finding_doc_url fleet.vm.2.integration); printf "%s\n%s\n" "$a" "$b"' _ "$copy" "$LBT_LIB"
    [ "$status" -eq 0 ]
    [ "${lines[0]}" = "https://lamco.ai/products/lamboot-tools/findings/fleet.vm.VMID.integration/" ]
    [ "${lines[1]}" = "${lines[0]}" ]
}

@test "a call in a subshell does not read the file again" {
    local copy="$BATS_TEST_TMPDIR/lib-copy"
    mkdir -p "$copy"
    cp "$LBT_REPO/lib/lamboot-finding-families.tsv" "$copy/"
    run bash -c 'LAMBOOT_LIB_DIR="$1"; source "$2"; : > "$1/lamboot-finding-families.tsv"; for i in 1 2 3; do u=$(finding_doc_url fleet.verify.$i); done; printf "%s" "$u"' _ "$copy" "$LBT_LIB"
    [ "$output" = "https://lamco.ai/products/lamboot-tools/findings/fleet.verify.VMID/" ]
}

@test "the table is generated: it equals a fresh run of the generator" {
    lbt_dev_only docs/findings/_source
    run python3 "$LBT_REPO/scripts/gen-findings-index.py" --root "$LBT_REPO" --check families
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
}

@test "the table has one family line per catalog family and one page line per page id, family lines first" {
    lbt_require_jq
    local tsv="$LBT_REPO/lib/lamboot-finding-families.tsv" cat="$LBT_REPO/docs/findings/catalog.json"
    [ "$(grep -c '^family	' "$tsv")" -eq "$(jq '.families | length' "$cat")" ]
    { jq -r '.ids[].id, .families[].id, (.families[].instances[]?)' "$cat"; jq -r '.[].old' "$LBT_REPO/docs/findings/aliases.json"; } | sort -u > "$BATS_TEST_TMPDIR/want"
    awk -F'\t' '$1 == "page" { print $2 }' "$tsv" | sort > "$BATS_TEST_TMPDIR/have"
    diff "$BATS_TEST_TMPDIR/want" "$BATS_TEST_TMPDIR/have"
    # shellcheck disable=SC2016  # awk program
    awk -F'\t' '$1 == "page" { seen = 1 } $1 == "family" && seen { bad = 1 } END { exit bad }' "$tsv"
}

@test "no id the catalog knows matches the pattern of a family other than its own" {
    lbt_require_jq
    local cat="$LBT_REPO/docs/findings/catalog.json" id fam re page n
    local -a res=() pages=()
    while IFS=$'\t' read -r kind re page; do
        [ "$kind" = family ] || continue
        res+=("$re"); pages+=("$page")
    done < "$LBT_REPO/lib/lamboot-finding-families.tsv"
    while IFS=$'\t' read -r id fam; do
        n=0
        for i in "${!res[@]}"; do
            if [[ "$id" =~ ${res[i]} ]]; then
                n=$((n + 1))
                [ -z "$fam" ] || [ "${pages[i]}" = "$fam" ] || { echo "$id matches the pattern of ${pages[i]}, not its own family $fam" >&2; return 1; }
            fi
        done
        [ "$n" -le 1 ] || { echo "$id matches $n family patterns" >&2; return 1; }
    done < <(jq -r '(.ids[] | [.id, ""]), (.families[] | . as $f | $f.instances[]? | [., $f.id]) | @tsv' "$cat")
}

@test "every family's pattern matches each instance the catalog lists for it" {
    lbt_require_jq
    local fam re id
    while IFS=$'\t' read -r fam re; do
        while IFS= read -r id; do
            [[ "$id" =~ $re ]] || { echo "$fam: its own instance $id doesn't match $re" >&2; return 1; }
        done < <(jq -r --arg f "$fam" '.families[] | select(.id == $f) | .instances[]?' "$LBT_REPO/docs/findings/catalog.json")
    done < <(jq -r '.families[] | [.id, .match] | join("\t")' "$LBT_REPO/docs/findings/catalog.json")
}

@test "the table ships: packaging lists it, and make install puts it next to the library" {
    grep -qE '^ship[[:space:]]+lamboot-finding-families\.tsv$' "$LBT_REPO/packaging/lib-files.txt"
    local stage="$BATS_TEST_TMPDIR/stage"
    run timeout 120 make -C "$LBT_REPO" install DESTDIR="$stage" PREFIX=/usr </dev/null
    [ "$status" -eq 0 ] || { echo "${output:0:600}" >&2; return 1; }
    [ -f "$stage/usr/lib/lamboot-tools/lamboot-finding-families.tsv" ]
    cmp "$LBT_REPO/lib/lamboot-finding-families.tsv" "$stage/usr/lib/lamboot-tools/lamboot-finding-families.tsv"
}

@test "an installed library finds the table in its own directory" {
    local stage="$BATS_TEST_TMPDIR/stage"
    run timeout 120 make -C "$LBT_REPO" install DESTDIR="$stage" PREFIX=/usr </dev/null
    [ "$status" -eq 0 ]
    run bash -c 'LAMBOOT_LIB_DIR="$1/usr/lib/lamboot-tools"; source "$1/usr/lib/lamboot-tools/lamboot-toolkit-lib.sh"; finding_doc_url fleet.vm.55.integration' _ "$stage"
    [ "$output" = "https://lamco.ai/products/lamboot-tools/findings/fleet.vm.VMID.integration/" ]
}
