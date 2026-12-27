#!/bin/bash
# lamboot-esp-snapshot.sh: save, verify and restore the contents of an ESP
#
# One engine for every tool that wants a restore point of the EFI System
# Partition before it changes it (lamboot-backup save --include-esp,
# lamboot-repair, lamboot-esp, lamboot-migrate). Load it through the trusted
# loader, after the toolkit library:
#
#     source_lib_file lamboot-esp-snapshot.sh
#
# A snapshot is a directory DEST (0700) holding
#
#     esp-manifest.tsv    one row per directory and file: type, mode, size,
#                         SHA-256, path (tab separated, paths relative to the ESP)
#     esp-tree.tar.gz     the tree (esp-tree.tar.gz.age or .gpg when encrypted)
#     esp-image.img.gz    the raw partition, only when esp_snapshot_image_save ran
#     esp-snapshot.json   what it is: creation time, counts, encryption, image
#     SHA256SUMS          every other file above
#
# Return codes, the same for every function: 0 done, 1 failed (an error, the
# reason on stderr), 2 a checksum doesn't match (verify), 3 esp_snapshot_restore
# failed after it had written its first file (ESP_SNAPSHOT_RESTORED says how far
# it got), 4 refused for safety before anything was written, 7 a needed program
# is missing.
#
# Results are left in globals, because a function that prints its answer can't
# be called in a command substitution and still set them:
#     ESP_SNAPSHOT_FILES        number of regular files in the snapshot
#     ESP_SNAPSHOT_BYTES        their total size
#     ESP_SNAPSHOT_RESTORED     array: paths written by esp_snapshot_restore
#     ESP_SNAPSHOT_UNCHANGED    number of files that already matched
#     ESP_SNAPSHOT_EXTRA        array: paths on the ESP that the snapshot doesn't
#                               have (left alone, unless --prune)
#
# Needs lamboot-toolkit-lib.sh to be loaded.

ESP_SNAPSHOT_FILES=0
ESP_SNAPSHOT_BYTES=0
ESP_SNAPSHOT_RESTORED=()
ESP_SNAPSHOT_UNCHANGED=0
ESP_SNAPSHOT_EXTRA=()

readonly _ESP_MANIFEST_HEADER="# lamboot-esp-snapshot 1"

# ── Programs this engine and lamboot-backup run ──────────────────────────
#
# The sbin directories are on PATH once the toolkit library has loaded
# (ensure_admin_path), so a program in /usr/sbin is found. One that is really
# missing is named with the package that provides it, for the host's family.
# lamboot_nvram/programs.py carries the same table; a test compares the two.

ESP_SNAPSHOT_OS_RELEASE="${ESP_SNAPSHOT_OS_RELEASE:-/etc/os-release}"

# _esp_snap_family: apt, dnf, zypper or pacman for this host; exit 1 when it
# isn't one of them.
_esp_snap_family() {
    local line w
    [[ -r "$ESP_SNAPSHOT_OS_RELEASE" ]] || return 1
    while IFS= read -r line; do
        case "$line" in ID=*|ID_LIKE=*) ;; *) continue ;; esac
        line="${line#*=}"; line="${line//\"/}"
        for w in ${line,,}; do
            case "$w" in
                debian|ubuntu|linuxmint|raspbian|pop|kali) printf 'apt'; return 0 ;;
                fedora|rhel|centos|rocky|almalinux|ol|amzn) printf 'dnf'; return 0 ;;
                opensuse*|sles|sled|suse) printf 'zypper'; return 0 ;;
                arch|manjaro|endeavouros|cachyos) printf 'pacman'; return 0 ;;
            esac
        done
    done < "$ESP_SNAPSHOT_OS_RELEASE"
    return 1
}

# _esp_snap_package PROGRAM FAMILY: the package that provides PROGRAM; exit 1
# when the table has no row for it.
_esp_snap_package() {
    case "$1:$2" in
        efibootmgr:*|mokutil:*|age:*) printf '%s' "$1" ;;
        lsblk:*|findmnt:*|blkid:*|unshare:*|blockdev:*) printf 'util-linux' ;;
        fsck.fat:*) printf 'dosfstools' ;;
        mount:apt) printf 'mount' ;;
        mount:*) printf 'util-linux' ;;
        find:*) printf 'findutils' ;;
        tar:*|gzip:*) printf '%s' "$1" ;;
        sha256sum:*|dd:*) printf 'coreutils' ;;
        virt-fw-vars:pacman) printf 'python-virt-firmware' ;;
        virt-fw-vars:*) printf 'python3-virt-firmware' ;;
        sgdisk:apt|sgdisk:dnf) printf 'gdisk' ;;
        sgdisk:*) printf 'gptfdisk' ;;
        gpg:apt) printf 'gpg' ;;
        gpg:dnf) printf 'gnupg2' ;;
        gpg:zypper) printf 'gpg2' ;;
        gpg:pacman) printf 'gnupg' ;;
        *) return 1 ;;
    esac
}

# esp_snapshot_install_hint PROGRAM: how to get PROGRAM, in the host family's
# command, or one command per family when the host isn't a known one.
esp_snapshot_install_hint() {
    local prog="$1" fam pkg out="" f name cmd
    if fam=$(_esp_snap_family) && pkg=$(_esp_snap_package "$prog" "$fam"); then
        case "$fam" in
            apt) cmd="sudo apt install $pkg" ;; dnf) cmd="sudo dnf install $pkg" ;;
            zypper) cmd="sudo zypper install $pkg" ;; pacman) cmd="sudo pacman -S $pkg" ;;
        esac
        printf 'install it with: %s' "$cmd"
        return 0
    fi
    for f in apt dnf zypper pacman; do
        pkg=$(_esp_snap_package "$prog" "$f") || { printf 'install the package that provides %s' "$prog"; return 0; }
        case "$f" in
            apt) cmd="sudo apt install $pkg"; name="Debian and Ubuntu" ;;
            dnf) cmd="sudo dnf install $pkg"; name="Fedora and RHEL" ;;
            zypper) cmd="sudo zypper install $pkg"; name="openSUSE" ;;
            pacman) cmd="sudo pacman -S $pkg"; name="Arch" ;;
        esac
        out+="${out:+; }$cmd ($name)"
    done
    printf 'install it with one of: %s' "$out"
}

