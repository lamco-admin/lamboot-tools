# Shared helpers for the library tests (tests/lib-*.bats).
#
# Everything a test writes goes under BATS_TEST_TMPDIR; nothing here touches
# the real system. Stubs are shell scripts placed first on PATH.

LBT_REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
LBT_LIB="$LBT_REPO/lib/lamboot-toolkit-lib.sh"

lbt_load_lib() {
    # shellcheck source=../../lib/lamboot-toolkit-lib.sh
    source "$LBT_LIB"
    LAMBOOT_TOOL_NAME="test-tool"
    LAMBOOT_TOOL_VERSION="0.0.1"
    LAMBOOT_JSON_FINDINGS=""
    LAMBOOT_JSON_ACTIONS=""
    LAMBOOT_JSON_BACKUP_DIR=""
}

# Point every directory the library may create at the per-test scratch area.
lbt_isolate_env() {
    export XDG_RUNTIME_DIR="$BATS_TEST_TMPDIR/xdg"
    export TMPDIR="$BATS_TEST_TMPDIR/tmp"
    export LAMBOOT_LOCK_FILE="$BATS_TEST_TMPDIR/lamboot-tools.lock"
    # A boot entry's own variable is read from efivarfs; never the test machine's.
    export LAMBOOT_EFIVARS_DIR="$BATS_TEST_TMPDIR/efivars"
    mkdir -p "$XDG_RUNTIME_DIR" "$TMPDIR"
    chmod 0700 "$XDG_RUNTIME_DIR"
}

# lbt_stub NAME BODY — create an executable stub on PATH that runs BODY.
lbt_stub() {
    local name="$1" body="$2"
    mkdir -p "$BATS_TEST_TMPDIR/stubs"
    printf '#!/bin/bash\n%s\n' "$body" > "$BATS_TEST_TMPDIR/stubs/$name"
    chmod +x "$BATS_TEST_TMPDIR/stubs/$name"
    case ":$PATH:" in
        *":$BATS_TEST_TMPDIR/stubs:"*) ;;
        *) PATH="$BATS_TEST_TMPDIR/stubs:$PATH" ;;
    esac
}

lbt_require_jq() {
    lbt_need jq
}

bats_require_minimum_version 1.5.0
