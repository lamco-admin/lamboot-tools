#!/bin/sh
# warn-other-copies.sh BINDIR [ROOT] — after an install, name every other copy
# of a tool just installed that PATH could find first.
#
# An install into /usr/local/bin left four tools from an earlier install in
# /usr/local/sbin running: root's PATH searches sbin first, so the new copies
# were never reached. Nothing is removed here; the copies may belong to a
# package, and that is the package manager's to decide.
bindir="$1"
root="${2:-}"
found=0
real_bindir=$(readlink -f -- "${root}${bindir}" 2>/dev/null) || real_bindir="${root}${bindir}"
for tool in "${root}${bindir}"/lamboot-*; do
    [ -f "$tool" ] || continue
    name=$(basename "$tool")
    for d in /usr/local/sbin /usr/local/bin /usr/sbin /usr/bin; do
        other="${root}${d}/${name}"
        [ -f "$other" ] || continue
        real_d=$(readlink -f -- "${root}${d}" 2>/dev/null) || real_d="${root}${d}"
        [ "$real_d" = "$real_bindir" ] && continue
        [ "$(readlink -f -- "$other")" = "$(readlink -f -- "$tool")" ] && continue
        cmp -s "$other" "$tool" && continue
        if [ "$found" -eq 0 ]; then
            echo ""
            echo "WARNING: other copies of these tools are installed and differ from the ones"
            echo "just installed. Whichever directory comes first on PATH is the one that runs:"
            found=1
        fi
        echo "  ${d}/${name}  (just installed: ${bindir}/${name})"
    done
done
[ "$found" -eq 1 ] && echo "Remove the older copies, or the package that owns them."
exit 0