# esp_snapshot_missing_text PROGRAM [WHY]: the sentence for a missing program.
esp_snapshot_missing_text() {
    printf "%s isn't installed%s; %s" "$1" "${2:+ ($2)}" "$(esp_snapshot_install_hint "$1")"
}

# esp_snapshot_need PROGRAM WHY: 0 when PROGRAM is found, else warn and 7.
esp_snapshot_need() {
    command -v "$1" >/dev/null 2>&1 && return 0
    warn "$(esp_snapshot_missing_text "$1" "${2:-}")"
    return 7
}

# _esp_snap_safe_relpath PATH: 0 for a relative path with no empty, "." or ".."
# component and no tab or newline, which is all a manifest may hold.
_esp_snap_safe_relpath() {
    local p="$1" part
    [[ -n "$p" && "$p" != /* && "$p" != *$'\t'* && "$p" != *$'\n'* ]] || return 1
    local IFS=/
    for part in $p; do
        [[ -n "$part" && "$part" != . && "$part" != .. ]] || return 1
    done
    return 0
}

# _esp_snap_manifest_read DEST: load the manifest rows into the arrays
# _ESP_T _ESP_M _ESP_S _ESP_H _ESP_P (type, mode, size, sha256, path). 1 when
# the manifest is missing or malformed.
_ESP_T=() _ESP_M=() _ESP_S=() _ESP_H=() _ESP_P=()
_esp_snap_manifest_read() {
    local dest="$1" f="$1/esp-manifest.tsv" line t m s h p first=1
    _ESP_T=() _ESP_M=() _ESP_S=() _ESP_H=() _ESP_P=()
    [[ -f "$f" && ! -L "$f" ]] || { warn "the snapshot has no esp-manifest.tsv: $(terminal_safe "$dest")"; return 1; }
    while IFS= read -r line || [[ -n "$line" ]]; do
        if (( first )); then
            [[ "$line" == "$_ESP_MANIFEST_HEADER" ]] || { warn "esp-manifest.tsv has an unknown header"; return 1; }
            first=0; continue
        fi
        IFS=$'\t' read -r t m s h p <<< "$line"
        [[ "$t" == F || "$t" == D ]] || { warn "esp-manifest.tsv has a bad row type"; return 1; }
        [[ "$m" =~ ^[0-7]{3,4}$ && "$s" =~ ^[0-9]+$ ]] || { warn "esp-manifest.tsv has a bad mode or size"; return 1; }
        if [[ "$t" == F ]]; then [[ "$h" =~ ^[0-9a-f]{64}$ ]] || { warn "esp-manifest.tsv has a bad checksum"; return 1; }; fi
        _esp_snap_safe_relpath "$p" || { warn "esp-manifest.tsv has an unsafe path"; return 1; }
        _ESP_T+=("$t"); _ESP_M+=("$m"); _ESP_S+=("$s"); _ESP_H+=("$h"); _ESP_P+=("$p")
    done < "$f"
    (( first == 0 )) || { warn "esp-manifest.tsv is empty"; return 1; }
    return 0
}

# _esp_snap_tar_ok TARFILE: 0 when the archive holds only regular files and
# directories with safe relative names, so extracting it can't write anywhere
# else or create a link.
_esp_snap_tar_ok() {
    local listing line name
    listing=$(tar -tvzf "$1" 2>/dev/null) || { warn "the archive can't be read"; return 1; }
    while IFS= read -r line; do
        [[ -n "$line" ]] || continue
        case "${line:0:1}" in -|d) ;; *) warn "the archive holds a member that isn't a file or directory"; return 1 ;; esac
        name="${line#*[0-9]:[0-9][0-9] }"
        name="${name%/}"
        _esp_snap_safe_relpath "$name" || { warn "the archive holds an unsafe name"; return 1; }
    done <<< "$listing"
    return 0
}

# _esp_snap_compare_tree DIR: 0 when the files under DIR are exactly the
# manifest (type, size, mode, SHA-256 and nothing else). Reads the arrays from
# _esp_snap_manifest_read. Reports the first few differences.
_esp_snap_compare_tree() {
    local root="$1" i p want got st bad=0 listed
    ESP_SNAPSHOT_FILES=0; ESP_SNAPSHOT_BYTES=0
    for i in "${!_ESP_P[@]}"; do
        p="${_ESP_P[$i]}"
        if [[ "${_ESP_T[$i]}" == D ]]; then
            [[ -d "$root/$p" && ! -L "$root/$p" ]] || { warn "missing directory: $(terminal_safe "$p")"; bad=1; }
            continue
        fi
        if [[ ! -f "$root/$p" || -L "$root/$p" ]]; then warn "missing file: $(terminal_safe "$p")"; bad=1; continue; fi
        st=$(stat -c '%s %a' -- "$root/$p" 2>/dev/null) || { bad=1; continue; }
        if [[ "${st% *}" != "${_ESP_S[$i]}" ]]; then warn "size differs: $(terminal_safe "$p")"; bad=1; continue; fi
        got=$(sha256sum -- "$root/$p" 2>/dev/null) || { bad=1; continue; }
        want="${_ESP_H[$i]}"
        if [[ "${got%% *}" != "$want" ]]; then warn "content differs: $(terminal_safe "$p")"; bad=1; continue; fi
        ESP_SNAPSHOT_FILES=$((ESP_SNAPSHOT_FILES + 1))
        ESP_SNAPSHOT_BYTES=$((ESP_SNAPSHOT_BYTES + ${_ESP_S[$i]}))
    done
    listed=$'\n'"$(printf '%s\n' "${_ESP_P[@]}")"$'\n'
    while IFS= read -r -d '' p; do
        [[ "$listed" == *$'\n'"$p"$'\n'* ]] || { warn "not in the manifest: $(terminal_safe "$p")"; bad=1; }
    done < <(cd "$root" && find . -mindepth 1 -printf '%P\0' 2>/dev/null)
    return "$bad"
}

# _esp_snap_compare_archive TARFILE: the same answer as _esp_snap_compare_tree
# gives for the unpacked archive, without unpacking it: every file is read off
# the stream and checksummed, so an ESP of any size needs no room anywhere.
_esp_snap_compare_archive() {
    local archive="$1" i p q names sums bad=0 size sum
    local -A got=() sizes=() dirs=() listed=()
    ESP_SNAPSHOT_FILES=0; ESP_SNAPSHOT_BYTES=0
    names=$(tar --list --gzip --quoting-style=literal --file "$archive" 2>/dev/null) || { warn "the archive can't be read"; return 1; }
    # shellcheck disable=SC2016  # expanded by the shell tar starts for each file
    sums=$(tar --extract --gzip --file "$archive" \
        --to-command='s=$(sha256sum) && printf "%s\t%s\t%s\n" "${s%% *}" "$TAR_SIZE" "$TAR_FILENAME"' 2>/dev/null) \
        || { warn "the archive can't be read to its end"; return 1; }
    while IFS=$'\t' read -r sum size p; do
        [[ -n "$p" ]] || continue
        got["$p"]="$sum"; sizes["$p"]="$size"
    done <<< "$sums"
    while IFS= read -r p; do
        [[ -n "$p" ]] || continue
        if [[ "$p" == */ ]]; then p="${p%/}"; dirs["$p"]=1; fi
        q="$p"
        while [[ "$q" == */* ]]; do q="${q%/*}"; dirs["$q"]=1; done
    done <<< "$names"
    for i in "${!_ESP_P[@]}"; do
        p="${_ESP_P[$i]}"; listed["$p"]=1
        if [[ "${_ESP_T[$i]}" == D ]]; then
            [[ -n "${dirs[$p]+x}" ]] || { warn "missing directory: $(terminal_safe "$p")"; bad=1; }
            continue
        fi
        if [[ -z "${got[$p]+x}" ]]; then warn "missing file: $(terminal_safe "$p")"; bad=1; continue; fi
        if [[ "${sizes[$p]}" != "${_ESP_S[$i]}" ]]; then warn "size differs: $(terminal_safe "$p")"; bad=1; continue; fi
        if [[ "${got[$p]}" != "${_ESP_H[$i]}" ]]; then warn "content differs: $(terminal_safe "$p")"; bad=1; continue; fi
        ESP_SNAPSHOT_FILES=$((ESP_SNAPSHOT_FILES + 1))
        ESP_SNAPSHOT_BYTES=$((ESP_SNAPSHOT_BYTES + ${_ESP_S[$i]}))
    done
    for p in "${!got[@]}" "${!dirs[@]}"; do
        [[ -n "${listed[$p]+x}" ]] || { warn "not in the manifest: $(terminal_safe "$p")"; bad=1; }
    done
    return "$bad"
}

# _esp_snap_free DIR: the bytes free where DIR is, or nothing when df can't say.
_esp_snap_free() { df -P -B1 -- "$1" 2>/dev/null | awk 'NR == 2 && $4 ~ /^[0-9]+$/ { print $4 }'; }

_esp_snap_mib() { printf '%d MiB' $((($1 + 1048575) / 1048576)); }

# A restore unpacks beside the snapshot, on the disk that already holds it, and
# never in /run or /tmp: those are memory and often smaller than an ESP that
# holds kernels. Read-only media fall back to /var/tmp.
_ESP_STAGE=""
_esp_snap_stage_dir() {
    local dest="$1" need="$2" base free made short=""
    for base in "$dest" "${TMPDIR:-/var/tmp}"; do
        free=$(_esp_snap_free "$base")
        if [[ -n "$free" ]] && (( free < need )); then
            short+="${short:+, }$(terminal_safe "$base") has $(_esp_snap_mib "$free") free"
            continue
        fi
        made=$(mktemp -d -- "$base/.lamboot-restore.$_LAMBOOT_MKTEMP_SUFFIX" 2>/dev/null) || continue
        _ESP_STAGE="$made"
        lamboot_on_exit _esp_snap_stage_drop
        return 0
    done
    warn "there is no room to unpack the snapshot: it needs $(_esp_snap_mib "$need")${short:+ and $short}; nothing was written"
    return 1
}

_esp_snap_stage_drop() {
    [[ -z "$_ESP_STAGE" ]] || rm -rf --one-file-system -- "$_ESP_STAGE"
    _ESP_STAGE=""
}

# esp_snapshot_save ESP_MOUNT DEST [--encrypt-to RECIPIENT]: save the tree of
# ESP_MOUNT into the new directory DEST (it must not exist or be empty). Every
# file's path, size, mode and SHA-256 go in the manifest, the tree in a tar.gz,
# and the archive is read back and compared with the manifest before the
# function returns 0; DEST is removed on any failure. --encrypt-to (age or gpg,
# see _esp_snap_encrypt) replaces the archive by an encrypted copy after that
# check and never leaves the plain one. Returns 4 when an ESP entry is not a
# regular file or directory.
esp_snapshot_save() {
    local esp="${1:-}" dest="${2:-}" recipient="" created=0
    shift 2 2>/dev/null || { warn "esp_snapshot_save needs ESP_MOUNT and DEST"; return 1; }
    while (( $# )); do
        case "$1" in
            --encrypt-to) [[ $# -ge 2 && -n "$2" ]] || { warn "--encrypt-to needs a recipient"; return 1; }; recipient="$2"; shift 2 ;;
            *) warn "esp_snapshot_save: unknown argument $1"; return 1 ;;
        esac
    done
    [[ -d "$esp" && ! -L "$esp" ]] || { warn "not a directory: $(terminal_safe "$esp")"; return 1; }
    [[ "$(realpath -e -- "$esp")" != / ]] || { warn "refusing to snapshot /"; return 4; }
    [[ -n "$dest" ]] || { warn "esp_snapshot_save needs a DEST"; return 1; }
    if [[ -e "$dest" ]]; then
        [[ -d "$dest" && ! -L "$dest" && -z "$(ls -A -- "$dest" 2>/dev/null)" ]] || { warn "$(terminal_safe "$dest") exists and isn't an empty directory"; return 4; }
    else
        ( umask 077; mkdir -p -- "$dest" ) || { warn "can't create $(terminal_safe "$dest")"; return 1; }
        created=1
    fi
    chmod 0700 -- "$dest" 2>/dev/null || true
    [[ -z "$recipient" ]] || _esp_snap_encrypt_check "$recipient" || { local rc=$?; (( created )) && rmdir -- "$dest" 2>/dev/null; return "$rc"; }

    local rc=0
    _esp_snap_save_into "$esp" "$dest" "$recipient" || rc=$?
    if (( rc != 0 )); then
        rm -rf --one-file-system -- "$dest/esp-manifest.tsv" "$dest/esp-tree.tar.gz" "$dest/esp-tree.tar.gz.age" "$dest/esp-tree.tar.gz.gpg" \
            "$dest/esp-snapshot.json" "$dest/SHA256SUMS" "$dest/.list0"
        (( created )) && rmdir -- "$dest" 2>/dev/null
        return "$rc"
    fi
    return 0
}

_esp_snap_save_into() {
    local esp="$1" dest="$2" recipient="$3" ftype fmode fsize p sum rec rows="" nfiles=0 nbytes=0 enc="none" archive free
    : > "$dest/.list0"
    while IFS= read -r -d '' rec; do
        ftype="${rec%% *}"; rec="${rec#* }"; fmode="${rec%% *}"; rec="${rec#* }"; fsize="${rec%% *}"; p="${rec#* }"
        _esp_snap_safe_relpath "$p" || { warn "can't snapshot the name $(terminal_safe "$p") (tab, newline or odd path)"; return 4; }
        case "$ftype" in
            d) rows+="D"$'\t'"$fmode"$'\t'"0"$'\t'"-"$'\t'"$p"$'\n' ;;
            f)
                sum=$(sha256sum -- "$esp/$p" 2>/dev/null) || { warn "can't read $(terminal_safe "$p")"; return 1; }
                rows+="F"$'\t'"$fmode"$'\t'"$fsize"$'\t'"${sum%% *}"$'\t'"$p"$'\n'
                nfiles=$((nfiles + 1)); nbytes=$((nbytes + fsize)) ;;
            *) warn "$(terminal_safe "$p") is not a regular file or directory; an ESP holds nothing else, so something is wrong"; return 4 ;;
        esac
        printf '%s\0' "$p" >> "$dest/.list0"
    done < <(cd "$esp" && find . -mindepth 1 -printf '%y %m %s %P\0' 2>/dev/null | LC_ALL=C sort -z)
    { printf '%s\n' "$_ESP_MANIFEST_HEADER"; printf '%s' "$rows"; } > "$dest/esp-manifest.tsv" || return 1
    archive="$dest/esp-tree.tar.gz"
    if ! tar --create --gzip --file "$archive" --directory "$esp" --numeric-owner --no-recursion --null --files-from="$dest/.list0" 2>/dev/null; then
        free=$(_esp_snap_free "$dest")
        if [[ -n "$free" ]] && (( free < nbytes )); then
            warn "there is no room for the copy of the ESP: it holds $(_esp_snap_mib "$nbytes") and $(terminal_safe "$dest") has $(_esp_snap_mib "$free") free"
        else
            warn "tar couldn't read the ESP (it changed while it was read, or a file is unreadable)"
        fi
        return 1
    fi
    rm -f -- "$dest/.list0"
    chmod 0600 -- "$archive" "$dest/esp-manifest.tsv"
    # The archive is read back and compared with the manifest, here and not
    # later: a snapshot that was never read isn't a backup.
    esp_snapshot_verify "$dest" || { warn "the snapshot just written does not verify; nothing was kept"; return 1; }
    if [[ -n "$recipient" ]]; then
        _esp_snap_encrypt "$recipient" "$archive" "$archive" || return $?
        enc="$_ESP_ENC_KIND"
        archive="$_ESP_ENC_OUT"
    fi
    printf '{"format":1,"created":"%s","esp_mount":"%s","files":%d,"bytes":%d,"archive":"%s","encrypted":"%s","image":false}\n' \
        "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$(json_escape "$esp")" "$nfiles" "$nbytes" "$(json_escape "${archive##*/}")" "$enc" > "$dest/esp-snapshot.json" || return 1
    chmod 0600 -- "$dest/esp-snapshot.json"
    ( cd "$dest" && sha256sum -- esp-manifest.tsv "${archive##*/}" esp-snapshot.json > SHA256SUMS ) || { warn "can't write SHA256SUMS"; return 1; }
    chmod 0600 -- "$dest/SHA256SUMS"
    ESP_SNAPSHOT_FILES="$nfiles"; ESP_SNAPSHOT_BYTES="$nbytes"
    return 0
}

# esp_snapshot_verify DEST: check the snapshot in DEST is intact. Every file in
# SHA256SUMS must match; an unencrypted archive is also read back and compared
# with the manifest, file by file. An encrypted snapshot is checked by its
# checksums only (the content is compared when it is decrypted for a restore).
# Returns 0, 1 (not a snapshot, or unreadable) or 2 (something doesn't match).
esp_snapshot_verify() {
    local dest="${1:-}" rc=0 archive
    [[ -d "$dest" && ! -L "$dest" ]] || { warn "not a snapshot directory: $(terminal_safe "$dest")"; return 1; }
    [[ -f "$dest/SHA256SUMS" && -f "$dest/esp-manifest.tsv" ]] || [[ -f "$dest/esp-manifest.tsv" && -f "$dest/esp-tree.tar.gz" ]] \
        || { warn "$(terminal_safe "$dest") is not an ESP snapshot"; return 1; }
    if [[ -f "$dest/SHA256SUMS" ]]; then
        ( cd "$dest" && sha256sum --check --strict --quiet SHA256SUMS >/dev/null 2>&1 ) \
            || { warn "a file of the snapshot doesn't match SHA256SUMS: $(terminal_safe "$dest")"; return 2; }
    fi
    _esp_snap_manifest_read "$dest" || return 1
    archive="$dest/esp-tree.tar.gz"
    if [[ ! -f "$archive" ]]; then
        [[ -f "$archive.age" || -f "$archive.gpg" ]] && return 0
        warn "the snapshot has no archive"; return 1
    fi
    _esp_snap_tar_ok "$archive" || return 1
    _esp_snap_compare_archive "$archive" || { rc=$?; (( rc == 1 )) && rc=2; }
    return "$rc"
}

# esp_snapshot_restore DEST ESP_MOUNT [--prune] [--dry-run] [--leave-present=PATH]...: put the snapshot's files back
# on ESP_MOUNT. It refuses (returning 1, nothing written) unless
# esp_snapshot_verify passes, and refuses (4) when a path on the ESP has the
# wrong type for the snapshot (a file where a directory belongs). Each file is
# copied beside its target and renamed over it, so a file is never half
# written; files that already match are left alone. The result is read back
# against the manifest. Files on the ESP that the snapshot doesn't have stay,
# and are listed in ESP_SNAPSHOT_EXTRA; --prune removes them. A file named by
# --leave-present is written only when it is missing. ESP_SNAPSHOT_RESTORED
# lists the paths written, ESP_SNAPSHOT_UNCHANGED counts the rest. With
# --dry-run it checks everything, writes nothing and fills the same results with
# what a real run would do (the plan a tool shows before it asks). An
# encrypted snapshot needs ESP_SNAPSHOT_IDENTITY (an age identity file) or a
# gpg that can decrypt it.
esp_snapshot_restore() {
    local rc=0
    _esp_snap_restore_from "$@" || rc=$?
    _esp_snap_stage_drop
    return "$rc"
}

_esp_snap_restore_from() {
    local need size leave="" dest="${1:-}" esp="${2:-}" prune=0 dry=0 vrc=0 archive i p t target stage cur_sum listed q a
    shift 2 2>/dev/null || { warn "esp_snapshot_restore needs DEST and ESP_MOUNT"; return 1; }
    for a in "$@"; do
        case "$a" in
            --prune) prune=1 ;;
            --dry-run) dry=1 ;;
            --leave-present=*) leave+=$'\n'"${a#--leave-present=}"$'\n' ;;
            *) warn "esp_snapshot_restore: unknown argument $a"; return 1 ;;
        esac
    done
    ESP_SNAPSHOT_RESTORED=(); ESP_SNAPSHOT_UNCHANGED=0; ESP_SNAPSHOT_EXTRA=()
    if [[ ! -d "$esp" || -L "$esp" ]] || { [[ ! -w "$esp" ]] && (( ! dry )); }; then
        warn "the ESP isn't a writable directory: $(terminal_safe "$esp")"; return 1
    fi
    [[ "$(realpath -e -- "$esp")" != / ]] || { warn "refusing to restore onto /"; return 4; }
    esp_snapshot_verify "$dest" || vrc=$?
    (( vrc == 0 )) || { warn "refusing to restore from a snapshot that doesn't verify"; return 1; }
    _esp_snap_manifest_read "$dest" || return 1
    # What a plan needs is in the manifest, which the verify above has compared
    # with a plain archive; only writing, or decrypting, takes room.
    archive="$dest/esp-tree.tar.gz"
    if [[ ! -f "$archive" ]] || (( ! dry )); then
        need=1048576
        for size in "${_ESP_S[@]}"; do need=$((need + size)); done
        if [[ ! -f "$archive" ]]; then
            for t in "$archive.age" "$archive.gpg"; do
                [[ ! -f "$t" ]] || need=$((need + $(stat -c %s -- "$t")))
            done
        fi
        _esp_snap_stage_dir "$dest" "$need" || return 1
        if [[ ! -f "$archive" ]]; then
            _esp_snap_decrypt "$dest" "$_ESP_STAGE/plain.tar.gz" || return $?
            archive="$_ESP_STAGE/plain.tar.gz"
            _esp_snap_tar_ok "$archive" || return 1
        fi
        if (( dry )); then
            _esp_snap_compare_archive "$archive" || { warn "the archive doesn't match its manifest; nothing was written"; return 1; }
        else
            stage="$_ESP_STAGE/tree"; mkdir -m 0700 -- "$stage" || return 1
            tar --extract --gzip --file "$archive" --directory "$stage" --numeric-owner --preserve-permissions --no-same-owner 2>/dev/null \
                || { warn "the archive can't be unpacked into $(terminal_safe "$stage")"; return 1; }
            _esp_snap_compare_tree "$stage" || { warn "the archive doesn't match its manifest; nothing was written"; return 1; }
        fi
    fi

    # Every type is checked before the first write.
    for i in "${!_ESP_P[@]}"; do
        p="${_ESP_P[$i]}"; target="$esp/$p"
        if [[ -L "$target" ]]; then warn "$(terminal_safe "$p") on the ESP is a symlink"; return 4; fi
        if [[ "${_ESP_T[$i]}" == D && -e "$target" && ! -d "$target" ]]; then warn "$(terminal_safe "$p") is a file on the ESP, a directory in the snapshot"; return 4; fi
        if [[ "${_ESP_T[$i]}" == F && -d "$target" ]]; then warn "$(terminal_safe "$p") is a directory on the ESP, a file in the snapshot"; return 4; fi
    done
    for i in "${!_ESP_P[@]}"; do
        p="${_ESP_P[$i]}"; target="$esp/$p"; t="${_ESP_T[$i]}"
        if [[ "$t" == D ]]; then
            (( dry )) && continue
            [[ -d "$target" ]] || mkdir -p -- "$target" || { warn "can't create $(terminal_safe "$p")"; return 3; }
            chmod "${_ESP_M[$i]}" -- "$target" 2>/dev/null || true
            continue
        fi
        if [[ -f "$target" && "$leave" == *$'\n'"$p"$'\n'* ]]; then ESP_SNAPSHOT_UNCHANGED=$((ESP_SNAPSHOT_UNCHANGED + 1)); continue; fi
        if [[ -f "$target" ]]; then
            cur_sum=$(sha256sum -- "$target" 2>/dev/null) || cur_sum=""
            if [[ "${cur_sum%% *}" == "${_ESP_H[$i]}" ]]; then
                # Same bytes; the mode may still differ. A filesystem that keeps no
                # modes (FAT) refuses the chmod, and then there is nothing to put back.
                if [[ "$(stat -c %a -- "$target")" != "${_ESP_M[$i]}" ]] && { (( dry )) || chmod "${_ESP_M[$i]}" -- "$target" 2>/dev/null; } \
                    && { (( dry )) || [[ "$(stat -c %a -- "$target")" == "${_ESP_M[$i]}" ]]; }; then
                    ESP_SNAPSHOT_RESTORED+=("$p")
                else
                    ESP_SNAPSHOT_UNCHANGED=$((ESP_SNAPSHOT_UNCHANGED + 1))
                fi
                continue
            fi
        fi
        if (( dry )); then ESP_SNAPSHOT_RESTORED+=("$p"); continue; fi
        mkdir -p -- "$(dirname -- "$target")" || { warn "can't create the directory of $(terminal_safe "$p")"; return 3; }
        cp --no-preserve=all -- "$stage/$p" "$target.lamboot-restore.$$" 2>/dev/null \
            || { rm -f -- "$target.lamboot-restore.$$"; warn "can't write $(terminal_safe "$p")"; return 3; }
        # FAT keeps no modes of its own, so a refused chmod is not an error.
        chmod "${_ESP_M[$i]}" -- "$target.lamboot-restore.$$" 2>/dev/null || true
        mv -f -- "$target.lamboot-restore.$$" "$target" || { rm -f -- "$target.lamboot-restore.$$"; warn "can't replace $(terminal_safe "$p")"; return 3; }
        ESP_SNAPSHOT_RESTORED+=("$p")
    done
    listed=$'\n'"$(printf '%s\n' "${_ESP_P[@]}")"$'\n'
    while IFS= read -r -d '' q; do
        [[ "$listed" == *$'\n'"$q"$'\n'* ]] || ESP_SNAPSHOT_EXTRA+=("$q")
    done < <(cd "$esp" && find . -mindepth 1 -printf '%P\0' 2>/dev/null | LC_ALL=C sort -z)
    if (( dry )); then return 0; fi
    if (( prune )); then
        for q in "${ESP_SNAPSHOT_EXTRA[@]}"; do
            [[ -f "$esp/$q" && ! -L "$esp/$q" ]] && rm -f -- "$esp/$q"
        done
        for q in "${ESP_SNAPSHOT_EXTRA[@]}"; do
            [[ -d "$esp/$q" && ! -L "$esp/$q" ]] && rmdir -- "$esp/$q" 2>/dev/null
        done
    fi
    # Read the ESP back against the manifest, on the files the snapshot has.
    for i in "${!_ESP_P[@]}"; do
        [[ "${_ESP_T[$i]}" == F && "$leave" != *$'\n'"${_ESP_P[$i]}"$'\n'* ]] || continue
        cur_sum=$(sha256sum -- "$esp/${_ESP_P[$i]}" 2>/dev/null) || cur_sum=""
        [[ "${cur_sum%% *}" == "${_ESP_H[$i]}" ]] || { warn "after the restore $(terminal_safe "${_ESP_P[$i]}") doesn't match the snapshot"; return 3; }
    done
    return 0
}

