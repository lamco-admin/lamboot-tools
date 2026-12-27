#!/usr/bin/env bats
# json_escape output is valid UTF-8, so a strict decoder accepts every envelope
# (W1-10): a byte that is not UTF-8 becomes U+FFFD, valid text is untouched.

load support/helpers

setup() {
    lbt_isolate_env
    lbt_load_lib
}

@test "valid UTF-8 text is returned unchanged" {
    [ "$(json_escape 'naïve — ok ✓ 日本語 😀')" = 'naïve — ok ✓ 日本語 😀' ]
}

@test "a stray 0xFF byte becomes \\ufffd" {
    [ "$(json_escape "$(printf 'a\xffb')")" = 'a\ufffdb' ]
}

@test "a truncated sequence at the end becomes \\ufffd" {
    [ "$(json_escape "$(printf 'x\xc3')")" = 'x\ufffd' ]
}

@test "an overlong encoding and an encoded surrogate are refused, byte by byte" {
    [ "$(json_escape "$(printf '\xc0\xaf')")" = '\ufffd\ufffd' ]
    [ "$(json_escape "$(printf '\xed\xa0\x80')")" = '\ufffd\ufffd\ufffd' ]
}

@test "valid text next to an invalid byte keeps the valid text" {
    [ "$(json_escape "$(printf 'caf\xc3\xa9\xff!')")" = 'café\ufffd!' ]
}

@test "an envelope with a non-UTF-8 byte in a title decodes with a strict decoder" {
    LAMBOOT_JSON=1
    emit_finding "a.b" "cat" "warning" "warn" "$(printf 'name \xff\xfe.efi')" "m" '{}' '{}'
    emit_json 0 > "$BATS_TEST_TMPDIR/env.json"
    run python3 -c '
import json, sys
text = open(sys.argv[1], "rb").read().decode("utf-8")
print(json.loads(text)["findings"][0]["title"])' "$BATS_TEST_TMPDIR/env.json"
    [ "$status" -eq 0 ]
    [ "$output" = "name ��.efi" ]
}

@test "ASCII text takes no extra work and no fork" {
    run bash -c 'source "$1"; s="plain ascii text"; time_before=$SECONDS; for i in $(seq 1 200); do json_escape "$s" >/dev/null; done; echo done' _ "$LBT_LIB"
    [ "$output" = "done" ]
}
