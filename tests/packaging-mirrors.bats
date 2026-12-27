#!/usr/bin/env bats
# The mirrored files are tracked, and each one is the file in the LamBoot source
# at the commit its checksum file records.
#
# Two kinds of check. The checksum files are checked against the tracked
# copies everywhere. The comparison with the source repository reads it with
# `git show COMMIT:PATH`, so it needs LAMBOOT_DEV_ROOT to name a clone (or a
# bare repository) that has the recorded commit, and skips without one. A
# release sets LBT_REQUIRE_MIRROR_SOURCE=1, which makes that skip a failure.
# Neither writes outside BATS_TEST_TMPDIR, and the source repository is only
# read.

load support/helpers
load support/dev-only

CORE_SUMS="$BATS_TEST_DIRNAME/../MIRROR-CHECKSUMS.txt"
PVE_SUMS="$BATS_TEST_DIRNAME/../pve/MIRROR-CHECKSUMS.txt"

setup() {
    lbt_isolate_env
    DEV="${LAMBOOT_DEV_ROOT:-}"
}

recorded_commit() { awk -F': ' '/^# Source commit:/ { print $2 }' "$1"; }

# Hash of a line "HASH  NAME  (...)": the first field.
sum_of() { awk -v n="$2" '$2 == n { print $1 }' "$1"; }

no_source() {
    [ "${LBT_REQUIRE_MIRROR_SOURCE:-}" != 1 ] || { echo "the mirror source is required: $1" >&2; return 1; }
    skip "$1"
}

need_source_commit() {
    local sums="$1" c
    c=$(recorded_commit "$sums")
    [ -n "$c" ] && [ "$c" != unknown ] || no_source "no source commit recorded in $sums"
    [ -n "$DEV" ] || no_source "set LAMBOOT_DEV_ROOT to a lamboot-dev repository that has commit $c"
    git -C "$DEV" rev-parse --git-dir >/dev/null 2>&1 || no_source "LAMBOOT_DEV_ROOT=$DEV isn't a git repository"
    git -C "$DEV" cat-file -e "$c^{commit}" 2>/dev/null || no_source "commit $c is not in $DEV"
    COMMIT="$c"
}

same_as_source() {
    local sums="$1" src="$2" dest="$3"
    need_source_commit "$sums"
    git -C "$DEV" show "$COMMIT:$src" | cmp -s - "$LBT_REPO/$dest" \
        || { echo "$dest differs from $src at $COMMIT" >&2; return 1; }
}

@test "the core checksum file records a source commit and no path on this machine" {
    [ -n "$(recorded_commit "$CORE_SUMS")" ]
    ! grep -q '/home/' "$CORE_SUMS"
}

@test "the pve checksum file records a source commit and no path on this machine" {
    [ -n "$(recorded_commit "$PVE_SUMS")" ]
    ! grep -q '/home/' "$PVE_SUMS"
}

@test "every mirrored file in the core checksum file hashes to its entry" {
    lbt_unless_repacked tools/lamboot-inspect
    [ "$(sum_of "$CORE_SUMS" lamboot-inspect)" = "$(sha256sum "$LBT_REPO/tools/lamboot-inspect" | cut -d' ' -f1)" ]
    [ "$(sum_of "$CORE_SUMS" lamboot-inspect-alternative)" = "$(sha256sum "$LBT_REPO/tools/lamboot-inspect-alternative" | cut -d' ' -f1)" ]
    [ "$(sum_of "$CORE_SUMS" lib/esp-deploy.sh)" = "$(sha256sum "$LBT_REPO/lib/esp-deploy.sh" | cut -d' ' -f1)" ]
}

@test "the lamboot_inspect package matches its tree hash" {
    lbt_unless_repacked tools/lamboot-inspect
    local tree
    tree=$(cd "$LBT_REPO/tools/lamboot_inspect" && find . -name __pycache__ -prune -o -type f -print0 | LC_ALL=C sort -z | xargs -0 sha256sum | sha256sum | cut -d' ' -f1)
    [ "$(sum_of "$CORE_SUMS" lamboot_inspect/)" = "$tree" ]
}