# ── encryption ───────────────────────────────────────────────────────────
#
# --encrypt-to takes age:RECIPIENT, gpg:RECIPIENT, or a bare RECIPIENT (age
# when it looks like an age or ssh public key and age is installed, else gpg).
# The programs can be named with LAMBOOT_AGE_BIN and LAMBOOT_GPG_BIN (tests).

_ESP_ENC_KIND="" _ESP_ENC_OUT="" _ESP_ENC_PROG="" _ESP_ENC_WHO=""

# _esp_snap_encrypt_check RECIPIENT: choose the program, or refuse (7) clearly.
_esp_snap_encrypt_check() {
    local r="$1" age gpg kind=""
    age=$(resolve_helper_binary "${LAMBOOT_AGE_BIN:-}" age) || age=""
    gpg=$(resolve_helper_binary "${LAMBOOT_GPG_BIN:-}" gpg) || gpg=""
    if [[ -z "$age" && -z "$gpg" ]]; then
        warn "--encrypt-to needs age or gpg, and neither is installed: $(esp_snapshot_install_hint age) or $(esp_snapshot_install_hint gpg), or leave --encrypt-to out"
        return 7
    fi
    case "$r" in
        age:*) kind=age; r="${r#age:}" ;;
        gpg:*) kind=gpg; r="${r#gpg:}" ;;
        age1*|ssh-*) [[ -n "$age" ]] && kind=age || kind=gpg ;;
        *) [[ -n "$gpg" ]] && kind=gpg || kind=age ;;
    esac
    if [[ "$kind" == age && -z "$age" ]]; then warn "age:$(terminal_safe "$r") needs age, which isn't installed; $(esp_snapshot_install_hint age)"; return 7; fi
    if [[ "$kind" == gpg && -z "$gpg" ]]; then warn "gpg:$(terminal_safe "$r") needs gpg, which isn't installed; $(esp_snapshot_install_hint gpg)"; return 7; fi
    [[ -n "$r" && "$r" != -* ]] || { warn "the encryption recipient is empty or looks like an option"; return 1; }
    _ESP_ENC_KIND="$kind"; _ESP_ENC_WHO="$r"
    if [[ "$kind" == age ]]; then _ESP_ENC_PROG="$age"; else _ESP_ENC_PROG="$gpg"; fi
    return 0
}

