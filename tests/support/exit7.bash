# The exit-7 proof: every subcommand a tool's registry marks requires_root
# must refuse a non-root caller with exit 7 before it writes anything.
#
#   lbt_root_refusals TOOL_PATH    prints one line per such subcommand:
#       SUBCOMMAND<TAB>EXIT_CODE<TAB>NEW_FILES
#   NEW_FILES is the number of files that appeared in the scratch directory
#   (the run's cwd, HOME and TMPDIR all live there), 0 when nothing was written.
#   Extra arguments a subcommand needs before its root check come from
#   tests/support/exit7-args.txt (TOOL<TAB>SUBCOMMAND<TAB>ARGS).
#
# The caller must not be root (root is never refused); the check skips then.

lbt_root_refusals() {
    local tool="$1" path="$LBT_REPO/$1" scratch sub args rc before after n
    scratch="$BATS_TEST_TMPDIR/exit7"
    mkdir -p "$scratch/home" "$scratch/tmp"
    while IFS= read -r sub; do
        [[ -n "$sub" ]] || continue
        args=$(awk -F'\t' -v t="${tool##*/}" -v s="$sub" '$1 == t && $2 == s { print $3 }' "$BATS_TEST_DIRNAME/support/exit7-args.txt")
        before=$(find "$scratch" -type f | wc -l)
        rc=0
        # shellcheck disable=SC2086  # ARGS is a space-separated word list from the table
        ( cd "$scratch" && HOME="$scratch/home" TMPDIR="$scratch/tmp" XDG_RUNTIME_DIR="$scratch/tmp" \
            LAMBOOT_LIB_DIR="$LBT_REPO/lib" LAMBOOT_BACKUP_ROOT="$scratch/backups" LAMBOOT_LOCK_FILE="$scratch/lock" \
            timeout 10 "$path" "$sub" $args --dry-run >/dev/null 2>&1 </dev/null ) || rc=$?
        after=$(find "$scratch" -type f | wc -l)
        n=$(( after - before ))
        printf '%s\t%s\t%s\n' "$sub" "$rc" "$n"
    done < <(LAMBOOT_LIB_DIR="$LBT_REPO/lib" "$path" --dump-registry 2>/dev/null | jq -r '.subcommands[] | select(.requires_root) | .name')
}