@test "the lamboot-inspect man page matches its entry once the date is blanked" {
    lbt_unless_repacked tools/lamboot-inspect
    local sha
    sha=$(grep -v '^\.\\" Source:' "$LBT_REPO/man/lamboot-inspect.1" \
        | sed -E 's/^(\.TH "[^"]*" "[^"]*") "[0-9-]+"/\1 "-"/' | sha256sum | cut -d' ' -f1)
    [ "$(sum_of "$CORE_SUMS" man/lamboot-inspect.1)" = "$sha" ]
}

@test "the lamboot-inspect man page is what the registry generates now" {
    lbt_unless_repacked tools/lamboot-inspect
    SOURCE_DATE_EPOCH=0 "$LBT_REPO/scripts/registry-to-man" "$LBT_REPO/tools/lamboot-inspect" "$BATS_TEST_TMPDIR/man" >/dev/null
    diff <(sed -E 's/^(\.TH "[^"]*" "[^"]*") "[0-9-]+"/\1 "-"/' "$BATS_TEST_TMPDIR/man/lamboot-inspect.1") \
         <(sed -E 's/^(\.TH "[^"]*" "[^"]*") "[0-9-]+"/\1 "-"/' "$LBT_REPO/man/lamboot-inspect.1")
}

@test "every mirrored file in the pve checksum file hashes to its entry" {
    local name f
    for name in tools/lamboot-pve-monitor tools/lamboot-pve-ovmf-vars share/lamboot-hookscript.pl \
                systemd/lamboot-monitor.service systemd/lamboot-monitor.timer systemd/lamboot-pve-monitor.service; do
        f="$LBT_REPO/pve/$name"
        [ -f "$f" ] || { echo "missing: pve/$name" >&2; false; }
        [ "$(sum_of "$PVE_SUMS" "$name")" = "$(sha256sum "$f" | cut -d' ' -f1)" ] \
            || { echo "pve/$name does not match its checksum entry" >&2; false; }
    done
}

@test "the mirrored files are tracked by git, not ignored" {
    local f
    for f in tools/lamboot-inspect tools/lamboot-inspect-alternative tools/lamboot_inspect/cli.py \
             man/lamboot-inspect.1 lib/esp-deploy.sh pve/tools/lamboot-pve-monitor \
             pve/tools/lamboot-pve-ovmf-vars pve/share/lamboot-hookscript.pl \
             pve/systemd/lamboot-monitor.service pve/systemd/lamboot-monitor.timer pve/systemd/lamboot-pve-monitor.service; do
        run git -C "$LBT_REPO" check-ignore -q "$f"
        [ "$status" -ne 0 ] || { echo "ignored: $f" >&2; false; }
    done
}

@test "the core mirror equals its source at the recorded commit" {
    same_as_source "$CORE_SUMS" tools/lamboot-inspect tools/lamboot-inspect
    same_as_source "$CORE_SUMS" tools/lamboot-inspect-alternative tools/lamboot-inspect-alternative
    same_as_source "$CORE_SUMS" lib/esp-deploy.sh lib/esp-deploy.sh
}

@test "lamboot_inspect/ equals its source tree at the recorded commit" {
    need_source_commit "$CORE_SUMS"
    local f rel
    while IFS= read -r rel; do
        git -C "$DEV" show "$COMMIT:tools/lamboot_inspect/$rel" | cmp -s - "$LBT_REPO/tools/lamboot_inspect/$rel" \
            || { echo "differs: lamboot_inspect/$rel" >&2; false; }
    done < <(git -C "$DEV" ls-tree -r --name-only "$COMMIT" -- tools/lamboot_inspect | sed 's|^tools/lamboot_inspect/||')
    [ "$(git -C "$DEV" ls-tree -r --name-only "$COMMIT" -- tools/lamboot_inspect | wc -l)" = \
      "$(cd "$LBT_REPO/tools/lamboot_inspect" && find . -name __pycache__ -prune -o -type f -print | wc -l)" ]
}