# _esp_snap_encrypt RECIPIENT IN OUT: encrypt IN to OUT.age or OUT.gpg and
# remove the plain IN. Sets _ESP_ENC_KIND and _ESP_ENC_OUT.
_esp_snap_encrypt() {
    local out
    _esp_snap_encrypt_check "$1" || return $?
    out="$3.$_ESP_ENC_KIND"
    if [[ "$_ESP_ENC_KIND" == age ]]; then
        "$_ESP_ENC_PROG" --recipient "$_ESP_ENC_WHO" --output "$out" -- "$2" 2>/dev/null || { rm -f -- "$out"; warn "age couldn't encrypt the archive"; return 1; }
    else
        "$_ESP_ENC_PROG" --batch --yes --trust-model always --encrypt --recipient "$_ESP_ENC_WHO" --output "$out" -- "$2" 2>/dev/null \
            || { rm -f -- "$out"; warn "gpg couldn't encrypt the archive"; return 1; }
    fi
    [[ -s "$out" ]] || { rm -f -- "$out"; warn "the encrypted archive is empty"; return 1; }
    rm -f -- "$2"
    chmod 0600 -- "$out"
    _ESP_ENC_OUT="$out"
}

# _esp_snap_decrypt DEST OUT: decrypt DEST's archive to OUT.
_esp_snap_decrypt() {
    local dest="$1" out="$2" age gpg
    if [[ -f "$dest/esp-tree.tar.gz.age" ]]; then
        age=$(resolve_helper_binary "${LAMBOOT_AGE_BIN:-}" age) || { warn "this snapshot is encrypted with age, which isn't installed; $(esp_snapshot_install_hint age)"; return 7; }
        [[ -n "${ESP_SNAPSHOT_IDENTITY:-}" && -r "$ESP_SNAPSHOT_IDENTITY" ]] || { warn "this snapshot is encrypted with age; name the identity file (ESP_SNAPSHOT_IDENTITY, or --identity)"; return 4; }
        "$age" --decrypt --identity "$ESP_SNAPSHOT_IDENTITY" --output "$out" -- "$dest/esp-tree.tar.gz.age" 2>/dev/null || { warn "age couldn't decrypt the archive (wrong identity?)"; return 1; }
    elif [[ -f "$dest/esp-tree.tar.gz.gpg" ]]; then
        gpg=$(resolve_helper_binary "${LAMBOOT_GPG_BIN:-}" gpg) || { warn "this snapshot is encrypted with gpg, which isn't installed; $(esp_snapshot_install_hint gpg)"; return 7; }
        "$gpg" --batch --yes --decrypt --output "$out" -- "$dest/esp-tree.tar.gz.gpg" 2>/dev/null || { warn "gpg couldn't decrypt the archive (no secret key?)"; return 1; }
    else
        warn "the snapshot has no archive"; return 1
    fi
}

