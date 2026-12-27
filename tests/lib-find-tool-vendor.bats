#!/usr/bin/env bats
# A development tree keeps vendored binaries under vendor/bin/<arch>/.

setup() {
    REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
    TREE="$BATS_TEST_TMPDIR/tree"
    mkdir -p "$TREE/tools" "$TREE/vendor/bin/$(uname -m)"
    printf '#!/bin/bash\nexit 0\n' > "$TREE/vendor/bin/$(uname -m)/lamboot-vendored-demo"
    chmod +x "$TREE/vendor/bin/$(uname -m)/lamboot-vendored-demo"
    printf '#!/bin/bash\nsource "%s/lib/lamboot-toolkit-lib.sh"\n_lamboot_is_root() { return 1; }\nlamboot_find_tool lamboot-vendored-demo\n' "$REPO" > "$TREE/tools/ask"
}

@test "lamboot_find_tool finds a vendored binary for this machine's architecture" {
    run env -u LAMBOOT_TOOLKIT_TOOL_PATH bash "$TREE/tools/ask"
    [ "$status" -eq 0 ]
    [[ "$output" == *"/vendor/bin/$(uname -m)/lamboot-vendored-demo" ]]
}