@test "the pve mirror equals its source at the recorded commit" {
    same_as_source "$PVE_SUMS" tools/lamboot-monitor.py pve/tools/lamboot-pve-monitor
    same_as_source "$PVE_SUMS" tools/build-ovmf-vars.sh pve/tools/lamboot-pve-ovmf-vars
    same_as_source "$PVE_SUMS" tools/lamboot-hookscript.pl pve/share/lamboot-hookscript.pl
    same_as_source "$PVE_SUMS" dist/systemd/lamboot-monitor.service pve/systemd/lamboot-monitor.service
    same_as_source "$PVE_SUMS" dist/systemd/lamboot-monitor.timer pve/systemd/lamboot-monitor.timer
    same_as_source "$PVE_SUMS" dist/systemd/lamboot-pve-monitor.service pve/systemd/lamboot-pve-monitor.service
}

@test "the mirror scripts read the source repository and write only inside the tool tree" {
    lbt_dev_only publish
    local src="$BATS_TEST_TMPDIR/source" tree="$BATS_TEST_TMPDIR/tree" before after
    mkdir -p "$src/tools" "$src/lib" "$src/dist/systemd" "$tree"
    cp "$LBT_REPO/tools/lamboot-inspect" "$LBT_REPO/tools/lamboot-inspect-alternative" "$src/tools/"
    cp -r "$LBT_REPO/tools/lamboot_inspect" "$src/tools/"
    cp "$LBT_REPO/lib/esp-deploy.sh" "$src/lib/"
    cp "$LBT_REPO/pve/tools/lamboot-pve-monitor" "$src/tools/lamboot-monitor.py"
    cp "$LBT_REPO/pve/tools/lamboot-pve-ovmf-vars" "$src/tools/build-ovmf-vars.sh"
    cp "$LBT_REPO/pve/share/lamboot-hookscript.pl" "$src/tools/"
    cp "$LBT_REPO"/pve/systemd/* "$src/dist/systemd/"
    git -C "$src" init -q
    git -C "$src" add -A
    git -C "$src" -c user.name=t -c user.email=t@example.invalid commit -q -m source
    cp -r "$LBT_REPO"/{publish,scripts,lib,tools,man,pve,packaging,systemd,Makefile} "$tree/"
    before=$(cd "$src" && find . -path ./.git -prune -o -type f -print0 | sort -z | xargs -0 sha256sum | sha256sum)
    chmod -R a-w "$src"
    LAMBOOT_DEV_ROOT="$src" run "$tree/publish/mirror-from-lamboot-dev.sh"
    [ "$status" -eq 0 ]
    LAMBOOT_DEV_ROOT="$src" run "$tree/publish/mirror-pve-from-lamboot-dev.sh"
    [ "$status" -eq 0 ]
    after=$(cd "$src" && find . -path ./.git -prune -o -type f -print0 | sort -z | xargs -0 sha256sum | sha256sum)
    chmod -R u+w "$src"
    [ "$before" = "$after" ]
    local head
    head=$(git -C "$src" rev-parse HEAD)
    [ "$(recorded_commit "$tree/MIRROR-CHECKSUMS.txt")" = "$head" ]
    [ "$(recorded_commit "$tree/pve/MIRROR-CHECKSUMS.txt")" = "$head" ]
    LAMBOOT_DEV_ROOT="$src" run "$tree/publish/mirror-from-lamboot-dev.sh" --check
    [ "$status" -eq 0 ]
}

@test "the two mirrored pve tools' man pages are what their registries generate now" {
    local t
    for t in lamboot-pve-monitor lamboot-pve-ovmf-vars; do
        [ -f "$LBT_REPO/man/$t.1" ]
        SOURCE_DATE_EPOCH=0 "$LBT_REPO/scripts/registry-to-man" "$LBT_REPO/pve/tools/$t" "$BATS_TEST_TMPDIR/man" >/dev/null
        diff <(sed -E 's/^(\.TH "[^"]*" "[^"]*") "[0-9-]+"/\1 "-"/' "$BATS_TEST_TMPDIR/man/$t.1") \
             <(sed -E 's/^(\.TH "[^"]*" "[^"]*") "[0-9-]+"/\1 "-"/' "$LBT_REPO/man/$t.1")
    done
}