# ── the raw partition image ──────────────────────────────────────────────

# esp_snapshot_image_save SOURCE DEST: add esp-image.img.gz, a gzip of the raw
# bytes of SOURCE (a partition device, or a plain file in a test), to the
# snapshot directory DEST, with its size and SHA-256 in esp-image.json and in
# SHA256SUMS. SOURCE is only read. The image is read back before the function
# returns 0. Save it from an unmounted or read-only ESP: a partition being
# written can differ between its first and last block.
esp_snapshot_image_save() {
    local src="${1:-}" dest="${2:-}" size sum rb pu fu
    [[ -d "$dest" && ! -L "$dest" ]] || { warn "not a snapshot directory: $(terminal_safe "$dest")"; return 1; }
    [[ -r "$src" && ( -f "$src" || -b "$src" ) ]] || { warn "can't read $(terminal_safe "$src") as a partition or an image file"; return 1; }
    esp_snapshot_need blkid "it records the partition's PARTUUID, which a restore checks" || return 7
    [[ -b "$src" ]] && { esp_snapshot_need blockdev "it reads the partition's size" || return 7; }
    if [[ -b "$src" ]]; then size=$(blockdev --getsize64 "$src" 2>/dev/null) || { warn "can't read the size of $(terminal_safe "$src")"; return 1; }
    else size=$(stat -c %s -- "$src") || return 1; fi
    [[ "$size" =~ ^[0-9]+$ && "$size" -gt 0 ]] || { warn "$(terminal_safe "$src") has no size"; return 1; }
    local sumfile="$dest/.image-sum"
    ( set -o pipefail; dd if="$src" bs=1M status=none | tee >(sha256sum > "$sumfile") | gzip -c > "$dest/esp-image.img.gz" ) \
        || { rm -f -- "$dest/esp-image.img.gz" "$sumfile"; warn "reading $(terminal_safe "$src") failed"; return 1; }
    sleep 0.05
    sum=$(cut -d' ' -f1 "$sumfile"); rm -f -- "$sumfile"
    [[ "$sum" =~ ^[0-9a-f]{64}$ ]] || { rm -f -- "$dest/esp-image.img.gz"; warn "couldn't checksum the image"; return 1; }
    rb=$(gzip -dc -- "$dest/esp-image.img.gz" | sha256sum | cut -d' ' -f1)
    [[ "$rb" == "$sum" ]] || { rm -f -- "$dest/esp-image.img.gz"; warn "the image doesn't read back as it was read; nothing was kept"; return 1; }
    pu=$(blkid -p -s PART_ENTRY_UUID -o value -- "$src" 2>/dev/null || true)
    fu=$(blkid -p -s UUID -o value -- "$src" 2>/dev/null || true)
    printf '{"format":1,"size_bytes":%d,"sha256":"%s","partuuid":"%s","fs_uuid":"%s","source":"%s"}\n' \
        "$size" "$sum" "$(json_escape "${pu,,}")" "$(json_escape "$fu")" "$(json_escape "$src")" > "$dest/esp-image.json" || return 1
    chmod 0600 -- "$dest/esp-image.img.gz" "$dest/esp-image.json"
    if [[ -f "$dest/SHA256SUMS" ]]; then
        ( cd "$dest" && grep -v ' esp-image\.' SHA256SUMS > SHA256SUMS.new; sha256sum esp-image.img.gz esp-image.json >> SHA256SUMS.new; mv SHA256SUMS.new SHA256SUMS )
    else
        ( cd "$dest" && sha256sum esp-image.img.gz esp-image.json > SHA256SUMS )
    fi
}

