#!/bin/bash
# shellcheck disable=SC2034 # these variables are read by the tool that sources this file
# lamboot-reader-bridge.sh: GRUB's configuration as lamboot-reader reads it.
#
# lamboot-reader parses grub.cfg, /etc/default/grub and grubenv without running
# them, and answers which entry GRUB would boot and whether its command line
# has drifted from /etc/default/grub. The shell tools used to scrape grub.cfg
# with grep. This bridge finds the three files under a root (the running
# system or an offline target), finds the reader, and runs one of its commands
# with the paths named, so the same call serves diagnose and migrate. Like the
# capcheck bridge, it degrades quietly when the reader isn't there.
#
# Load it through the trusted loader: source_lib_file lamboot-reader-bridge.sh

# An override must be an executable that no other user can replace
# (resolve_helper_binary checks it), and a refused override never falls back to
# PATH. LAMBOOT_DIAGNOSE_READER is the name diagnose gives it.
READER_BIN_OVERRIDE="${READER_BIN_OVERRIDE:-}"

READER_GRUB_CFG=""
READER_DEFAULT_GRUB=""
READER_GRUBENV=""
READER_STDOUT=""
READER_STDERR=""

# reader_available: exit 0 when a usable lamboot-reader exists.
reader_available() {
    declare -F resolve_helper_binary >/dev/null 2>&1 || return 1
    resolve_helper_binary "$READER_BIN_OVERRIDE" lamboot-reader >/dev/null
}

# reader_find_config ROOT: set READER_GRUB_CFG, READER_DEFAULT_GRUB and
# READER_GRUBENV from the files under ROOT (empty for the running system).
# Debian and Ubuntu keep them under /boot/grub, Fedora, RHEL and openSUSE under
# /boot/grub2. The reader searches both itself, but only under /, so the paths
# are named for a target under another root. A directory the user can't search
# (Fedora's /boot/grub2 without root) is chosen, so the reader reports why it
# can't read it instead of the file being called absent. Exit 1 when there is
# no grub.cfg.
reader_find_config() {
    local root="${1:-}" dir
    READER_GRUB_CFG=""; READER_DEFAULT_GRUB=""; READER_GRUBENV=""
    for dir in boot/grub boot/grub2; do
        if [[ -f "$root/$dir/grub.cfg" || ( -d "$root/$dir" && ! -x "$root/$dir" ) ]]; then
            READER_GRUB_CFG="$root/$dir/grub.cfg"
            READER_GRUBENV="$root/$dir/grubenv"
            break
        fi
    done
    [[ -n "$READER_GRUB_CFG" ]] || return 1
    READER_DEFAULT_GRUB="$root/etc/default/grub"
    return 0
}

# reader_run COMMAND: run `lamboot-reader COMMAND --json` on the files found.
# READER_STDOUT and READER_STDERR hold what it printed, and the return status
# is the reader's (0 success, 1 error, 2 drift for compare-cmdline) or 127 when
# there is no reader.
reader_run() {
    local bin rc=0 errfile
    READER_STDOUT=""; READER_STDERR=""
    bin=$(resolve_helper_binary "$READER_BIN_OVERRIDE" lamboot-reader) || return 127
    errfile=$(mktemp "${TMPDIR:-/tmp}/lamboot-reader-err.XXXXXX") || return 1
    READER_STDOUT=$("$bin" --grub-cfg "$READER_GRUB_CFG" --default-grub "$READER_DEFAULT_GRUB" \
        --grubenv "$READER_GRUBENV" "$1" --json 2>"$errfile") || rc=$?
    READER_STDERR=$(head -c 2000 "$errfile" | tr -d '\0')
    rm -f -- "$errfile"
    return "$rc"
}

# reader_blscfg_unread STATUS: exit 0 when the last reader_run refused to answer
# because grub.cfg loads its entries with blscfg. The reader's status and the
# tag it starts the message with are its documented form; the words aren't.
reader_blscfg_unread() {
    [[ "$1" -eq 1 && "$READER_STDERR" == "lamboot-reader: [blscfg-unread] "* ]]
}

# reader_warnings: the warnings the last reader_run printed beside its answer,
# one per line, without the program's prefix.
reader_warnings() {
    local line
    while IFS= read -r line; do
        [[ "$line" == "lamboot-reader: warning: "* ]] && printf '%s\n' "${line#lamboot-reader: warning: }"
    done <<<"$READER_STDERR"
    return 0
}
