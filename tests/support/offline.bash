# The --offline proof (09 X3): every registered subcommand, given --offline
# with a disk that doesn't exist, either fails or, where the registry says it
# has no offline form, exits 6.
#
#   lbt_offline_probe TOOL_PATH   prints SUBCOMMAND<TAB>OFFLINE_CAPABLE<TAB>REQUIRES_ROOT<TAB>EXIT_CODE
#
# Extra arguments a subcommand needs come from support/offline-args.txt.
# The run happens in a scratch directory with HOME and TMPDIR inside it.

lbt_offline_probe() {
    local tool="$1" path="$LBT_REPO/$1" scratch sub oc root args rc
    scratch="$BATS_TEST_TMPDIR/offline"
    mkdir -p "$scratch/home" "$scratch/tmp"
    while IFS=$'\t' read -r sub oc root; do
        [[ -n "$sub" ]] || continue
        # help prints the registry and takes no target, so --offline means
        # nothing to it; a tool may list it as a subcommand all the same.
        [[ "$sub" == help ]] && continue
        args=$(awk -F'\t' -v t="${tool##*/}" -v s="$sub" '$1 == t && $2 == s { print $3 }' "$BATS_TEST_DIRNAME/support/offline-args.txt")
        rc=0
        # shellcheck disable=SC2086  # ARGS is a space-separated word list from the table
        ( cd "$scratch" && HOME="$scratch/home" TMPDIR="$scratch/tmp" XDG_RUNTIME_DIR="$scratch/tmp" \
            LAMBOOT_LIB_DIR="$LBT_REPO/lib" LAMBOOT_BACKUP_ROOT="$scratch/backups" LAMBOOT_LOCK_FILE="$scratch/lock" \
            timeout 10 "$path" "$sub" $args --offline /nonexistent/lbt-disk.img --dry-run >/dev/null 2>&1 </dev/null ) || rc=$?
        printf '%s\t%s\t%s\t%s\n' "$sub" "$oc" "$root" "$rc"
    done < <(LAMBOOT_LIB_DIR="$LBT_REPO/lib" "$path" --dump-registry 2>/dev/null \
        | jq -r '.subcommands[] | [.name, (.offline_capable|tostring), (.requires_root|tostring)] | @tsv')
}