# _esp_snap_image_field DEST NAME: a field of esp-image.json.
_esp_snap_image_field() {
    grep -oE "\"$2\":(\"[^\"]*\"|[0-9]+)" "$1/esp-image.json" 2>/dev/null | head -n 1 | cut -d: -f2- | tr -d '"'
}

# esp_snapshot_image_verify DEST: the image decompresses to the recorded size
# and SHA-256, and SHA256SUMS matches. 0, 1 (no image) or 2 (mismatch).
esp_snapshot_image_verify() {
    local dest="${1:-}" want size got n
    [[ -f "$dest/esp-image.img.gz" && -f "$dest/esp-image.json" ]] || { warn "the snapshot has no raw image"; return 1; }
    [[ ! -f "$dest/SHA256SUMS" ]] || ( cd "$dest" && sha256sum --check --strict --quiet SHA256SUMS >/dev/null 2>&1 ) \
        || { warn "the image or its record doesn't match SHA256SUMS"; return 2; }
    want=$(_esp_snap_image_field "$dest" sha256); size=$(_esp_snap_image_field "$dest" size_bytes)
    got=$(gzip -dc -- "$dest/esp-image.img.gz" 2>/dev/null | sha256sum | cut -d' ' -f1)
    [[ "$got" == "$want" && -n "$want" ]] || { warn "the image doesn't match its recorded checksum"; return 2; }
    n=$(gzip -dc -- "$dest/esp-image.img.gz" 2>/dev/null | wc -c | tr -d ' ')
    [[ "$n" == "$size" ]] || { warn "the image is $n bytes, the record says $size"; return 2; }
}

