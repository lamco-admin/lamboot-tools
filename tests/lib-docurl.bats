#!/usr/bin/env bats
# One function builds every finding's documentation URL.

load support/helpers

setup() {
    lbt_isolate_env
    export LAMBOOT_LIB_DIR="$LBT_REPO/lib"
    lbt_load_lib
}

@test "LAMBOOT_DOC_BASE is the findings directory of the product pages on the site" {
    [ "$LAMBOOT_DOC_BASE" = "https://lamco.ai/products/lamboot-tools/findings" ]
}

@test "finding_doc_url maps an id to base/id/ with a trailing slash and no .md" {
    [ "$(finding_doc_url esp.free_space)" = "https://lamco.ai/products/lamboot-tools/findings/esp.free_space/" ]
    [[ "$(finding_doc_url esp.free_space)" != *.md* ]]
}

@test "finding_doc_url keeps the dots (a dotted id does not become a path)" {
    [[ "$(finding_doc_url bootloader.grub.pe_format)" != */bootloader/* ]]
}

@test "finding_doc_url keeps + and - and percent-encodes everything else" {
    [ "$(finding_doc_url 'kernel.6.12.117+deb13-amd64.initrd')" = "$LAMBOOT_DOC_BASE/kernel.6.12.117+deb13-amd64.initrd/" ]
    [ "$(finding_doc_url 'a/../b c')" = "$LAMBOOT_DOC_BASE/a%2F..%2Fb%20c/" ]
}

@test "finding_doc_url with an empty id fails (fail closed)" {
    run finding_doc_url ""
    [ "$status" -eq 1 ]
}

@test "remediation_json builds summary, command and the doc_url, escaped" {
    lbt_require_jq
    local r
    r=$(remediation_json "esp.free_space" 'Free "space"' 'sudo lamboot-esp clean')
    echo "$r" | jq -e --arg u "$LAMBOOT_DOC_BASE/esp.free_space/" '.summary == "Free \"space\"" and .command == "sudo lamboot-esp clean" and .doc_url == $u' >/dev/null
}

@test "_remediation_json (the per-tool name) gives the same result" {
    [ "$(_remediation_json esp.x "S" "C")" = "$(remediation_json esp.x "S" "C")" ]
}

@test "the Python envelope builds the same URL as bash for a table of ids" {
    local id
    for id in esp.free_space 'kernel.6.12.117+deb13-amd64.initrd' 'a/../b c' fleet.vm.101.integration bls.6.12.0-1.fc45.x86_64.valid nvram.orphan-bootorder nvram.no-such-category bootloader.limine.pe_format; do
        run python3 -c '
import sys
sys.path.insert(0, sys.argv[1])
from lamboot_toolkit import envelope
print(envelope.finding_doc_url(sys.argv[2]), end="")' "$LBT_REPO/tools" "$id"
        [ "$status" -eq 0 ]
        [ "$output" = "$(finding_doc_url "$id")" ]
    done
}
