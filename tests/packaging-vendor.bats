#!/usr/bin/env bats
# publish/vendor-binaries.sh and the vendored files: the build is reproducible
# by recipe, the script never clobbers the notices, and what is committed is
# static, recorded and licensed. No cargo runs here (VENDOR_PLAN=1 prints the
# commands and changes nothing).

load support/helpers
load support/dev-only

SCRIPT="$BATS_TEST_DIRNAME/../publish/vendor-binaries.sh"
PROV="$BATS_TEST_DIRNAME/../vendor/BINARY-PROVENANCE.txt"

@test "the build plan remaps the build machine's paths and builds --locked, for every binary and arch" {
    lbt_dev_only publish
    run env VENDOR_PLAN=1 "$SCRIPT"
    [ "$status" -eq 0 ]
    [ "$(grep -c 'cargo build' <<<"$output")" -eq 4 ]
    [ "$(grep -c -- '--locked' <<<"$output")" -ge 4 ]
    [ "$(grep -c -- '--remap-path-prefix=.*=/cargo' <<<"$output")" -eq 4 ]
    [ "$(grep -c -- '--remap-path-prefix=.*=/src' <<<"$output")" -eq 4 ]
}

@test "the plan changes nothing in the vendor tree" {
    lbt_dev_only publish
    local before after
    before=$(cd "$LBT_REPO/vendor" && find . -type f -print0 | sort -z | xargs -0 sha256sum | sha256sum)
    VENDOR_PLAN=1 "$SCRIPT" >/dev/null 2>&1
    after=$(cd "$LBT_REPO/vendor" && find . -type f -print0 | sort -z | xargs -0 sha256sum | sha256sum)
    [ "$before" = "$after" ]
}

@test "the script neither wipes the notices nor installs a rustup target nor copies a tag's stale notices" {
    lbt_dev_only publish
    ! grep -nE 'rm -rf .*notices' "$SCRIPT"
    ! grep -n 'rustup target add' "$SCRIPT" | grep -v 'run  rustup'
    ! grep -nE '^\s*cp "\$src"' "$SCRIPT"
    grep -q 'cargo about generate' "$SCRIPT"
}

@test "the script names the components' real status" {
    lbt_dev_only publish
    ! grep -qi 'stay private and off crates.io' "$SCRIPT"
}

@test "each committed binary is static, recorded in the provenance file, and runs at its pinned version" {
    lbt_unless_repacked vendor/bin
    local arch bin sum
    for arch in x86_64 aarch64; do
        for bin in lamboot-capcheck lamboot-reader; do
            local f="$LBT_REPO/vendor/bin/$arch/$bin"
            [ -f "$f" ]
            ! file "$f" | grep -qi 'dynamically linked'
            sum=$(sha256sum "$f" | cut -d' ' -f1)
            grep -q "$sum" "$PROV" || { echo "$arch/$bin isn't in the provenance file" >&2; false; }
        done
    done
    run "$LBT_REPO/vendor/bin/x86_64/lamboot-capcheck" --version
    [[ "$output" == *"$(awk -F' [|] ' '$1 == "lamboot-capcheck" { sub(/^v/, "", $2); print $2; exit }' "$PROV")"* ]]
    run "$LBT_REPO/vendor/bin/x86_64/lamboot-reader" --version
    [[ "$output" == *"$(awk -F' [|] ' '$1 == "lamboot-reader" { sub(/^v/, "", $2); print $2; exit }' "$PROV")"* ]]
}

@test "the provenance file records the recipe that built the committed binaries" {
    grep -q '^# Build: cargo build --release --locked ' "$PROV"
    grep -q -- '--remap-path-prefix=<checkout>=/src' "$PROV"
}

@test "the provenance file names the version the script pins, for every binary and arch" {
    lbt_dev_only publish
    local bin ref
    for bin in lamboot-capcheck lamboot-reader; do
        ref=$(awk -F'|' -v n="$bin" 'index($1, "\"" n) { print $3; exit }' "$SCRIPT")
        [ -n "$ref" ]
        [ "$(awk -F' [|] ' -v n="$bin" -v r="$ref" '$1 == n && $2 == r' "$PROV" | wc -l)" -eq 2 ]
    done
}

@test "both notices exist, name the statically linked runtime and have no copyleft license" {
    local n
    for n in lamboot-capcheck lamboot-reader; do
        local f="$LBT_REPO/vendor/notices/$n.THIRD_PARTY_NOTICES.md"
        [ -s "$f" ]
        grep -q '^## Statically linked runtime' "$f"
        ! grep -qE 'GNU (Lesser |Affero )?General Public License|Mozilla Public License' "$f"
    done
}