# esp_snapshot_image_restore DEST TARGET [--force]: write the saved image onto
# TARGET (a partition, or a plain file in a test). Refused (4, nothing written)
# unless the image verifies, TARGET exists, is exactly as large as the image,
# isn't mounted, and (when the image recorded one) has the same PARTUUID;
# --force overrides only the PARTUUID check. The result is read back.
esp_snapshot_image_restore() {
    local dest="${1:-}" target="${2:-}" force=0 size tsize want pu got vrc=0
    [[ "${3:-}" == "--force" ]] && force=1
    esp_snapshot_image_verify "$dest" || vrc=$?
    (( vrc == 0 )) || { warn "refusing to restore an image that doesn't verify"; return 1; }
    [[ -e "$target" && ( -f "$target" || -b "$target" ) && -w "$target" ]] || { warn "$(terminal_safe "$target") isn't a writable partition or image file"; return 4; }
    esp_snapshot_need blkid "it reads the target's PARTUUID, which this restore checks" || return 7
    if [[ -b "$target" ]]; then
        esp_snapshot_need blockdev "it reads the partition's size" || return 7
        esp_snapshot_need findmnt "it tells whether the partition is mounted" || return 7
    fi
    size=$(_esp_snap_image_field "$dest" size_bytes)
    if [[ -b "$target" ]]; then tsize=$(blockdev --getsize64 "$target" 2>/dev/null) || return 4; else tsize=$(stat -c %s -- "$target"); fi
    [[ "$tsize" == "$size" ]] || { warn "$(terminal_safe "$target") is $tsize bytes, the saved image is $size; a raw restore needs the same size"; return 4; }
    if [[ -b "$target" ]] && findmnt -rn -S "$target" >/dev/null 2>&1; then warn "$(terminal_safe "$target") is mounted; unmount it first"; return 4; fi
    pu=$(_esp_snap_image_field "$dest" partuuid)
    if [[ -n "$pu" ]] && (( ! force )); then
        got=$(blkid -p -s PART_ENTRY_UUID -o value -- "$target" 2>/dev/null || true)
        [[ "${got,,}" == "$pu" ]] || { warn "$(terminal_safe "$target") has PARTUUID '${got:-none}', the image was saved from '$pu' (--force overrides this check)"; return 4; }
    fi
    want=$(_esp_snap_image_field "$dest" sha256)
    gzip -dc -- "$dest/esp-image.img.gz" | dd of="$target" bs=1M conv=notrunc,fsync status=none || { warn "writing $(terminal_safe "$target") failed"; return 1; }
    got=$(dd if="$target" bs=1M status=none | sha256sum | cut -d' ' -f1)
    [[ "$got" == "$want" ]] || { warn "after the restore $(terminal_safe "$target") doesn't read back as the image"; return 1; }
}
