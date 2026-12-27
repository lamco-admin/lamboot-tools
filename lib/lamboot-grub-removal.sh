#!/bin/bash
# lamboot-grub-removal.sh: remove the previous bootloader (GRUB) once LamBoot has
# proved it booted this system
#
# The engine behind `lamboot-migrate to-lamboot --remove-grub`. One command arms
# a one-shot; the one-shot runs at the next boot and removes the running distro's
# GRUB only when LamBoot proves it booted this system (proofs P1 to P5 below).
# When a proof fails nothing is removed and the one-shot disarms. Removal right
# now exists only behind a typed word. Load it after the toolkit library and the
# ESP snapshot library, through the trusted loader:
#
#     source_lib_file lamboot-esp-snapshot.sh
#     source_lib_file lamboot-grub-removal.sh
#
# Call every function from the tool's top-level shell, not inside $( ): the
# backup and snapshot functions refuse a command substitution.
#
# Public functions (each returns the toolkit's exit codes: 0 done, 1 error,
# 2 partly done, 3 nothing to do, 4 refused for safety, 5 declined, 6 not
# applicable, 7 a prerequisite is missing, 8 busy; the reason is in GR_ERROR):
#
#   grub_removal_preflight ESP         the checks that don't need LamBoot installed; prints the plan
#   grub_removal_arm ESP [TOOL_PATH]   check every precondition, back up, write the armed state, install the one-shot
#   grub_removal_disarm                the user cancels an armed removal (nothing was removed, nothing is restored)
#   grub_removal_status                human text on stdout; grub_removal_status_json prints one JSON object
#   grub_removal_boot_step             what the one-shot runs at boot; always returns 0
#   grub_removal_boot_is_proven ESP    0 when P1 to P5 hold on this boot, 1 when one doesn't
#   grub_removal_now ESP               remove at once behind a typed word (never a flag)
#   grub_removal_rollback [DIR]        put back what REMOVAL.json says was removed
#   grub_removal_purge_list FAMILY     the packages the engine may purge (apt, dnf, zypper, pacman)
#
# The proofs, all required, checked at boot and again right before the first
# deletion:
#   P1  this boot went through LamBoot: LoaderInfo names it and the volatile
#       LoaderImageIdentifier of this boot is LamBoot's (or the fallback path,
#       whose bytes P2 compares). LoaderInfo alone is left over from any earlier
#       LamBoot boot.
#   P2  BootCurrent names an entry whose loader is inside \EFI\LamBoot\, or the
#       firmware fallback \EFI\BOOT\BOOTX64.EFI when its bytes are LamBoot's
#   P3  LamBootState is BootedOK and LamBootCrashCount is 0 (systemd only: the
#       writer, lamboot-mark-success.service, is a systemd unit)
#   P4  lamboot-inspect diagnose --strict exits 0 and names a kernel hash
#   P5  the LamBoot binary is on the ESP with the hash lamboot-install recorded,
#       the fallback LamBoot owns (if the manifest has one) is intact, and the
#       first BootOrder entry is LamBoot's
#
# Test seams. Everything below is honored ONLY when this process is not root, so
# a poisoned environment can never redirect root's removal: LAMBOOT_GRUB_ROOT
# (a prefix for /etc, /run, /usr), LAMBOOT_GRUB_STATE_DIR, LAMBOOT_GRUB_TIMEOUT,
# LAMBOOT_GRUB_BOOT_ID_FILE, LAMBOOT_GRUB_FAKE_ROOT=1 (passes the root check;
# real privileges are still needed for real changes), LAMBOOT_GRUB_TEST_HOOK (a
# command run between the archive and the last proof check), and the library's
# own LAMBOOT_EFIVARS_DIR, which the library ignores for root.
#
# Needs lamboot-toolkit-lib.sh and lamboot-esp-snapshot.sh to be loaded.

readonly GR_UNIT_NAME="lamboot-migrate-remove-grub.service"
readonly GR_LOCAL_D_NAME="50-lamboot-remove-grub.start"
readonly GR_LOADER_GUID="4a67b082-0a4c-41cf-b6c7-440b29bb8c4f"
readonly GR_DEFAULT_TOOL_PATHS="/usr/bin/lamboot-migrate /usr/local/bin/lamboot-migrate"
# Never GRUB directories, whatever they hold: other loaders' and LamBoot's own.
readonly GR_PROTECTED_DIRS="boot lamboot microsoft systemd refind limine linux"
# Prefixes of firmware loader paths (lower case), as efibootmgr prints them.
readonly GR_LB_PFX=$'\\efi\\lamboot\\'
readonly GR_MS_PFX=$'\\efi\\microsoft\\'
readonly GR_BOOT_PFX=$'\\efi\\boot\\'
readonly GR_EFI_PFX=$'\\efi\\'

GR_ERROR=""
GR_ROOT="" GR_STATE="" GR_EFIVARS="" GR_TIMEOUT=120 GR_PKG_TIMEOUT=900 GR_BOOT_ID_FILE="" GR_HOOK=""
GR_ARMED="" GR_ATTEMPT="" GR_EXEC=""

# ── seams, paths, small helpers ──────────────────────────────────────────────

_gr_seams() {
    if [[ $EUID -eq 0 ]]; then
        GR_ROOT=""
        GR_STATE=/var/lib/lamboot-tools
        GR_TIMEOUT=120
        GR_PKG_TIMEOUT=900
        GR_BOOT_ID_FILE=/proc/sys/kernel/random/boot_id
        GR_HOOK=""
    else
        GR_ROOT="${LAMBOOT_GRUB_ROOT:-}"
        GR_STATE="${LAMBOOT_GRUB_STATE_DIR:-/var/lib/lamboot-tools}"
        GR_TIMEOUT="${LAMBOOT_GRUB_TIMEOUT:-120}"
        GR_PKG_TIMEOUT="$GR_TIMEOUT"
        GR_BOOT_ID_FILE="${LAMBOOT_GRUB_BOOT_ID_FILE:-/proc/sys/kernel/random/boot_id}"
        GR_HOOK="${LAMBOOT_GRUB_TEST_HOOK:-}"
    fi
    # The library's own answer (root always reads the real directory), pinned in the
    # variable too so a helper this step starts is told the same.
    GR_EFIVARS=$(_lamboot_efivars_dir)
    LAMBOOT_EFIVARS_DIR="$GR_EFIVARS"
    GR_ARMED="$GR_STATE/remove-grub.armed.json"
    GR_ATTEMPT="$GR_STATE/remove-grub.attempt.json"
    GR_EXEC="$GR_STATE/remove-grub.executing.json"
}

_gr_is_root() { [[ $EUID -eq 0 || "${LAMBOOT_GRUB_FAKE_ROOT:-}" == 1 ]]; }
_gr_p() { printf '%s%s' "$GR_ROOT" "$1"; }
_gr_now() { date -u +%Y-%m-%dT%H:%M:%SZ; }
_gr_lc() { printf '%s' "${1,,}"; }

# _gr_run SECONDS CMD...: run a helper under a timeout so a hang can't hold boot.
_gr_run() {
    local secs="$1"; shift
    timeout -k 5 "$secs" "$@"
}

# _gr_sha FILE: the sha256 of FILE, nothing when unreadable.
_gr_sha() {
    local out
    out=$(sha256sum -- "$1" 2>/dev/null) || return 1
    printf '%s' "${out%% *}"
}

_gr_boot_id() {
    local id
    id=$(tr -d '\n -' < "$GR_BOOT_ID_FILE" 2>/dev/null) || return 1
    [[ -n "$id" ]] || return 1
    printf '%s' "$id"
}

# _gr_atomic_write FILE: stdin becomes FILE, mode 0600, never half written.
_gr_atomic_write() {
    local f="$1" tmp
    tmp=$(mktemp "$f.tmp.XXXXXX") || return 1
    if cat > "$tmp" && chmod 0600 "$tmp" && { sync -- "$tmp" 2>/dev/null || true; } && mv -f -- "$tmp" "$f"; then
        return 0
    fi
    rm -f -- "$tmp"
    return 1
}

_gr_state_dir_ready() {
    if [[ ! -d "$GR_STATE" ]]; then
        ( umask 077; mkdir -p -- "$GR_STATE" ) || return 1
    fi
    chmod 0700 -- "$GR_STATE" 2>/dev/null || true
    [[ -d "$GR_STATE" && ! -L "$GR_STATE" ]] || return 1
    # A state directory another user can write could arm or disarm removal.
    if [[ $EUID -eq 0 ]]; then
        [[ "$(stat -c '%u %a' -- "$GR_STATE" 2>/dev/null)" == "0 700" ]] || return 1
    fi
}

# ── JSON, written and read in a fixed one-item-per-line layout ──────────────

_gr_jstr() { printf '"%s"' "$(json_escape "$1")"; }

# _gr_junesc TEXT: undo json_escape for the cases that matter in paths and labels.
_gr_junesc() {
    local s="$1"
    s="${s//\\\"/\"}"
    s="${s//\\\\/\\}"
    printf '%s' "$s"
}

# _gr_jget FILE KEY: a top-level scalar written as `  "KEY": value,` on one line.
_gr_jget() {
    local line v
    line=$(grep -m1 -- "^  \"$2\": " "$1" 2>/dev/null) || return 1
    v="${line#*: }"
    v="${v%,}"
    case "$v" in
        \"*\") v="${v#\"}"; v="${v%\"}"; _gr_junesc "$v" ;;
        *) printf '%s' "$v" ;;
    esac
}

# _gr_jlist FILE KEY: the lines of the array `  "KEY": [ ... ]`, one element each.
_gr_jlist() {
    awk -v k="  \"$2\": [" '
        $0 == k { on = 1; next }
        on && /^  \]/ { exit }
        on { sub(/,$/, ""); sub(/^ +/, ""); print }' "$1"
}

# _gr_jfield OBJECT FIELD: a field of a one-line object, unescaped.
_gr_jfield() {
    local obj="$1" f="$2"
    if [[ "$obj" =~ \"$f\":\"(([^\"\\]|\\.)*)\" ]]; then
        _gr_junesc "${BASH_REMATCH[1]}"
    elif [[ "$obj" =~ \"$f\":([0-9a-z.]+) ]]; then
        printf '%s' "${BASH_REMATCH[1]}"
    else
        return 1
    fi
}

# _gr_join_lines: stdin lines joined with ",\n" and indented four spaces.
_gr_join_lines() {
    awk 'NR > 1 { printf ",\n" } { printf "    %s", $0 } END { if (NR) printf "\n" }'
}

# ── what the machine is: distro, family, packages ───────────────────────────

GR_OS_ID="" GR_OS_LIKE="" GR_OS_VERSION="" GR_OS_NAME=""
_gr_read_osrelease() {
    local f line k v
    GR_OS_ID="" GR_OS_LIKE="" GR_OS_VERSION="" GR_OS_NAME=""
    f=$(_gr_p /etc/os-release)
    [[ -r "$f" ]] || f=$(_gr_p /usr/lib/os-release)
    [[ -r "$f" ]] || return 1
    # Read as text: this file is never sourced, because root would run it.
    while IFS= read -r line; do
        [[ "$line" == *=* ]] || continue
        k="${line%%=*}"; v="${line#*=}"
        v="${v#\"}"; v="${v%\"}"; v="${v#\'}"; v="${v%\'}"
        case "$k" in
            ID) GR_OS_ID="${v,,}" ;;
            ID_LIKE) GR_OS_LIKE="${v,,}" ;;
            VERSION_ID) GR_OS_VERSION="$v" ;;
            PRETTY_NAME) GR_OS_NAME="$v" ;;
        esac
    done < "$f"
    [[ "$GR_OS_ID" =~ ^[a-z0-9][a-z0-9._-]*$ ]]
}

# _gr_family ID LIKE: apt, dnf, zypper, pacman, or nothing for a distro that isn't known.
_gr_family() {
    local w
    for w in $1 $2; do
        case "$w" in
            debian|ubuntu|linuxmint|pop|raspbian|kali|devuan) printf 'apt'; return 0 ;;
            fedora|rhel|centos|rocky|almalinux|ol|amzn) printf 'dnf'; return 0 ;;
            opensuse*|sles|sled|suse) printf 'zypper'; return 0 ;;
            arch|artix|endeavouros|manjaro|cachyos|garuda) printf 'pacman'; return 0 ;;
        esac
    done
    return 1
}

# grub_removal_purge_list FAMILY: the packages that may be purged. Never a shim
# package, and never one LamBoot, its installer or its hooks need: shim-signed,
# shim-x64 and shim stay (LamBoot's Secure Boot chain and its shim refresh hook
# use them), and so do efibootmgr, mokutil and os-prober. On Debian the -bin
# package, grub-common and grub2-common stay too, because shim-signed depends on
# them (measured on Debian 13's package metadata). The apt list is the signed
# GRUB pair of the machine's architecture and nothing else: not even the
# grub-efi metapackage, whose presence makes the purge refuse and name it.
grub_removal_purge_list() {
    case "${1:-}" in
        apt) printf '%s' 'grub-efi-amd64 grub-efi-amd64-signed grub-efi-arm64 grub-efi-arm64-signed grub-efi-ia32 grub-efi-ia32-signed' ;;
        dnf) printf '%s' 'grub2-efi-x64 grub2-efi-x64-modules grub2-efi-x64-cdboot grub2-efi-aa64 grub2-efi-aa64-modules grub2-efi-ia32 grub2-efi-ia32-modules' ;;
        zypper) printf '%s' 'grub2-x86_64-efi grub2-arm64-efi grub2-i386-efi' ;;
        pacman) printf '%s' 'grub' ;;
        *) return 1 ;;
    esac
}

_gr_kept_packages() {
    case "${1:-}" in
        apt) printf '%s' 'shim-signed shim-signed-common grub-efi-amd64-bin grub-common grub2-common efibootmgr mokutil' ;;
        dnf) printf '%s' 'shim-x64 shim-aa64 grub2-common grub2-tools grub2-tools-minimal efibootmgr mokutil' ;;
        zypper) printf '%s' 'shim grub2 efibootmgr mokutil' ;;
        pacman) printf '%s' 'shim-signed efibootmgr mokutil os-prober' ;;
    esac
}

_gr_family_tool() {
    case "$1" in apt) printf 'apt-get' ;; dnf) printf 'dnf' ;; zypper) printf 'zypper' ;; pacman) printf 'pacman' ;; esac
}

# The options both dnf calls carry. Only the named packages go: no dependency
# cleanup. Fedora protects the GRUB package itself in /etc/dnf/protected.d, and
# removing it is what the user asked for, so protection is lifted for this one
# transaction, after its plan showed nothing but the named packages.
readonly -a GR_DNF_OPTS=(--setopt=clean_requirements_on_remove=False --setopt=protected_packages=)

# 1 when apt's own plan says a named package is essential or protected (Debian
# marks grub-efi-amd64-signed "Protected: yes"), so apt-get -y refuses the purge
# without the flag. Only the plan check sets it, after the plan with the flag
# showed exactly the named packages.
GR_APT_ALLOW_ESSENTIAL=0

# _gr_purge_argv FAMILY NAME...: the removal command, in GR_PURGE_ARGV. The one
# place it is written, so a dry run prints exactly what would run.
GR_PURGE_ARGV=()
_gr_purge_argv() {
    local fam="$1"; shift
    case "$fam" in
        apt) GR_PURGE_ARGV=(apt-get purge -y -o DPkg::Lock::Timeout=300)
             (( GR_APT_ALLOW_ESSENTIAL == 0 )) || GR_PURGE_ARGV+=(--allow-remove-essential)
             GR_PURGE_ARGV+=("$@") ;;
        dnf) GR_PURGE_ARGV=(dnf -y "${GR_DNF_OPTS[@]}" remove "$@") ;;
        zypper) GR_PURGE_ARGV=(zypper --non-interactive remove --no-clean-deps "$@") ;;
        pacman) GR_PURGE_ARGV=(pacman -Rn --noconfirm "$@") ;;
        *) GR_PURGE_ARGV=(); return 1 ;;
    esac
}

# Readers of dnf's and zypper's printed plans. Each prints the package names that
# would go, and fails when the plan holds anything else than removals or its own
# count doesn't match what was read, because a plan that can't be read must not run.
_gr_dnf_plan() {
    awk '
        /^Transaction Summary/ { summary = 1; next }
        summary { if ($1 == "Remove") want = $2; else if ($1 == "Removing:") want = $2; else if ($1 ~ /^(Install|Installing|Upgrade|Upgrading|Downgrade|Downgrading|Reinstall|Reinstalling)/) bad = 1; next }
        /^Removing.*:$/ { inside = 1; next }
        /^(Installing|Upgrading|Downgrading|Reinstalling|Skipping).*:$/ { bad = 1; next }
        inside && /^ [^ ]/ { print $1; n++ }
        END { exit (bad || !summary || want + 0 != n || n == 0) ? 1 : 0 }
    '
}
_gr_zypper_plan() {
    awk '
        /going to be REMOVED:$/ { inside = 1; next }
        /going to be / { bad = 1; next }
        inside && /^  / { for (i = 1; i <= NF; i++) { print $i; n++ }; next }
        /^$/ { inside = 0; next }
        /^[0-9]+ packages? to remove/ { want = $1 }
        END { exit (bad || want + 0 != n || n == 0) ? 1 : 0 }
    '
}

# _gr_pkg_version FAMILY NAME: the installed version, nothing when not installed.
_gr_pkg_version() {
    local fam="$1" name="$2" out
    case "$fam" in
        apt)
            # shellcheck disable=SC2016  # dpkg-query expands ${...} itself
            out=$(_gr_run "$GR_TIMEOUT" dpkg-query -W -f='${db:Status-Abbrev}\t${Version}\n' -- "$name" 2>/dev/null) || return 1
            [[ "${out%%$'\t'*}" == "ii "* || "${out%%$'\t'*}" == ii ]] || return 1
            printf '%s' "${out#*$'\t'}" ;;
        dnf|zypper)
            out=$(_gr_run "$GR_TIMEOUT" rpm -q --qf '%{VERSION}-%{RELEASE}\n' -- "$name" 2>/dev/null) || return 1
            printf '%s' "$out" ;;
        pacman)
            out=$(_gr_run "$GR_TIMEOUT" pacman -Q -- "$name" 2>/dev/null) || return 1
            printf '%s' "${out#* }" ;;
        *) return 1 ;;
    esac
}

# removed: the GRUB packages go too. disabled: the package manager can't remove
# them with shim kept, so they stay and only GRUB's boot entries and ESP files go.
GR_MODE=removed GR_WHY="" GR_STAY=() GR_STAY_VER=() GR_SIM_DEPENDS=0

_gr_disable() {
    GR_MODE=disabled GR_WHY="$1" GR_ERROR=""
    GR_STAY=("${GR_PKG_NAME[@]}") GR_STAY_VER=("${GR_PKG_VER[@]}")
    GR_PKG_NAME=() GR_PKG_VER=()
}

# _gr_said_why OUTPUT: the lines of a package manager's answer that say which
# package needs or would pull in which, with the names listed under a heading of
# packages to remove. apt's preamble and zypper's size table also say "required"
# and are left out.
_gr_said_why() {
    local line out="" n=0
    while IFS= read -r line; do
        out+="${out:+ | }$(terminal_safe "$line")"; n=$((n + 1)); (( n < 8 )) || break
    done < <(printf '%s\n' "$1" | awk '
        /(going to|will) be REMOVED:|^Removing dependent packages:|^Removing unused dependencies:/ { list = 1; $1 = $1; print; next }
        list && /^[[:space:]]+[^[:space:]]/ { $1 = $1; print; next }
        { list = 0 }
        /have not yet been created|required by packages that will be installed/ { next }
        /Depends|depends|requires|required|protected|Problem|REMOVED|going to be|dependent|^(Inst|Remv) / { $1 = $1; print }')
    if [[ -n "$out" ]]; then printf '%s' "$out"; else _gr_pkg_said "$1"; fi
}

# Fills GR_PKG_NAME[] and GR_PKG_VER[] with the purge list's installed members.
GR_PKG_NAME=() GR_PKG_VER=()
_gr_resolve_packages() {
    local fam="$1" name ver
    GR_PKG_NAME=() GR_PKG_VER=()
    for name in $(grub_removal_purge_list "$fam"); do
        ver=$(_gr_pkg_version "$fam" "$name") || continue
        GR_PKG_NAME+=("$name"); GR_PKG_VER+=("$ver")
    done
    return 0
}

# _gr_pkg_said OUTPUT: the last lines a package manager printed, on one line,
# for a reason that has to carry them.
_gr_pkg_said() {
    local line out=""
    while IFS= read -r line; do out+="${out:+ | }$(terminal_safe "$line")"; done < <(printf '%s\n' "$1" | awk 'NF' | tail -n 12)
    printf '%s' "${out:-it printed nothing}"
}

# _gr_apt_plan NAME... (apt's simulation on stdin): 0 only when it removes
# exactly NAME... and installs or configures nothing.
_gr_apt_plan() {
    local line name removed="" extra="" changed="" missing=""
    while IFS= read -r line; do
        [[ "$line" =~ ^(Remv|Purg|Inst|Conf)\ ([^[:space:]]+) ]] || continue
        name="${BASH_REMATCH[2]%%:*}"
        case "${BASH_REMATCH[1]}" in
            Inst|Conf) changed+="${changed:+ }$name" ;;
            *)
                removed+=" $name "
                [[ " $* " == *" $name "* ]] || extra+="${extra:+ }$name" ;;
        esac
    done
    for name in "$@"; do [[ "$removed" == *" $name "* ]] || missing+="${missing:+ }$name"; done
    [[ -z "$extra$changed" ]] || GR_SIM_DEPENDS=1
    if [[ -n "$extra" ]]; then GR_ERROR="removing $* would also remove: $extra"
    elif [[ -n "$changed" ]]; then GR_ERROR="removing $* would also install or change: $changed"
    elif [[ -n "$missing" ]]; then GR_ERROR="apt's plan doesn't remove $missing, so no package is removed"
    else return 0; fi
    return 1
}

# _gr_simulate_apt NAME...: apt's plan, and when it names an essential or
# protected package, the plan again with the flag the real purge would carry.
_gr_simulate_apt() {
    local out rc=0
    local -a sim=(apt-get -s -o DPkg::Lock::Timeout=300 purge)
    GR_APT_ALLOW_ESSENTIAL=0
    out=$(LC_ALL=C _gr_run "$GR_PKG_TIMEOUT" "${sim[@]}" "$@" 2>&1) || rc=$?
    if (( rc != 0 )); then
        if grep -qE 'unmet dependencies|Depends:|Unable to satisfy|broken packages' <<< "$out"; then
            GR_SIM_DEPENDS=1
            GR_ERROR="apt won't remove $*; it says: $(_gr_said_why "$out")"
        else
            GR_ERROR="the purge simulation failed (exit $rc), so no package is removed: $(_gr_pkg_said "$out")"
        fi
        return 1
    fi
    _gr_apt_plan "$@" <<< "$out" || { (( ! GR_SIM_DEPENDS )) || GR_ERROR+="; apt says: $(_gr_said_why "$out")"; return 1; }
    [[ "$out" == *"essential packages will be removed"* ]] || return 0
    out=$(LC_ALL=C _gr_run "$GR_PKG_TIMEOUT" "${sim[@]}" --allow-remove-essential "$@" 2>&1) || rc=$?
    (( rc == 0 )) || { GR_ERROR="the purge simulation with --allow-remove-essential failed (exit $rc), so no package is removed: $(_gr_pkg_said "$out")"; return 1; }
    _gr_apt_plan "$@" <<< "$out" || return 1
    GR_APT_ALLOW_ESSENTIAL=1
}

# _gr_simulate_purge FAMILY NAME...: 0 only when removing exactly NAME... removes
# nothing else (a meta-package would otherwise go with them). Fails closed.
_gr_simulate_purge() {
    local fam="$1"; shift
    local out rc=0 name extra="" errf said
    GR_SIM_DEPENDS=0
    case "$fam" in
        apt) _gr_simulate_apt "$@"; return ;;
        dnf)
            # dnf --assumeno prints the plan and exits 1.
            said=$(LC_ALL=C _gr_run "$GR_PKG_TIMEOUT" dnf --assumeno "${GR_DNF_OPTS[@]}" remove "$@" 2>&1) || rc=$?
            if ! out=$(printf '%s\n' "$said" | _gr_dnf_plan); then
                if grep -qE 'protected packages|requires|nothing provides|^Installing' <<< "$said"; then
                    GR_SIM_DEPENDS=1; GR_ERROR="dnf won't remove $*; it says: $(_gr_said_why "$said")"
                else
                    GR_ERROR="dnf's removal plan couldn't be read (dnf exit $rc), so no package is removed: $(_gr_pkg_said "$said")"
                fi
                return 1
            fi ;;
        zypper|pacman)
            local -a sim=(zypper --non-interactive remove --no-clean-deps --dry-run)
            [[ "$fam" == pacman ]] && sim=(pacman -Rp --print-format '%n')
            errf=$(mktemp) || { GR_ERROR="can't make a temporary file, so no package is removed"; return 1; }
            said=$(LC_ALL=C _gr_run "$GR_PKG_TIMEOUT" "${sim[@]}" "$@" 2>"$errf") || rc=$?
            out="$said"; said+=$'\n'"$(cat "$errf")"; rm -f -- "$errf"
            local dep='Problem:|requires|breaks dependency|required by|going to be (installed|upgraded|downgraded)'
            if (( rc != 0 )); then
                if grep -qE "$dep" <<< "$said"; then GR_SIM_DEPENDS=1; GR_ERROR="$fam won't remove $*; it says: $(_gr_said_why "$said")"
                else GR_ERROR="$fam can't remove them alone (exit $rc), so no package is removed: $(_gr_pkg_said "$said")"; fi
                return 1
            fi
            if [[ "$fam" == zypper ]] && ! out=$(printf '%s\n' "$out" | _gr_zypper_plan); then
                if grep -qE "$dep" <<< "$said"; then GR_SIM_DEPENDS=1; GR_ERROR="zypper won't remove $* alone; it says: $(_gr_said_why "$said")"
                else GR_ERROR="zypper's removal plan couldn't be read, so no package is removed: $(_gr_pkg_said "$said")"; fi
                return 1
            fi ;;
        *) GR_ERROR="no package manager is known for this distro"; return 1 ;;
    esac
    while IFS= read -r name; do
        [[ -n "$name" ]] || continue
        [[ " $* " == *" $name "* ]] || extra+="${extra:+ }$name"
    done <<< "$out"
    if [[ -n "$extra" ]]; then
        GR_SIM_DEPENDS=1
        GR_ERROR="removing $* would also remove: $extra; $fam says: $(_gr_said_why "$said")"
        return 1
    fi
    return 0
}

# _gr_purge FAMILY NAME...: the real removal of exactly those packages. Its
# output goes to stdout for the caller, which shows it when the removal fails.
_gr_purge() {
    _gr_purge_argv "$@" || return 1
    DEBIAN_FRONTEND=noninteractive _gr_run "$GR_PKG_TIMEOUT" "${GR_PURGE_ARGV[@]}" 2>&1 < /dev/null
}

# ── the firmware: NVRAM entries ─────────────────────────────────────────────

GR_NV_CURRENT="" GR_NV_ORDER="" GR_NV_RAW=""
GR_NV_NUM=() GR_NV_ACTIVE=() GR_NV_LABEL=() GR_NV_LOADER=() GR_NV_GUID=() GR_NV_PARTNO=()

# Parses `efibootmgr -v` (the efibootmgr 18 form, loader after the partition, and
# the older File(...) form). Returns 1, with a reason in GR_ERROR, when it can't read.
_gr_nvram_load() {
    local out rc=0 line num act label dev loader guid partno
    GR_NV_CURRENT="" GR_NV_ORDER=""
    GR_NV_NUM=() GR_NV_ACTIVE=() GR_NV_LABEL=() GR_NV_LOADER=() GR_NV_GUID=() GR_NV_PARTNO=()
    out=$(_gr_run "$GR_TIMEOUT" efibootmgr -v 2>/dev/null) || rc=$?
    if (( rc == 124 || rc == 137 )); then GR_ERROR="efibootmgr did not answer within $GR_TIMEOUT seconds"; return 1; fi
    if (( rc != 0 )); then GR_ERROR="efibootmgr -v failed (exit $rc)"; return 1; fi
    GR_NV_RAW="$out"
    while IFS= read -r line; do
        if [[ "$line" =~ ^BootCurrent:\ ([0-9A-Fa-f]{4})$ ]]; then GR_NV_CURRENT="${BASH_REMATCH[1]^^}"; continue; fi
        if [[ "$line" =~ ^BootOrder:\ ([0-9A-Fa-f,]+)$ ]]; then GR_NV_ORDER="${BASH_REMATCH[1]^^}"; continue; fi
        [[ "$line" =~ ^Boot([0-9A-Fa-f]{4})(\*?)\ ([^$'\t']*)$'\t'(.*)$ ]] || continue
        num="${BASH_REMATCH[1]^^}"; act="${BASH_REMATCH[2]}"; label="${BASH_REMATCH[3]}"; dev="${BASH_REMATCH[4]}"
        loader="" guid="" partno=""
        if [[ "$dev" =~ File\(([^\)]*)\) ]]; then
            loader="${BASH_REMATCH[1]}"
        elif [[ "$dev" =~ \)/(\\[^[:space:]]*) ]]; then
            loader="${BASH_REMATCH[1]}"
        fi
        if [[ "$dev" =~ HD\(([0-9]+),GPT,([0-9a-fA-F-]{36}), ]]; then
            partno="${BASH_REMATCH[1]}"; guid="${BASH_REMATCH[2],,}"
        fi
        GR_NV_NUM+=("$num"); GR_NV_ACTIVE+=("$([[ -n "$act" ]] && echo true || echo false)")
        GR_NV_LABEL+=("$label"); GR_NV_LOADER+=("$loader"); GR_NV_GUID+=("$guid"); GR_NV_PARTNO+=("$partno")
    done <<< "$out"
    [[ -n "$GR_NV_CURRENT" || -n "$GR_NV_ORDER" || ${#GR_NV_NUM[@]} -gt 0 ]] \
        || { GR_ERROR="efibootmgr -v printed nothing this tool understands"; return 1; }
    return 0
}

_gr_nv_index() {
    local i
    for i in "${!GR_NV_NUM[@]}"; do
        [[ "${GR_NV_NUM[$i]}" == "${1^^}" ]] && { printf '%s' "$i"; return 0; }
    done
    return 1
}

# ── the ESP: partition identity, LamBoot's files, the GRUB directory ────────

GR_ESP_PARTUUID="" GR_ESP_DISK="" GR_ESP_PARTNO=""
_gr_esp_identity() {
    local esp="$1" src out pk
    GR_ESP_PARTUUID="" GR_ESP_DISK="" GR_ESP_PARTNO=""
    src=$(_gr_run "$GR_TIMEOUT" findmnt -n -o SOURCE --target "$esp" 2>/dev/null) || { GR_ERROR="can't tell which partition holds $esp (findmnt failed)"; return 1; }
    src="${src%%\[*}"
    out=$(_gr_run "$GR_TIMEOUT" lsblk -nr -o PARTUUID,PKNAME "$src" 2>/dev/null) || { GR_ERROR="can't read the partition identity of $src (lsblk failed)"; return 1; }
    read -r GR_ESP_PARTUUID pk <<< "$out"
    GR_ESP_PARTNO=$(partition_number "$src") || GR_ESP_PARTNO=""
    if [[ ! "$GR_ESP_PARTUUID" =~ ^[0-9a-fA-F-]{36}$ || ! "$pk" =~ ^[A-Za-z0-9._-]+$ || ! "$GR_ESP_PARTNO" =~ ^[0-9]+$ ]]; then
        GR_ERROR="the ESP at $esp isn't a GPT partition this tool can identify (lsblk said: $(terminal_safe "$out"))"
        return 1
    fi
    GR_ESP_PARTUUID="${GR_ESP_PARTUUID,,}"
    GR_ESP_DISK="/dev/$pk"
}

# The paths lamboot-install recorded (ESP-relative), as "HASH<TAB>PATH" rows.
_gr_manifest_rows() {
    local mf="$1/EFI/LamBoot/.install-manifest"
    [[ -r "$mf" ]] || return 1
    awk '/^sha256:/ { h = $1; sub(/^sha256:/, "", h); r = $0; sub(/^[^ ]+  /, "", r); print h "\t" r }' "$mf"
}
_gr_manifest_hash() { _gr_manifest_rows "$1" | awk -F'\t' -v p="$2" '$2 == p { print $1; exit }'; }

GR_LAMBOOT_BIN=""
_gr_lamboot_binary() {
    local esp="$1" n
    GR_LAMBOOT_BIN=""
    for n in lambootx64.efi lambootaa64.efi; do
        [[ -f "$esp/EFI/LamBoot/$n" && -s "$esp/EFI/LamBoot/$n" ]] && { GR_LAMBOOT_BIN="EFI/LamBoot/$n"; return 0; }
    done
    return 1
}

# Directory names (lower case, globs) a distro's GRUB uses on the ESP.
_gr_dir_patterns() {
    case "$1" in
        debian) echo debian ;;
        devuan) echo devuan ;;
        ubuntu) echo ubuntu ;;
        linuxmint) echo 'linuxmint ubuntu' ;;
        pop) echo 'pop_os*' ;;
        fedora) echo fedora ;;
        rhel) echo redhat ;;
        centos) echo centos ;;
        rocky) echo rocky ;;
        almalinux) echo almalinux ;;
        opensuse|opensuse-tumbleweed|opensuse-leap|opensuse-microos) echo opensuse ;;
        sles|sled) echo sles ;;
        arch) echo 'arch grub' ;;
        artix) echo 'artix grub' ;;
        endeavouros) echo endeavouros ;;
        manjaro) echo manjaro ;;
        cachyos) echo cachyos ;;
        garuda) echo garuda ;;
        *) return 1 ;;
    esac
}

GR_GRUB_DIR="" GR_LEFT=()
# Finds the one ESP directory that is the running distro's GRUB. Returns 3 when
# there is none, 4 when it can't be told with certainty (the reason in GR_ERROR).
_gr_find_grub_dir() {
    local esp="$1" pats name lc p hit="" count=0 d f protected
    GR_GRUB_DIR=""
    pats=$(_gr_dir_patterns "$GR_OS_ID") || { GR_ERROR="this distro ('$GR_OS_ID') isn't one whose GRUB directory this tool can name, so nothing is attributed to it"; return 4; }
    local -a hits=()
    for d in "$esp"/EFI/*/; do
        [[ -d "$d" ]] || continue
        d="${d%/}"; name="${d##*/}"; lc="${name,,}"
        protected=0
        for p in $GR_PROTECTED_DIRS; do [[ "$lc" == "$p" ]] && protected=1; done
        if (( protected )); then continue; fi
        [[ ! -L "$d" ]] || continue
        local match=0
        # shellcheck disable=SC2053  # the patterns are globs on purpose (pop_os*)
        for p in $pats; do [[ "$lc" == $p ]] && match=1; done
        if (( match )); then
            f=$(find "$d" -maxdepth 2 -type f \( -iname 'grub*.efi' -o -iname 'shim*.efi' \) -print -quit 2>/dev/null)
            [[ -n "$f" ]] || continue
            hits+=("EFI/$name"); count=$((count + 1))
        else
            f=$(find "$d" -maxdepth 2 -type f \( -iname 'grub*.efi' -o -iname 'shim*.efi' \) -print -quit 2>/dev/null)
            [[ -z "$f" ]] || GR_LEFT+=("esp_dir|EFI/$name|a loader directory that isn't $GR_OS_ID's")
        fi
    done
    if (( count == 0 )); then GR_ERROR="no GRUB directory for $GR_OS_ID is on the ESP, so there is nothing to remove"; return 3; fi
    if (( count > 1 )); then GR_ERROR="more than one ESP directory could be $GR_OS_ID's GRUB (${hits[*]}); nothing is removed until that is settled by hand"; return 4; fi
    hit="${hits[0]}"
    # A file LamBoot's own manifest lists is never the distro's.
    if _gr_manifest_rows "$esp" 2>/dev/null | awk -F'\t' -v d="$hit/" 'index(tolower($2), tolower(d)) == 1 { found = 1 } END { exit !found }'; then
        GR_ERROR="LamBoot's install manifest lists a file inside $hit, so that directory isn't only GRUB's"
        return 4
    fi
    GR_GRUB_DIR="$hit"
}

# Splits the NVRAM entries into the ones that go (GR_RM_IDX) and the ones that stay.
GR_RM_IDX=() GR_LAMBOOT_ENTRY=""
_gr_attribute_entries() {
    local dir="$1" i lc_dir loader_lc label
    GR_RM_IDX=() GR_LAMBOOT_ENTRY=""
    lc_dir="$(_gr_lc "\\$dir")"; lc_dir="${lc_dir//\//\\}\\"
    for i in "${!GR_NV_NUM[@]}"; do
        loader_lc="$(_gr_lc "${GR_NV_LOADER[$i]}")"; label="${GR_NV_LABEL[$i]}"
        if [[ "$loader_lc" == "$GR_LB_PFX"* ]]; then
            [[ -n "$GR_LAMBOOT_ENTRY" ]] || GR_LAMBOOT_ENTRY="${GR_NV_NUM[$i]}"
            continue
        fi
        if [[ "$loader_lc" == "$lc_dir"* ]]; then
            if [[ "${label,,}" == *lamboot* ]]; then
                GR_LEFT+=("nvram|Boot${GR_NV_NUM[$i]} ${label}|labeled LamBoot, so it is never removed")
            elif [[ "${GR_NV_GUID[$i]}" != "$GR_ESP_PARTUUID" ]]; then
                GR_LEFT+=("nvram|Boot${GR_NV_NUM[$i]} ${label}|on another partition than this ESP")
            else
                GR_RM_IDX+=("$i")
            fi
        elif [[ "$loader_lc" == "$GR_EFI_PFX"* && "$loader_lc" != "$GR_MS_PFX"* && "$loader_lc" != "$GR_BOOT_PFX"* ]]; then
            GR_LEFT+=("nvram|Boot${GR_NV_NUM[$i]} ${label}|points outside $dir, so it isn't attributed to $GR_OS_ID's GRUB")
        fi
    done
}

# _gr_is_kept NAME: shim, MokManager and the fallback program stay in the
# distribution's own directory: they belong to the shim package, which stays, and
# LamBoot's Secure Boot chain takes its shim from there. The CSV beside them goes:
# shim's fallback program reads it and would make the distribution's entry again,
# first in BootOrder, for a GRUB that isn't there.
_gr_is_kept() {
    case "${1,,}" in
        shim*.efi|mm*.efi|mokmanager*.efi|fb*.efi|fallback*.efi) return 0 ;;
    esac
    return 1
}

# _gr_split_dir ESP DIR: GR_RM_FILES and GR_KEPT_FILES, relative to ESP.
GR_RM_FILES=() GR_KEPT_FILES=()
_gr_split_dir() {
    local f
    GR_RM_FILES=() GR_KEPT_FILES=()
    while IFS= read -r -d '' f; do
        if _gr_is_kept "${f##*/}"; then GR_KEPT_FILES+=("$2/$f"); else GR_RM_FILES+=("$2/$f"); fi
    done < <(cd "$1/$2" 2>/dev/null && find . -xdev ! -type d -printf '%P\0' | LC_ALL=C sort -z)
}

# _gr_print_plan: every change the removal would make, one per line.
_gr_print_plan() {
    local i f
    for i in "${GR_RM_IDX[@]}"; do info "would run: efibootmgr -q -B -b ${GR_NV_NUM[$i]}"; done
    for f in "${GR_RM_FILES[@]}"; do info "would remove: $f"; done
    for f in "${GR_KEPT_FILES[@]}"; do info "would keep: $f"; done
    local op
    local again=1
    _gr_entry_again "$GR_ESP" || again=0
    if (( GR_CSV_NEEDED )); then
        if (( again )); then info "would write: $GR_CSV_REL (so shim's fallback program makes LamBoot's entry again)"
        else info "would write: $GR_CSV_REL"; fi
    fi
    for op in "${GR_FB_OPS[@]}"; do
        f="${op#*|}"
        case "$op" in
            put*) info "would write: ${f%%|*} (a copy of ${f#*|})" ;;
            move*) info "would remove: ${f%%|*}" ;;
        esac
    done
    (( again )) || info "$GR_NO_ENTRY_WHY"
    if [[ "$GR_MODE" == disabled ]]; then
        info "GRUB would be disabled, and its packages stay: ${GR_STAY[*]}. Why: $GR_WHY"
    fi
    if (( ${#GR_PKG_NAME[@]} > 0 )); then
        _gr_purge_argv "$GR_FAMILY" "${GR_PKG_NAME[@]}" && info "would run: ${GR_PURGE_ARGV[*]}"
    fi
}

# _gr_entry_again ESP: once the firmware's entries are lost, does shim's fallback
# program make LamBoot's entry again, given \EFI\BOOT as it is after the changes
# in GR_FB_OPS? It runs only where shim is at the fallback path with fb<arch>.efi
# beside it. 1 when not, with the sentence that says so in GR_NO_ENTRY_WHY; that
# layout still boots, so it isn't an error.
GR_NO_ENTRY_WHY=""
_gr_entry_again() {
    local esp="$1" dir="$1/EFI/BOOT" boot file op src="" fb="" kind="" what
    GR_NO_ENTRY_WHY=""
    boot=$(_gr_nocase "$dir" "BOOT${GR_ARCH^^}.EFI") || boot="BOOT${GR_ARCH^^}.EFI"
    file="$dir/$boot"
    for op in "${GR_FB_OPS[@]}"; do
        [[ "$op" != "put|EFI/BOOT/$boot|"* ]] || { src="${op##*|}"; file="$esp/$src"; }
    done
    fb=$(_gr_nocase "$dir" "fb${GR_ARCH}.efi") || fb=""
    if [[ "$src" == "EFI/LamBoot/shim"* ]]; then kind=shim
    elif [[ -f "$file" ]]; then kind=$(_gr_efi_kind "$file"); fi
    [[ "$kind" != other || -z "$fb" ]] || kind=shim
    [[ "$kind" != shim || -z "$fb" ]] || return 0
    case "$kind" in
        lamboot) what="is LamBoot itself, and only shim starts the fallback program" ;;
        shim) what="is shim without fb${GR_ARCH}.efi, the fallback program, beside it" ;;
        grub) what="is GRUB, not shim" ;;
        "") what="isn't there" ;;
        *) what="is another loader, not shim" ;;
    esac
    GR_NO_ENTRY_WHY="if the firmware loses its boot entries, no LamBoot entry is made again: \\EFI\\BOOT\\$boot $what"
    return 1
}

# ── the boot paths that are left ────────────────────────────────────────────
# The firmware may take LamBoot's entry or, with its entries lost, \EFI\BOOT.
# There shim starts fbx64.efi when that is beside it (shim.c, should_use_fallback),
# and fbx64.efi makes entries from the BOOT<arch>.CSV of every directory under
# \EFI except BOOT (fallback.c 16.1, find_boot_options); without it shim loads
# grubx64.efi from \EFI\BOOT.

# _gr_efi_kind FILE: lamboot, shim, grub or other.
_gr_efi_kind() {
    local f="$1" esp="$GR_ESP" o
    for o in "$esp"/EFI/LamBoot/lamboot*.efi "$esp"/EFI/LamBoot/grub*.efi; do
        [[ -f "$o" ]] && cmp -s -- "$f" "$o" && { printf 'lamboot'; return 0; }
    done
    for o in "$esp/${GR_GRUB_DIR:-none}"/grub*.efi; do
        [[ -f "$o" ]] && cmp -s -- "$f" "$o" && { printf 'grub'; return 0; }
    done
    for o in "$esp/${GR_GRUB_DIR:-none}"/shim*.efi; do
        [[ -f "$o" ]] && cmp -s -- "$f" "$o" && { printf 'shim'; return 0; }
    done
    # Shim's revocation data names grub too, so shim is asked for first.
    if grep -aq 'UEFI shim' -- "$f" 2>/dev/null; then printf 'shim'
    elif grep -aqE 'grub,[0-9]+,Free Software Foundation|GNU GRUB' -- "$f" 2>/dev/null; then printf 'grub'
    elif grep -aq 'LamBoot' -- "$f" 2>/dev/null; then printf 'lamboot'
    else printf 'other'; fi
}

# _gr_nocase DIR NAME: the entry of DIR with that name in any case.
_gr_nocase() {
    local f
    for f in "$1"/*; do
        [[ -f "$f" && "$(_gr_lc "${f##*/}")" == "$(_gr_lc "$2")" ]] && { printf '%s' "${f##*/}"; return 0; }
    done
    return 1
}

GR_CSV_REL="" GR_CSV_TEXT="" GR_CSV_NEEDED=0 GR_FB_OPS=()

# _gr_utf16 TEXT: TEXT (ASCII) as the fallback program reads it: UCS-2, little
# endian, with the byte order mark.
_gr_utf16() {
    local t="$1" i
    printf '\377\376'
    for (( i = 0; i < ${#t}; i++ )); do printf '%s\0' "${t:i:1}"; done
}

# _gr_plan_csv ESP: LamBoot's own CSV, naming the loader and label of the entry
# lamboot-install made, so that the fallback program finds that entry again and
# makes no second one.
_gr_plan_csv() {
    local esp="$1" i loader label file arch=X64 have
    GR_CSV_REL="" GR_CSV_TEXT="" GR_CSV_NEEDED=0
    i=$(_gr_nv_index "$GR_LAMBOOT_ENTRY") || { GR_ERROR="LamBoot's firmware entry can't be read"; return 4; }
    loader="${GR_NV_LOADER[$i]}"; label="${GR_NV_LABEL[$i]}"; file="${loader##*\\}"
    have=$(_gr_nocase "$esp/EFI/LamBoot" "$file") \
        || { GR_ERROR="LamBoot's firmware entry starts $loader, which isn't on the ESP, so LamBoot's entry would start nothing"; return 4; }
    if [[ "$(_gr_lc "$file")" == shim* ]] && ! _gr_nocase "$esp/EFI/LamBoot" "grub${GR_ARCH}.efi" >/dev/null; then
        GR_ERROR="LamBoot's firmware entry starts shim, and EFI/LamBoot/grub${GR_ARCH}.efi, which shim loads, is missing; run lamboot-install --update"
        return 4
    fi
    if [[ "$label" == *,* || "$label" == *[!\ -~]* ]]; then
        GR_ERROR="the label of LamBoot's firmware entry can't be written into a CSV: $(terminal_safe "$label")"
        return 4
    fi
    [[ "$GR_ARCH" != aa64 ]] || arch=AA64
    GR_CSV_REL="EFI/LamBoot/BOOT$arch.CSV"
    have=$(_gr_nocase "$esp/EFI/LamBoot" "BOOT$arch.CSV") && GR_CSV_REL="EFI/LamBoot/$have"
    GR_CSV_TEXT="$file,$label,,This is the boot entry for $label"$'\n'
    if [[ ! -f "$esp/$GR_CSV_REL" ]] || ! cmp -s -- "$esp/$GR_CSV_REL" <(_gr_utf16 "$GR_CSV_TEXT"); then GR_CSV_NEEDED=1; fi
}

# _gr_fb_op put|move DEST [SOURCE]: one change to \EFI\BOOT, paths ESP-relative.
_gr_fb_op() { GR_FB_OPS+=("$1|$2|${3:-}"); }

# _gr_plan_fallback ESP: what \EFI\BOOT needs so that it still starts this system
# without GRUB. 4 when it would end without a loader and nothing can be put there.
_gr_plan_fallback() {
    local esp="$1" dir="$1/EFI/BOOT" boot="" bkind="" fb="" second="" name n kind rel stage shimsrc=""
    GR_FB_OPS=()
    stage="EFI/LamBoot/grub${GR_ARCH}.efi"
    [[ -f "$esp/$stage" ]] || stage="$GR_LAMBOOT_BIN"
    [[ -f "$esp/EFI/LamBoot/shim${GR_ARCH}.efi" ]] && shimsrc="EFI/LamBoot/shim${GR_ARCH}.efi"
    name=$(_gr_nocase "$dir" "BOOT${GR_ARCH^^}.EFI") && boot="$name"
    fb=$(_gr_nocase "$dir" "fb${GR_ARCH}.efi") || fb=""
    if [[ -n "$boot" ]]; then
        bkind=$(_gr_efi_kind "$dir/$boot")
        # Only shim starts the fallback program.
        [[ "$bkind" != other || -z "$fb" ]] || bkind=shim
    else
        boot="BOOT${GR_ARCH^^}.EFI"
    fi
    local -a seconds=("grub${GR_ARCH}.efi")
    { [[ "$GR_FAMILY" == zypper ]] || _gr_nocase "$dir" grub.efi >/dev/null; } && seconds+=(grub.efi)

    case "$bkind" in
        ""|grub)
            # Nothing there, or GRUB itself, which finds no configuration afterwards.
            if [[ -n "$shimsrc" && "$stage" != "$GR_LAMBOOT_BIN" ]]; then
                _gr_fb_op put "EFI/BOOT/$boot" "$shimsrc"
                for n in "${seconds[@]}"; do
                    second=$(_gr_nocase "$dir" "$n") || second="$n"
                    _gr_fb_op put "EFI/BOOT/$second" "$stage"
                done
            else
                _gr_fb_op put "EFI/BOOT/$boot" "$GR_LAMBOOT_BIN"
            fi ;;
        shim)
            GR_LEFT+=("esp_file|EFI/BOOT/$boot|shim at the firmware fallback path stays")
            for n in "${seconds[@]}"; do
                if second=$(_gr_nocase "$dir" "$n"); then
                    [[ "$(_gr_efi_kind "$dir/$second")" != grub ]] || _gr_fb_op put "EFI/BOOT/$second" "$stage"
                elif [[ -z "$fb" ]]; then
                    _gr_fb_op put "EFI/BOOT/$n" "$stage"
                fi
            done ;;
        other) GR_LEFT+=("esp_file|EFI/BOOT/$boot|the firmware fallback is another loader; it is left as it is") ;;
    esac
    # Any other GRUB there, and the configuration it reads, goes with GRUB.
    local moved=0 op done_
    for name in "$dir"/*; do
        [[ -f "$name" ]] || continue
        rel="EFI/BOOT/${name##*/}"; done_=0
        for op in "${GR_FB_OPS[@]}"; do [[ "$op" != "put|$rel|"* ]] || { done_=1; moved=1; }; done
        (( done_ == 0 )) || continue
        [[ "$(_gr_lc "${name##*/}")" == *.efi && "$bkind" != other ]] || continue
        kind=$(_gr_efi_kind "$name")
        [[ "$kind" != grub ]] || { _gr_fb_op move "$rel"; moved=1; }
    done
    if (( moved )) && name=$(_gr_nocase "$dir" grub.cfg); then _gr_fb_op move "EFI/BOOT/$name"; fi
    local src
    for op in "${GR_FB_OPS[@]}"; do
        src="${op##*|}"
        [[ -z "$src" || -s "$esp/$src" ]] || { GR_ERROR="the firmware fallback path would be left without a loader: $src, which it needs, is missing from the ESP"; return 4; }
    done
}

# ── everything the removal needs to know, resolved once ─────────────────────

GR_FAMILY="" GR_ESP=""
# _gr_resolve ESP: distro, family, tools, ESP identity, LamBoot, the GRUB
# directory, entries, packages, and a clean purge simulation. 0 or a refusal code.
# With "nolamboot" (the preflight) the checks that need LamBoot installed are left out.
_gr_resolve() {
    local esp="$1" need="${2:-}" t rc
    GR_ERROR="" GR_LEFT=() GR_ESP="$esp"
    [[ -d "$esp" ]] || { GR_ERROR="the ESP '$esp' isn't a directory"; return 4; }
    if [[ -e "$(_gr_p /etc/kernel/proxmox-boot-uuids)" ]]; then
        GR_ERROR="this host uses proxmox-boot-tool, which keeps GRUB on purpose; removing it here is refused, because it isn't proven which packages such a host can lose"
        return 4
    fi
    _gr_read_osrelease || { GR_ERROR="can't read the distro from /etc/os-release, so the running distro's GRUB can't be told from another's"; return 4; }
    GR_FAMILY=$(_gr_family "$GR_OS_ID" "$GR_OS_LIKE") || { GR_ERROR="the distro '$GR_OS_ID' has no package family this tool knows, so its GRUB can't be removed safely"; return 4; }
    for t in efibootmgr timeout sha256sum findmnt lsblk "$(_gr_family_tool "$GR_FAMILY")"; do
        command -v "$t" >/dev/null 2>&1 || { GR_ERROR="$t is needed and isn't installed"; return 7; }
    done
    _gr_find_inspect "$esp" || { GR_ERROR="lamboot-inspect is needed for the boot proof, and no usable copy was found: $GR_INSPECT_WHY. Install the lamboot-tools package, which carries one"; return 7; }
    _gr_esp_identity "$esp" || return 4
    if [[ "$need" != nolamboot ]]; then
        _gr_lamboot_binary "$esp" || { GR_ERROR="LamBoot isn't installed on $esp (no EFI/LamBoot/lambootx64.efi); install it first"; return 4; }
        [[ -r "$esp/EFI/LamBoot/.install-manifest" ]] || { GR_ERROR="LamBoot's install manifest ($esp/EFI/LamBoot/.install-manifest) is missing; run lamboot-install --update first"; return 4; }
    fi
    _gr_nvram_load || return 4
    _gr_find_grub_dir "$esp"; rc=$?
    (( rc == 0 )) || return "$rc"
    GR_ARCH=x64
    [[ "$GR_LAMBOOT_BIN" != *aa64.efi ]] || GR_ARCH=aa64
    _gr_attribute_entries "$GR_GRUB_DIR"
    [[ "$need" == nolamboot || -n "$GR_LAMBOOT_ENTRY" ]] || { GR_ERROR="no firmware boot entry starts LamBoot (\\EFI\\LamBoot\\...), so a boot can't be proven; run lamboot-install first"; return 4; }
    _gr_split_dir "$esp" "$GR_GRUB_DIR"
    GR_FB_OPS=() GR_CSV_REL="" GR_CSV_NEEDED=0
    if [[ "$need" != nolamboot ]]; then
        _gr_plan_csv "$esp" || return 4
        _gr_plan_fallback "$esp" || return 4
    fi
    _gr_resolve_packages "$GR_FAMILY"
    GR_MODE=removed GR_WHY="" GR_STAY=() GR_STAY_VER=()
    if (( ${#GR_PKG_NAME[@]} > 0 )) && ! _gr_simulate_purge "$GR_FAMILY" "${GR_PKG_NAME[@]}"; then
        (( GR_SIM_DEPENDS )) || return 4
        _gr_disable "$GR_ERROR"
    fi
    # After a removal the directory stays for its shim files; that is not a GRUB.
    if (( ${#GR_RM_FILES[@]} == 0 && ${#GR_RM_IDX[@]} == 0 && ${#GR_PKG_NAME[@]} == 0 && ${#GR_FB_OPS[@]} == 0 && GR_CSV_NEEDED == 0 )); then
        if [[ "$GR_MODE" == disabled ]]; then
            GR_ERROR="GRUB is already disabled: $GR_GRUB_DIR holds only shim files and no GRUB entry is left, so there is nothing to do (packages that stay: ${GR_STAY[*]})"
        else
            GR_ERROR="$GR_GRUB_DIR holds only shim files, and no GRUB entry or package is left, so there is nothing to remove"
        fi
        return 3
    fi
    local f
    for f in "${GR_KEPT_FILES[@]}"; do GR_LEFT+=("esp_file|$f|shim, MokManager and fallback files are kept"); done
    for f in "${GR_STAY[@]}"; do GR_LEFT+=("package|$f|$GR_WHY"); done
    return 0
}

# ── which lamboot-inspect judges the boot ───────────────────────────────────

# Where the engine is installed: the toolkit's lamboot-inspect is beside it.
_GR_ENGINE_DIR=$(cd "$(dirname -- "${BASH_SOURCE[0]}")" 2>/dev/null && pwd)

# The copies to try, by full path and never through PATH, which at boot is
# systemd's and can hold any older copy: the toolkit's own (installed, or in a
# source tree), then the packaged and locally installed ones, which the
# single-file lamboot-migrate has to rely on.
_gr_inspect_candidates() {
    if [[ $EUID -ne 0 && -n "${LAMBOOT_GRUB_INSPECT:-}" ]]; then
        printf '%s\n' "$LAMBOOT_GRUB_INSPECT"
        return 0
    fi
    printf '%s\n' "$_GR_ENGINE_DIR/lamboot-inspect" "$_GR_ENGINE_DIR/../tools/lamboot-inspect" \
        /usr/lib/lamboot-tools/lamboot-inspect /usr/local/lib/lamboot-tools/lamboot-inspect \
        /usr/share/lamboot/lamboot-inspect /usr/local/share/lamboot/lamboot-inspect
}

# The copy that runs is the one asked for: no hand-over to another installed one.
_gr_inspect() { LAMBOOT_INSPECT_NO_HANDOVER=1 _gr_run "$GR_TIMEOUT" "$@"; }

GR_INSPECT="" GR_INSPECT_VERSION="" GR_INSPECT_WHY=""
# _gr_find_inspect ESP: the first copy that can run the proof's own command, in
# GR_INSPECT. A version number doesn't tell: LamBoot's released 0.17.1 has no
# --esp on diagnose and the toolkit's 0.17.1 has. So the command is run, and a
# copy that can't parse it or can't start is passed over, with why in
# GR_INSPECT_WHY. What it concludes about this boot doesn't matter here.
_gr_find_inspect() {
    local esp="$1" p out rc
    GR_INSPECT="" GR_INSPECT_VERSION="" GR_INSPECT_WHY=""
    while IFS= read -r p; do
        [[ -f "$p" && -x "$p" ]] || continue
        if [[ $EUID -eq 0 ]] && ! lamboot_path_trusted "$p" strict; then
            GR_INSPECT_WHY+="${GR_INSPECT_WHY:+; }$p can be changed by a user who isn't root"
            continue
        fi
        rc=0
        out=$(_gr_inspect "$p" diagnose --strict --quiet --esp "$esp" 2>&1) || rc=$?
        if (( rc == 124 || rc == 137 )); then
            GR_INSPECT_WHY+="${GR_INSPECT_WHY:+; }$p did not answer within $GR_TIMEOUT seconds"
            continue
        fi
        if (( rc == 126 || rc == 127 )) || [[ "$out" == *"unrecognized arguments"* \
            || "$out" == *"invalid choice"* || "$out" == *"could not load lamboot_inspect"* || "$out" == *"requires Python"* ]]; then
            GR_INSPECT_WHY+="${GR_INSPECT_WHY:+; }$p can't run 'diagnose --strict --quiet --esp' (exit $rc: $(_gr_pkg_said "$out"))"
            continue
        fi
        GR_INSPECT="$p"
        GR_INSPECT_VERSION=$(_gr_inspect "$p" --version 2>/dev/null | head -n1)
        GR_INSPECT_VERSION="$(terminal_safe "${GR_INSPECT_VERSION:-version unknown}")"
        return 0
    done < <(_gr_inspect_candidates)
    [[ -n "$GR_INSPECT_WHY" ]] || GR_INSPECT_WHY="none is installed"
    return 1
}

# ── the proofs ──────────────────────────────────────────────────────────────

GR_P_OK=() GR_P_DETAIL=() GR_PROOF_FAILED="" GR_PROOF_REASON=""
# _gr_eval_proofs ESP INIT: fills GR_P_OK[1..5] (yes, no, na) and GR_P_DETAIL[1..5].
_gr_eval_proofs() {
    local esp="$1" init="${2:-systemd}" f info st cnt line rc idx loader lc fb binsha
    GR_P_OK=() GR_P_DETAIL=() GR_PROOF_FAILED="" GR_PROOF_REASON=""

    if lamboot_booted_this_boot "$GR_EFIVARS"; then GR_P_OK[1]=yes; else GR_P_OK[1]=no; fi
    GR_P_DETAIL[1]="$LAMBOOT_BOOT_WHY"

    GR_P_OK[2]=no
    if ! _gr_nvram_load; then
        GR_P_DETAIL[2]="$GR_ERROR"
    elif [[ -z "$GR_NV_CURRENT" ]] || ! idx=$(_gr_nv_index "$GR_NV_CURRENT"); then
        GR_P_DETAIL[2]="BootCurrent is missing or names no entry, so the loader of this boot is unknown"
    else
        loader="${GR_NV_LOADER[$idx]}"; lc=$(_gr_lc "$loader")
        if [[ "$lc" == "$GR_LB_PFX"* ]]; then
            GR_P_OK[2]=yes; GR_P_DETAIL[2]="BootCurrent $GR_NV_CURRENT (${GR_NV_LABEL[$idx]}) starts $loader"
        elif [[ "$lc" == "$GR_BOOT_PFX"boot*.efi ]]; then
            fb="$esp/EFI/BOOT/${loader##*\\}"
            binsha=$(_gr_sha "$fb") || binsha=""
            if [[ -n "$binsha" && ( "$binsha" == "$(_gr_sha "$esp/EFI/LamBoot/lambootx64.efi")" || "$binsha" == "$(_gr_sha "$esp/EFI/LamBoot/shimx64.efi")" ) ]]; then
                GR_P_OK[2]=yes; GR_P_DETAIL[2]="BootCurrent $GR_NV_CURRENT is the firmware fallback $loader, whose bytes are LamBoot's"
            else
                GR_P_DETAIL[2]="BootCurrent $GR_NV_CURRENT is the firmware fallback $loader, and its bytes are not LamBoot's"
            fi
        else
            GR_P_DETAIL[2]="BootCurrent $GR_NV_CURRENT (${GR_NV_LABEL[$idx]}) started $loader, not LamBoot"
        fi
    fi

    if [[ "$init" == openrc ]]; then
        GR_P_OK[3]=na; GR_P_DETAIL[3]="not checked: lamboot-mark-success is a systemd unit, so LamBootState never reaches BootedOK on this init"
    else
        st=$(lamboot_boot_state) || st=""
        cnt=$(lamboot_crash_count) || cnt=""
        if [[ -z "$st" || -z "$cnt" ]]; then
            GR_P_OK[3]=no; GR_P_DETAIL[3]="LamBootState or LamBootCrashCount can't be read"
        elif [[ "$st" == "2 BootedOK" && "$cnt" == 0 ]]; then
            GR_P_OK[3]=yes; GR_P_DETAIL[3]="LamBootState is BootedOK and the crash count is 0"
        else
            GR_P_OK[3]=no; GR_P_DETAIL[3]="LamBootState is ${st#* } and the crash count is $cnt"
        fi
    fi

    if ! _gr_find_inspect "$esp"; then
        GR_P_OK[4]=no; GR_P_DETAIL[4]="no usable lamboot-inspect: $GR_INSPECT_WHY"
    else
        line=$(_gr_inspect "$GR_INSPECT" diagnose --strict --quiet --esp "$esp" 2>/dev/null); rc=$?
        if (( rc == 124 || rc == 137 )); then GR_P_OK[4]=no; GR_P_DETAIL[4]="lamboot-inspect did not answer within $GR_TIMEOUT seconds"
        elif (( rc == 3 )); then GR_P_OK[4]=no; GR_P_DETAIL[4]="lamboot-inspect found no trust log to judge"
        elif (( rc != 0 )); then GR_P_OK[4]=no; GR_P_DETAIL[4]="lamboot-inspect diagnose --strict exited $rc"
        elif [[ "$line" =~ kernel_sha256=([0-9a-f]{12}) ]]; then GR_P_OK[4]=yes; GR_P_DETAIL[4]="lamboot-inspect exit 0, kernel ${BASH_REMATCH[1]}"
        else GR_P_OK[4]=no; GR_P_DETAIL[4]="lamboot-inspect exit 0 but the trust log names no kernel start"; fi
        GR_P_DETAIL[4]+=" ($GR_INSPECT, $GR_INSPECT_VERSION)"
    fi

    GR_P_OK[5]=no
    local bin="${GR_ARMED_BIN:-}" want sum mrow first fidx fl
    if [[ -z "$bin" ]] || ! [[ -f "$esp/$bin" ]]; then
        GR_P_DETAIL[5]="the LamBoot binary ${bin:-EFI/LamBoot/lambootx64.efi} is not on the ESP"
    else
        sum=$(_gr_sha "$esp/$bin") || sum=""
        mrow=$(_gr_manifest_hash "$esp" "$bin")
        if [[ -z "$sum" || ( "$sum" != "${GR_ARMED_SHA:-}" && "$sum" != "$mrow" ) ]]; then
            GR_P_DETAIL[5]="the LamBoot binary on the ESP has a hash neither the armed state nor the install manifest records"
        else
            fl=$(_gr_manifest_rows "$esp" | awk -F'\t' 'tolower($2) ~ /^efi\/boot\/boot/ { print $1 "\t" $2; exit }')
            if [[ -n "$fl" && "$(_gr_sha "$esp/${fl#*$'\t'}")" != "${fl%%$'\t'*}" ]]; then
                GR_P_DETAIL[5]="the firmware fallback ${fl#*$'\t'} that LamBoot owns doesn't match the install manifest"
            else
                first="${GR_NV_ORDER%%,*}"
                if [[ -z "$first" ]] || ! fidx=$(_gr_nv_index "$first"); then
                    GR_P_DETAIL[5]="BootOrder is empty or names an entry that doesn't exist"
                elif [[ "$(_gr_lc "${GR_NV_LOADER[$fidx]}")" != "$GR_LB_PFX"* ]]; then
                    GR_P_DETAIL[5]="the first BootOrder entry (Boot$first) is not LamBoot's"
                else
                    GR_P_OK[5]=yes; GR_P_DETAIL[5]="LamBoot binary and fallback intact, Boot$first first in BootOrder"
                fi
            fi
        fi
    fi

    local i
    for i in 1 2 3 4 5; do
        if [[ "${GR_P_OK[$i]}" == no ]]; then GR_PROOF_FAILED="P$i"; GR_PROOF_REASON="${GR_P_DETAIL[$i]}"; return 1; fi
    done
    return 0
}

_gr_proofs_json() {
    local i out="" ok
    for i in 1 2 3 4 5; do
        ok="${GR_P_OK[$i]:-no}"
        out+="${out:+,}\"P$i\":{\"result\":\"$ok\",\"detail\":$(_gr_jstr "${GR_P_DETAIL[$i]:-not evaluated}")}"
    done
    printf '{%s}' "$out"
}

# ── state files ─────────────────────────────────────────────────────────────

# _gr_emit KEY RAWJSON ...: one object, one key per line (the layout _gr_jget reads).
_gr_emit() {
    local first=1
    printf '{\n'
    while (( $# >= 2 )); do
        (( first )) || printf ',\n'
        first=0
        printf '  "%s": %s' "$1" "$2"
        shift 2
    done
    printf '\n}\n'
}

# _gr_arr: stdin lines (JSON elements) as a multi-line array value.
_gr_arr() {
    local body
    body=$(_gr_join_lines)
    if [[ -n "$body" ]]; then printf '[\n%s\n  ]' "$body"; else printf '[\n  ]'; fi
}

_gr_entry_json() {
    local i="$1"
    local options=""
    load_option_split "$(boot_load_option "${GR_NV_NUM[$i]}")" && options="$LO_DATA"
    printf '{"number":%s,"label":%s,"active":%s,"loader":%s,"partuuid":%s,"partno":%s,"options":%s}' \
        "$(_gr_jstr "${GR_NV_NUM[$i]}")" "$(_gr_jstr "${GR_NV_LABEL[$i]}")" "${GR_NV_ACTIVE[$i]}" \
        "$(_gr_jstr "${GR_NV_LOADER[$i]}")" "$(_gr_jstr "${GR_NV_GUID[$i]}")" "${GR_NV_PARTNO[$i]:-0}" "$(_gr_jstr "$options")"
}

# _gr_same_entry INDEX LOADER PARTUUID OPTIONS: whether that entry of the
# firmware's starts the same thing. The number doesn't say.
_gr_same_entry() {
    local i="$1" now=""
    [[ "$(_gr_lc "${GR_NV_LOADER[$i]}")" == "$(_gr_lc "$2")" ]] || return 1
    [[ -z "$3" || -z "${GR_NV_GUID[$i]}" || "${GR_NV_GUID[$i]}" == "$(_gr_lc "$3")" ]] || return 1
    load_option_split "$(boot_load_option "${GR_NV_NUM[$i]}")" || return 0
    now="$LO_DATA"
    [[ "$now" == "$4" ]]
}

# _gr_restore_entries DISK PART ENTRY-JSON...: bring the removed firmware
# entries back with their options, under their own numbers where those are
# free. GR_AS maps each saved number to the one the entry has now. 1 when one
# couldn't be brought back.
declare -A GR_AS=()
_gr_restore_entries() {
    local bdisk="$1" bpart="$2" obj num label loader active guid options i new found claimed=" " partial=0 optfile=""
    shift 2
    GR_AS=()
    for obj in "$@"; do
        num=$(_gr_jfield "$obj" number); loader=$(_gr_jfield "$obj" loader); guid=$(_gr_jfield "$obj" partuuid); options=$(_gr_jfield "$obj" options)
        i=$(_gr_nv_index "$num") && _gr_same_entry "$i" "$loader" "$guid" "$options" && { GR_AS[$num]="$num"; claimed+="$num "; }
    done
    for obj in "$@"; do
        num=$(_gr_jfield "$obj" number); loader=$(_gr_jfield "$obj" loader); label=$(_gr_jfield "$obj" label)
        active=$(_gr_jfield "$obj" active); guid=$(_gr_jfield "$obj" partuuid); options=$(_gr_jfield "$obj" options)
        [[ -z "${GR_AS[$num]:-}" ]] || continue
        found=""
        for i in "${!GR_NV_NUM[@]}"; do
            [[ "$claimed" != *" ${GR_NV_NUM[$i]} "* ]] && _gr_same_entry "$i" "$loader" "$guid" "$options" && { found="${GR_NV_NUM[$i]}"; break; }
        done
        if [[ -n "$found" ]]; then
            GR_AS[$num]="$found"; claimed+="$found "
            info "$label is Boot$found now"
            continue
        fi
        new="$num"
        if _gr_nv_index "$new" >/dev/null || [[ "$claimed" == *" $new "* ]]; then
            local n=0
            while :; do
                printf -v new '%04X' "$n"
                _gr_nv_index "$new" >/dev/null || [[ "$claimed" == *" $new "* || " $* " == *"\"number\":\"$new\""* ]] || break
                n=$((n + 1))
            done
            info "Boot$num is another entry now, so $label comes back as Boot$new"
        fi
        local argv=(efibootmgr -q -c -b "$new" -d "$bdisk" -p "$bpart" -l "$loader" -L "$label")
        if [[ -n "$options" ]]; then
            [[ -n "$optfile" ]] || make_temp_file optfile boot-options || { warn "couldn't make a file for $label's options"; partial=1; continue; }
            write_hex "$options" "$optfile"
            argv+=(--append-binary-args "$optfile")
        fi
        if _gr_run "$GR_TIMEOUT" "${argv[@]}" >/dev/null 2>&1; then
            [[ "$active" == true ]] || _gr_run "$GR_TIMEOUT" efibootmgr -q -b "$new" -A >/dev/null 2>&1 || true
            GR_AS[$num]="$new"; claimed+="$new "
            info "recreated Boot$new ($label)"
        else
            warn "couldn't recreate Boot$new ($label)"; partial=1
        fi
    done
    return "$partial"
}

_gr_pkg_json() { printf '{"name":%s,"version":%s}' "$(_gr_jstr "$1")" "$(_gr_jstr "$2")"; }

_gr_planned_entries_json() { local i; for i in "${GR_RM_IDX[@]}"; do _gr_entry_json "$i"; printf '\n'; done; }
_gr_planned_packages_json() { local j; for j in "${!GR_PKG_NAME[@]}"; do _gr_pkg_json "${GR_PKG_NAME[$j]}" "${GR_PKG_VER[$j]}"; printf '\n'; done; }

_gr_left_json() {
    local item kind what why
    for item in "${GR_LEFT[@]}"; do
        kind="${item%%|*}"; item="${item#*|}"; what="${item%%|*}"; why="${item#*|}"
        printf '{"kind":%s,"item":%s,"reason":%s}\n' "$(_gr_jstr "$kind")" "$(_gr_jstr "$what")" "$(_gr_jstr "$why")"
    done
}

_gr_json_checked() {
    local text="$1" rc=0
    json_valid "$text" || rc=$?
    (( rc != 1 ))
}

# Values the armed state carries, read back at boot.
GR_ARMED_BIN="" GR_ARMED_SHA="" GR_ARMED_INIT="" GR_ARMED_DIR="" GR_ARMED_ESP="" GR_ARMED_BACKUP="" GR_ARMED_BOOT_ID="" GR_ARMED_ENTRIES=() GR_ARMED_PKGS=()
_gr_read_armed() {
    local f="$GR_ARMED" line
    [[ -f "$f" && ! -L "$f" ]] || return 1
    [[ "$(_gr_jget "$f" kind)" == lamboot-remove-grub-armed && "$(_gr_jget "$f" schema)" == 1 ]] || return 1
    GR_ARMED_BIN=$(_gr_jget "$f" lamboot_binary) || return 1
    GR_ARMED_SHA=$(_gr_jget "$f" lamboot_sha256) || return 1
    GR_ARMED_INIT=$(_gr_jget "$f" init) || return 1
    GR_ARMED_DIR=$(_gr_jget "$f" grub_esp_dir) || return 1
    GR_ARMED_ESP=$(_gr_jget "$f" esp) || return 1
    GR_ARMED_BACKUP=$(_gr_jget "$f" backup_dir) || return 1
    GR_ARMED_BOOT_ID=$(_gr_jget "$f" boot_id_at_arming) || return 1
    GR_ARMED_ENTRIES=() GR_ARMED_PKGS=()
    while IFS= read -r line; do [[ -n "$line" ]] && GR_ARMED_ENTRIES+=("$line"); done < <(_gr_jlist "$f" grub_nvram_entries)
    while IFS= read -r line; do [[ -n "$line" ]] && GR_ARMED_PKGS+=("$line"); done < <(_gr_jlist "$f" grub_packages)
    [[ "$GR_ARMED_DIR" =~ ^EFI/[^/]+$ && "$GR_ARMED_INIT" =~ ^(systemd|openrc)$ ]]
}

# _gr_record_attempt OUTCOME MODE [REMOVAL_JSON]: what the last attempt concluded.
_gr_record_attempt() {
    local outcome="$1" mode="$2" removal="${3:-}"
    _gr_state_dir_ready || return 1
    _gr_emit schema 1 kind '"lamboot-remove-grub-attempt"' outcome "$(_gr_jstr "$outcome")" mode "$(_gr_jstr "$mode")" \
        at "$(_gr_jstr "$(_gr_now)")" failed_proof "$(_gr_jstr "${GR_PROOF_FAILED:-}")" \
        reason "$(_gr_jstr "${GR_PROOF_REASON:-$GR_ERROR}")" \
        esp_dir "$(_gr_jstr "${GR_GRUB_DIR:-${GR_ARMED_DIR:-}}")" \
        removal_mode "$(_gr_jstr "${GR_MODE:-}")" mode_reason "$(_gr_jstr "${GR_WHY:-}")" staying_packages "$(_gr_jstr "${GR_STAY[*]:-}")" \
        removal_json "$(_gr_jstr "$removal")" proofs "$(_gr_proofs_json)" | _gr_atomic_write "$GR_ATTEMPT"
}

# ── the one-shot: install and remove ────────────────────────────────────────

_gr_unit_text() {
    local tool="$1" esp="$2"
    cat <<UNIT
[Unit]
Description=Remove the previous bootloader once LamBoot has booted this system
Documentation=man:lamboot-migrate(1)
ConditionFirmware=uefi
ConditionPathExists=$GR_ARMED
RequiresMountsFor=$esp
After=multi-user.target lamboot-mark-success.service
Wants=lamboot-mark-success.service

[Service]
Type=oneshot
# The leading dash keeps a failing step from marking the boot degraded; the
# step itself exits 0 and records its reason in the state directory and journal.
# The first line says so in the journal, as an error, when the program is gone:
# the dash alone would leave that boot silent.
ExecStartPre=-/bin/sh -c 'test -x "$tool" || echo "<3>lamboot-migrate: the armed GRUB removal can not run, because $tool is gone. Nothing is removed and GRUB stays. Install lamboot-migrate again, or cancel with: systemctl disable $GR_UNIT_NAME; rm $GR_ARMED" >&2'
ExecStart=-$tool remove-grub-armed
TimeoutStartSec=20min
Nice=10

[Install]
WantedBy=multi-user.target
UNIT
}

_gr_local_d_text() {
    printf '#!/bin/sh\n# lamboot-migrate to-lamboot --remove-grub: runs once at the end of boot (OpenRC)\n[ -e %s ] || exit 0\nif [ ! -x "%s" ]; then\n    echo "lamboot-migrate: the armed GRUB removal can not run, because %s is gone. GRUB stays. Install lamboot-migrate again, or remove %s and %s" >&2\n    exit 0\nfi\nexec %s remove-grub-armed\n' \
        "$GR_ARMED" "$1" "$1" "$GR_ARMED" "/etc/local.d/$GR_LOCAL_D_NAME" "$1"
}

GR_INIT=""
_gr_detect_init() {
    if [[ -d "$(_gr_p /run/systemd/system)" ]]; then GR_INIT=systemd; return 0; fi
    if [[ -d "$(_gr_p /etc/local.d)" && -e "$(_gr_p /etc/runlevels/default/local)" ]] \
        && { command -v rc-service >/dev/null 2>&1 || command -v openrc >/dev/null 2>&1 || [[ -d "$(_gr_p /etc/runlevels)" ]]; }; then
        GR_INIT=openrc; return 0
    fi
    GR_INIT=""
    return 1
}

_gr_install_oneshot() {
    local tool="$1" esp="$2" unit script
    case "$GR_INIT" in
        systemd)
            unit=$(_gr_p "/etc/systemd/system/$GR_UNIT_NAME")
            _gr_unit_text "$tool" "$esp" | _gr_atomic_write "$unit" || return 1
            chmod 0644 "$unit"
            _gr_run "$GR_TIMEOUT" systemctl daemon-reload >/dev/null 2>&1 || true
            _gr_run "$GR_TIMEOUT" systemctl enable "$GR_UNIT_NAME" >/dev/null 2>&1 || return 1
            _gr_run "$GR_TIMEOUT" systemctl is-enabled "$GR_UNIT_NAME" >/dev/null 2>&1 || return 1 ;;
        openrc)
            script=$(_gr_p "/etc/local.d/$GR_LOCAL_D_NAME")
            _gr_local_d_text "$tool" | _gr_atomic_write "$script" || return 1
            chmod 0755 "$script" ;;
        *) return 1 ;;
    esac
}

_gr_remove_oneshot() {
    local unit script
    unit=$(_gr_p "/etc/systemd/system/$GR_UNIT_NAME")
    script=$(_gr_p "/etc/local.d/$GR_LOCAL_D_NAME")
    if [[ -e "$unit" ]]; then
        _gr_run "$GR_TIMEOUT" systemctl disable "$GR_UNIT_NAME" >/dev/null 2>&1 || true
        rm -f -- "$unit"
        _gr_run "$GR_TIMEOUT" systemctl daemon-reload >/dev/null 2>&1 || true
    fi
    rm -f -- "$script"
}

# ── arm, disarm, status ─────────────────────────────────────────────────────

_gr_find_tool() {
    local want="$1" p
    if [[ -n "$want" ]]; then
        [[ "$want" == /* && -x "$want" ]] || return 1
        printf '%s' "$want"; return 0
    fi
    for p in $GR_DEFAULT_TOOL_PATHS; do [[ -x "$(_gr_p "$p")" ]] && { printf '%s' "$p"; return 0; }; done
    return 1
}

_gr_already_armed() {
    printf 'the removal is already armed (since %s) and runs at the next boot where LamBoot proves itself. To cancel it: lamboot-migrate remove-grub --disarm' \
        "$(_gr_jget "$GR_ARMED" armed_at 2>/dev/null || printf 'an unknown time')"
}

# grub_removal_arm ESP [TOOL_PATH]
# Checks every precondition (root, UEFI, systemd or OpenRC, not a
# proxmox-boot-tool host, not already armed, LamBoot installed with its entry,
# the running distro's GRUB found without doubt, a clean purge simulation), takes
# a verified backup (NVRAM listing, GRUB configuration, and an ESP snapshot),
# writes the armed state atomically, and installs and enables the one-shot. It
# removes nothing. TOOL_PATH is the program the one-shot runs
# (`TOOL_PATH remove-grub-armed`); the default is /usr/bin/lamboot-migrate.
grub_removal_arm() {
    _gr_seams
    local esp="${1:-}" tool_arg="${2:-}" tool rc bdir sha boot_id mf
    GR_ERROR=""
    _gr_is_root || { GR_ERROR="arming the removal needs root"; return 7; }
    [[ -n "$esp" ]] || { GR_ERROR="grub_removal_arm needs the ESP mount point"; return 1; }
    if [[ ! -d /sys/firmware/efi && -z "${GR_ROOT}" && $EUID -eq 0 ]]; then GR_ERROR="this system isn't booted in UEFI mode"; return 6; fi
    if [[ -e "$GR_ARMED" ]]; then GR_ERROR=$(_gr_already_armed); return 3; fi
    [[ ! -e "$GR_EXEC" ]] || { GR_ERROR="an earlier removal was interrupted; see 'remove-grub status' and the archive it names before arming again"; return 4; }
    _gr_detect_init || { GR_ERROR="this system has neither systemd nor an OpenRC 'local' service that runs /etc/local.d scripts, so the one-shot can't be installed; boot LamBoot once, then use the immediate form"; return 6; }
    tool=$(_gr_find_tool "$tool_arg") || { GR_ERROR="can't find the program the one-shot would run (lamboot-migrate); pass its full path"; return 7; }
    _gr_resolve "$esp"; rc=$?
    (( rc == 0 )) || return "$rc"
    _gr_boot_id >/dev/null || { GR_ERROR="can't read this boot's id"; return 7; }
    boot_id=$(_gr_boot_id)

    info "GRUB on $GR_OS_NAME: ESP directory $GR_GRUB_DIR (${#GR_RM_FILES[@]} file(s) to remove, ${#GR_KEPT_FILES[@]} shim file(s) kept), ${#GR_RM_IDX[@]} firmware entr$([[ ${#GR_RM_IDX[@]} -eq 1 ]] && echo y || echo ies), ${#GR_PKG_NAME[@]} package(s): ${GR_PKG_NAME[*]:-none}"
    [[ "$GR_MODE" != disabled ]] || info "GRUB will be disabled, not removed: the packages ${GR_STAY[*]} stay. $GR_WHY"
    if [[ $LAMBOOT_DRY_RUN -eq 1 ]]; then
        _gr_print_plan
        info "dry run: would back up the ESP and the firmware entries, write the armed state, and install $GR_UNIT_NAME; nothing was changed"
        return 0
    fi

    acquire_run_lock "lamboot-migrate --remove-grub"
    _gr_state_dir_ready || { GR_ERROR="can't create the root-only state directory $GR_STATE"; return 1; }
    backup_before_mutation migrate --nvram "$(_gr_p /etc/default/grub)" "$(_gr_p /etc/grub.d)" "$(_gr_p /boot/grub/grub.cfg)"
    bdir="$LAMBOOT_BACKUP_REF"
    [[ -n "$bdir" && -d "$bdir" ]] || { GR_ERROR="the backup directory wasn't made"; return 4; }
    if ! esp_snapshot_save "$esp" "$bdir/esp" >/dev/null || ! esp_snapshot_verify "$bdir/esp" >/dev/null 2>&1; then
        rm -rf --one-file-system -- "$bdir/esp"
        GR_ERROR="the ESP couldn't be saved and verified first, so nothing was armed"
        return 4
    fi
    sha=$(_gr_sha "$esp/$GR_LAMBOOT_BIN") || { GR_ERROR="can't read the LamBoot binary"; return 4; }

    GR_ARMED_BIN="$GR_LAMBOOT_BIN" GR_ARMED_SHA="$sha"
    {
        _gr_emit schema 1 kind '"lamboot-remove-grub-armed"' \
            armed_at "$(_gr_jstr "$(_gr_now)")" armed_by "$(_gr_jstr "lamboot-migrate ${LAMBOOT_TOOL_VERSION:-unknown}")" \
            host "$(_gr_jstr "$(lamboot_hostname)")" boot_id_at_arming "$(_gr_jstr "$boot_id")" \
            init "$(_gr_jstr "$GR_INIT")" tool_path "$(_gr_jstr "$tool")" \
            distro_id "$(_gr_jstr "$GR_OS_ID")" distro_like "$(_gr_jstr "$GR_OS_LIKE")" distro_version "$(_gr_jstr "$GR_OS_VERSION")" \
            family "$(_gr_jstr "$GR_FAMILY")" esp "$(_gr_jstr "$esp")" esp_partuuid "$(_gr_jstr "$GR_ESP_PARTUUID")" \
            esp_disk "$(_gr_jstr "$GR_ESP_DISK")" esp_partno "$GR_ESP_PARTNO" backup_dir "$(_gr_jstr "$bdir")" \
            lamboot_binary "$(_gr_jstr "$GR_LAMBOOT_BIN")" lamboot_sha256 "$(_gr_jstr "$sha")" lamboot_entry "$(_gr_jstr "$GR_LAMBOOT_ENTRY")" \
            grub_esp_dir "$(_gr_jstr "$GR_GRUB_DIR")" \
            removal_mode "$(_gr_jstr "$GR_MODE")" mode_reason "$(_gr_jstr "$GR_WHY")" staying_packages "$(_gr_jstr "${GR_STAY[*]}")" \
            grub_nvram_entries "$(_gr_planned_entries_json | _gr_arr)" grub_packages "$(_gr_planned_packages_json | _gr_arr)" \
            left "$(_gr_left_json | _gr_arr)"
    } > "$GR_STATE/.armed.new" || { GR_ERROR="can't write the armed state"; return 1; }
    mf=$(cat "$GR_STATE/.armed.new"); rm -f -- "$GR_STATE/.armed.new"
    _gr_json_checked "$mf" || { GR_ERROR="the armed state didn't come out as valid JSON; nothing was armed"; return 1; }
    printf '%s\n' "$mf" | _gr_atomic_write "$GR_ARMED" || { GR_ERROR="can't write the armed state"; return 1; }
    if ! _gr_install_oneshot "$tool" "$esp"; then
        rm -f -- "$GR_ARMED"; _gr_remove_oneshot
        GR_ERROR="the one-shot couldn't be installed and enabled, so the removal is not armed"
        return 1
    fi
    # shellcheck disable=SC2034  # read by emit_json for the envelope's backup_dir
    LAMBOOT_JSON_BACKUP_DIR="$bdir"
    local nums="" i
    for i in "${GR_RM_IDX[@]}"; do nums+="${nums:+ }Boot${GR_NV_NUM[$i]}"; done
    if [[ "$GR_MODE" == disabled ]]; then
        success "armed: GRUB is disabled automatically at the first boot where LamBoot proves it booted this system"
        info "it will move the GRUB files in $GR_GRUB_DIR to the backup and remove the firmware entries ${nums:-(none)}; the packages ${GR_STAY[*]} and shim stay"
    else
        success "armed: GRUB is removed automatically at the first boot where LamBoot proves it booted this system"
        info "it will remove the GRUB files in $GR_GRUB_DIR, the firmware entries ${nums:-(none)} and the packages ${GR_PKG_NAME[*]:-(none)}; shim stays"
    fi
    info "if LamBoot doesn't boot cleanly, nothing is removed and the removal disarms itself; see: lamboot-migrate remove-grub status"
    info "to cancel it now: lamboot-migrate remove-grub --disarm. Nothing was removed yet; the backup is in $bdir"
    return 0
}

# grub_removal_preflight ESP: everything that can refuse an arm and doesn't need
# LamBoot installed yet. Changes nothing and prints the plan. 0, or the code the
# arm would return.
grub_removal_preflight() {
    _gr_seams
    local esp="${1:-}" rc
    GR_ERROR=""
    _gr_is_root || { GR_ERROR="checking the removal needs root"; return 7; }
    [[ -n "$esp" ]] || { GR_ERROR="grub_removal_preflight needs the ESP mount point"; return 1; }
    if [[ -e "$GR_ARMED" ]]; then GR_ERROR=$(_gr_already_armed); return 3; fi
    [[ ! -e "$GR_EXEC" ]] || { GR_ERROR="an earlier removal was interrupted; see 'remove-grub status' and the archive it names before arming again"; return 4; }
    _gr_detect_init || { GR_ERROR="this system has neither systemd nor an OpenRC 'local' service that runs /etc/local.d scripts, so the one-shot can't be installed"; return 6; }
    _gr_resolve "$esp" nolamboot; rc=$?
    (( rc == 0 )) || return "$rc"
    _gr_print_plan
}

# grub_removal_disarm: the user cancels an armed removal. Nothing was removed,
# so nothing is restored.
grub_removal_disarm() {
    _gr_seams
    GR_ERROR=""
    _gr_is_root || { GR_ERROR="disarming needs root"; return 7; }
    if [[ ! -e "$GR_ARMED" ]]; then GR_ERROR="the removal isn't armed"; return 3; fi
    if [[ $LAMBOOT_DRY_RUN -eq 1 ]]; then info "dry run: would disarm the removal"; return 0; fi
    _gr_read_armed 2>/dev/null || true
    GR_PROOF_FAILED="" GR_PROOF_REASON="disarmed by the user before the next boot"
    rm -f -- "$GR_ARMED"
    _gr_remove_oneshot
    _gr_record_attempt disarmed_by_user user
    success "disarmed: GRUB stays, nothing was removed"
    return 0
}

# _gr_stale_reason: why the armed removal can't run at the next boot, or nothing.
_gr_stale_reason() {
    local tool init hook
    tool=$(_gr_jget "$GR_ARMED" tool_path) || return 0
    init=$(_gr_jget "$GR_ARMED" init) || return 0
    if [[ ! -x "$tool" && ! -x "$(_gr_p "$tool")" ]]; then
        printf '%s, the program the one-shot runs, is gone or not executable' "$tool"
        return 0
    fi
    case "$init" in
        systemd) hook="/etc/systemd/system/$GR_UNIT_NAME" ;;
        openrc) hook="/etc/local.d/$GR_LOCAL_D_NAME" ;;
        *) return 0 ;;
    esac
    if [[ ! -e "$(_gr_p "$hook")" ]]; then
        printf 'the one-shot %s is gone' "$hook"
    elif [[ "$init" == systemd ]]; then
        case "$(_gr_run "$GR_TIMEOUT" systemctl is-enabled "$GR_UNIT_NAME" 2>/dev/null || true)" in
            disabled|masked*) printf 'the one-shot %s is disabled or masked' "$GR_UNIT_NAME" ;;
        esac
    fi
}

# grub_removal_stale: print why an armed removal can never run, for the warning
# every command gives. 1 when there is nothing to warn about (or not root).
grub_removal_stale() {
    _gr_seams
    _gr_is_root || return 1
    [[ -e "$GR_ARMED" && ! -e "$GR_EXEC" ]] || return 1
    local why
    why=$(_gr_stale_reason)
    [[ -n "$why" ]] && printf '%s' "$why"
}

_gr_status_values() {
    S_STALE="" S_STATE=not_armed S_DETAIL="" S_SINCE="" S_DIR="" S_OUTCOME="" S_PROOF="" S_REASON="" S_REMOVAL="" S_AT="" S_MODE="" S_BACKUP="" S_ENTRIES="" S_PKGS="" S_KIND="" S_WHY="" S_STAY=""
    if [[ -e "$GR_EXEC" ]]; then
        S_STATE=interrupted; S_DETAIL="a removal started and didn't finish; its archive is named in $GR_EXEC"
    elif [[ -e "$GR_ARMED" ]]; then
        if _gr_read_armed; then
            S_KIND=$(_gr_jget "$GR_ARMED" removal_mode); S_WHY=$(_gr_jget "$GR_ARMED" mode_reason); S_STAY=$(_gr_jget "$GR_ARMED" staying_packages)
            S_STATE=armed; S_SINCE=$(_gr_jget "$GR_ARMED" armed_at); S_DIR="$GR_ARMED_DIR"; S_BACKUP="$GR_ARMED_BACKUP"
            S_ENTRIES="${#GR_ARMED_ENTRIES[@]}"; S_PKGS="${#GR_ARMED_PKGS[@]}"
            S_STALE=$(_gr_stale_reason)
        else
            S_STATE=damaged; S_DETAIL="the armed state can't be read; it will be ignored at boot"
        fi
    fi
    if [[ -f "$GR_ATTEMPT" ]]; then
        S_OUTCOME=$(_gr_jget "$GR_ATTEMPT" outcome); S_PROOF=$(_gr_jget "$GR_ATTEMPT" failed_proof); S_REASON=$(_gr_jget "$GR_ATTEMPT" reason)
        S_REMOVAL=$(_gr_jget "$GR_ATTEMPT" removal_json); S_AT=$(_gr_jget "$GR_ATTEMPT" at); S_MODE=$(_gr_jget "$GR_ATTEMPT" mode)
        [[ -n "$S_DIR" ]] || S_DIR=$(_gr_jget "$GR_ATTEMPT" esp_dir)
        if [[ -z "$S_KIND" ]]; then
            S_KIND=$(_gr_jget "$GR_ATTEMPT" removal_mode); S_WHY=$(_gr_jget "$GR_ATTEMPT" mode_reason); S_STAY=$(_gr_jget "$GR_ATTEMPT" staying_packages)
        fi
        if [[ "$S_STATE" == not_armed ]]; then
            case "$S_OUTCOME" in
                removed|partial) S_STATE=removed; [[ "$(_gr_jget "$GR_ATTEMPT" removal_mode)" != disabled ]] || S_STATE=disabled ;;
                disabled) S_STATE=disabled ;;
                rolled_back) S_STATE=rolled_back ;;
                *) S_STATE=disarmed ;;
            esac
        fi
    fi
}

# grub_removal_returned: what a package update or grub-install has put back since
# the last removal or disabling. GR_RETURNED[] gets one item per line, and
# GR_RETURNED_NOBOOT=1 when a boot could end without a loader because of it: the
# distribution's CSV is back without its GRUB while shim's fallback program is at
# \EFI\BOOT. 1 when nothing is on record or nothing came back.
GR_RETURNED=() GR_RETURNED_NOBOOT=0 GR_RETURNED_MODE=""
grub_removal_returned() {
    _gr_seams
    GR_RETURNED=() GR_RETURNED_NOBOOT=0 GR_RETURNED_MODE=""
    local rem esp dir f i lc_dir csv=0 grub=0 n
    [[ -r "$GR_STATE/remove-grub.last" ]] || return 1
    rem=$(< "$GR_STATE/remove-grub.last")
    [[ -f "$rem" && ! -L "$rem" ]] || return 1
    esp=$(_gr_jget "$rem" esp); dir=$(_gr_jget "$rem" esp_dir); GR_RETURNED_MODE=$(_gr_jget "$rem" removal_mode)
    [[ -d "$esp" && "$dir" =~ ^EFI/[^/]+$ ]] || return 1
    if [[ -d "$esp/$dir" ]]; then
        while IFS= read -r -d '' f; do
            _gr_is_kept "${f##*/}" && continue
            GR_RETURNED+=("$dir/$f")
            case "$(_gr_lc "${f##*/}")" in
                boot*.csv) csv=1 ;;
                grub*.efi) grub=1 ;;
            esac
        done < <(cd "$esp/$dir" && find . -xdev -type f -printf '%P\0' | LC_ALL=C sort -z)
    fi
    GR_GRUB_DIR="$dir" GR_ESP="$esp"
    for f in "$esp"/EFI/BOOT/*; do
        [[ -f "$f" && "$(_gr_lc "${f##*/}")" == *.efi ]] || continue
        [[ "$(_gr_efi_kind "$f")" != grub ]] || GR_RETURNED+=("EFI/BOOT/${f##*/}")
    done
    if _gr_nvram_load; then
        lc_dir=$(_gr_lc "\\${dir//\//\\}\\")
        for i in "${!GR_NV_NUM[@]}"; do
            [[ "$(_gr_lc "${GR_NV_LOADER[$i]}")" != "$lc_dir"* ]] || GR_RETURNED+=("firmware entry Boot${GR_NV_NUM[$i]} ${GR_NV_LABEL[$i]}")
        done
    fi
    if (( csv && ! grub )); then
        for f in "$esp"/EFI/BOOT/*; do
            n=$(_gr_lc "${f##*/}")
            [[ "$n" != fbx64.efi && "$n" != fbaa64.efi ]] || GR_RETURNED_NOBOOT=1
        done
    fi
    (( ${#GR_RETURNED[@]} > 0 ))
}

_gr_print_returned() {
    local f
    grub_removal_returned || return 0
    printf '  BACK since then (a package update or grub-install put them there):\n'
    for f in "${GR_RETURNED[@]}"; do printf '    %s\n' "$f"; done
    (( GR_RETURNED_NOBOOT == 0 )) || printf '  With the CSV back and no GRUB, losing the firmware entries could leave this system unable to boot.\n'
    printf '  Run the removal again: sudo lamboot-migrate to-lamboot --remove-grub\n'
}

# grub_removal_status: readable text on stdout. Needs root (the state is root-only).
# _gr_status_entry_again: the same for status, after _gr_status_values: the ESP
# as it is, with an armed removal's changes to \EFI\BOOT still to come. Called in a
# subshell, because it fills the plan's variables.
_gr_status_entry_again() {
    local esp csv
    if [[ "$S_STATE" == armed ]]; then esp="$GR_ARMED_ESP"; else esp=$(_gr_jget "$S_REMOVAL" esp); fi
    [[ -d "$esp" ]] && _gr_lamboot_binary "$esp" || return 0
    GR_ESP="$esp" GR_GRUB_DIR="$S_DIR" GR_ARCH=x64 GR_FB_OPS=() GR_LEFT=()
    [[ "$GR_LAMBOOT_BIN" != *aa64.efi ]] || GR_ARCH=aa64
    if [[ "$S_STATE" == armed ]]; then
        _gr_read_osrelease && GR_FAMILY=$(_gr_family "$GR_OS_ID" "$GR_OS_LIKE") || return 0
        _gr_plan_fallback "$esp" || return 0
    else
        csv=$(_gr_nocase "$esp/EFI/LamBoot" "BOOT${GR_ARCH^^}.CSV") || csv=$(_gr_nocase "$esp/EFI/LamBoot" "BOOTX64.CSV") || return 0
    fi
    if _gr_entry_again "$esp"; then
        printf "  If the firmware loses its boot entries, shim's fallback program makes LamBoot's entry again.\n"
    else
        printf '  %s\n' "${GR_NO_ENTRY_WHY^}"
    fi
}

grub_removal_status() {
    _gr_seams
    GR_ERROR=""
    _gr_is_root || { GR_ERROR="the removal state is readable by root only"; return 7; }
    _gr_status_values
    case "$S_STATE" in
        not_armed) printf 'GRUB removal: not armed\n' ;;
        armed)
            printf 'GRUB removal: armed since %s\n' "$S_SINCE"
            printf '  %s at the first boot where LamBoot proves it booted this system: %s, %s firmware entr%s, %s package(s)\n' \
                "$([[ "$S_KIND" == disabled ]] && echo 'Disables GRUB' || echo Removes)" \
                "$S_DIR" "$S_ENTRIES" "$([[ "$S_ENTRIES" == 1 ]] && echo y || echo ies)" "$S_PKGS"
            [[ "$S_KIND" != disabled ]] || printf '  Packages that stay: %s\n  Why: %s\n' "$S_STAY" "$S_WHY"
            [[ -z "$S_STALE" ]] || printf '  STALE, it can not run: %s. Cancel it, then arm it again.\n' "$S_STALE"
            (_gr_status_entry_again)
            printf '  Backup: %s\n  Cancel it with: lamboot-migrate remove-grub --disarm\n' "$S_BACKUP" ;;
        disarmed)
            printf 'GRUB removal: disarmed (%s) at %s\n' "${S_OUTCOME//_/ }" "$S_AT"
            [[ -z "$S_PROOF" ]] || printf '  Failed proof: %s: %s\n' "$S_PROOF" "$S_REASON"
            [[ -n "$S_PROOF" || -z "$S_REASON" ]] || printf '  Reason: %s\n' "$S_REASON"
            printf '  GRUB, its packages, its ESP directory and its firmware entries are untouched. Arm again on purpose after fixing the cause.\n' ;;
        disabled)
            printf 'GRUB: disabled%s at %s (%s)\n' "$([[ "$S_OUTCOME" != partial ]] || echo ' only in part')" "$S_AT" "${S_MODE//_/ }"
            printf '  Moved from the ESP to the backup: %s\n  Packages that stay: %s\n  Why: %s\n' "$S_DIR" "$S_STAY" "$S_WHY"
            printf '  Record: %s\n  Put it back with: lamboot-migrate remove-grub rollback\n' "$S_REMOVAL"
            (_gr_status_entry_again)
            _gr_print_returned ;;
        removed)
            printf 'GRUB removal: %s at %s (%s)\n' "$S_OUTCOME" "$S_AT" "${S_MODE//_/ }"
            printf '  Removed from the ESP: %s\n  Record: %s\n  Put it back with: lamboot-migrate remove-grub rollback\n' "$S_DIR" "$S_REMOVAL"
            (_gr_status_entry_again)
            _gr_print_returned ;;
        rolled_back) printf 'GRUB removal: rolled back at %s\n  Record: %s\n' "$S_AT" "$S_REMOVAL" ;;
        interrupted) printf 'GRUB removal: interrupted\n  %s\n' "$S_DETAIL" ;;
        damaged) printf 'GRUB removal: unreadable armed state\n  %s\n' "$S_DETAIL" ;;
    esac
    # A later arm that was refused or disarmed doesn't end an earlier removal.
    [[ "$S_STATE" != disarmed && "$S_STATE" != armed ]] || _gr_print_returned
    return 0
}

grub_removal_status_json() {
    _gr_seams
    GR_ERROR=""
    _gr_is_root || { GR_ERROR="the removal state is readable by root only"; return 7; }
    _gr_status_values
    local pe=null
    [[ -z "$S_ENTRIES" ]] || pe="$S_ENTRIES"
    _gr_emit schema 1 state "$(_gr_jstr "$S_STATE")" armed_since "$(_gr_jstr "$S_SINCE")" esp_dir "$(_gr_jstr "$S_DIR")" \
        armed_entries "$pe" armed_packages "${S_PKGS:-null}" backup_dir "$(_gr_jstr "$S_BACKUP")" \
        last_outcome "$(_gr_jstr "$S_OUTCOME")" last_mode "$(_gr_jstr "$S_MODE")" last_at "$(_gr_jstr "$S_AT")" \
        failed_proof "$(_gr_jstr "$S_PROOF")" reason "$(_gr_jstr "$S_REASON")" removal_json "$(_gr_jstr "$S_REMOVAL")" \
        detail "$(_gr_jstr "$S_DETAIL")" stale "$(_gr_jstr "$S_STALE")" \
        removal_mode "$(_gr_jstr "$S_KIND")" mode_reason "$(_gr_jstr "$S_WHY")" staying_packages "$(_gr_jstr "$S_STAY")" \
        returned "$(grub_removal_returned; printf '%s\n' "${GR_RETURNED[@]}" | awk 'NF' | while IFS= read -r line; do _gr_jstr "$line"; printf '\n'; done | _gr_arr)"
}

# ── the archive and the removal ─────────────────────────────────────────────

GR_ARCHIVE="" GR_STARTED="" GR_STEPS=() GR_DONE_ENTRIES=() GR_DONE_PKGS=() GR_DONE_FILES=() GR_DONE_DIR=""
GR_ADDED=() GR_REPLACED=() GR_ARCH=x64

# _gr_changed_paths ESP: the files outside GRUB's directory that are about to be
# overwritten or removed, so the archive holds them too.
_gr_changed_paths() {
    local op rel
    for op in "${GR_FB_OPS[@]}"; do
        rel="${op#*|}"; rel="${rel%%|*}"
        [[ ! -f "$1/$rel" ]] || printf '%s\n' "$rel"
    done
    (( GR_CSV_NEEDED == 0 )) || [[ ! -f "$1/$GR_CSV_REL" ]] || printf '%s\n' "$GR_CSV_REL"
}

_gr_stage_changed() {
    local esp="$1" stage="$2" rel
    while IFS= read -r rel; do
        mkdir -p -- "$stage/${rel%/*}" && cp -- "$esp/$rel" "$stage/$rel" && cmp -s -- "$esp/$rel" "$stage/$rel" || return 1
    done < <(_gr_changed_paths "$esp")
}

# _gr_archive ESP BACKUP_DIR: everything a rollback needs, written and verified
# before the first deletion. The ESP directory goes through the snapshot library
# (staged, so a restore writes only the removed files and can't revert anything
# else on the ESP). Sets GR_ARCHIVE.
_gr_archive() {
    local esp="$1" bdir="$2" n=0 arch stage i j
    GR_ARCHIVE=""
    [[ -d "$bdir" && ! -L "$bdir" ]] || { GR_ERROR="the backup directory $bdir is gone, so nothing was removed"; return 4; }
    arch="$bdir/grub-removal"
    while [[ -e "$arch" ]]; do n=$((n + 1)); arch="$bdir/grub-removal.$n"; done
    ( umask 077; mkdir -m 0700 -- "$arch" ) || { GR_ERROR="can't create $arch"; return 4; }
    GR_ARCHIVE="$arch"
    make_temp_dir stage grubstage || { GR_ERROR="can't make a staging directory"; rm -rf --one-file-system -- "$arch"; return 4; }
    mkdir -p -- "$stage/EFI"
    if ! _gr_stage_changed "$esp" "$stage" 2>/dev/null; then
        GR_ERROR="the files the removal changes outside $GR_GRUB_DIR couldn't be copied exactly, so nothing was removed"
        rm -rf --one-file-system -- "$arch"; return 4
    fi
    if ! cp -a -- "$esp/$GR_GRUB_DIR" "$stage/EFI/" 2>/dev/null || ! diff -r -- "$esp/$GR_GRUB_DIR" "$stage/$GR_GRUB_DIR" >/dev/null 2>&1; then
        GR_ERROR="the GRUB directory couldn't be copied exactly, so nothing was removed"
        rm -rf --one-file-system -- "$arch"; return 4
    fi
    if ! esp_snapshot_save "$stage" "$arch/esp" >/dev/null || ! esp_snapshot_verify "$arch/esp" >/dev/null 2>&1; then
        GR_ERROR="the GRUB directory couldn't be archived and verified, so nothing was removed"
        rm -rf --one-file-system -- "$arch"; return 4
    fi
    {
        printf '%s\n' "$GR_NV_RAW" > "$arch/nvram.before.txt"
        for j in "${!GR_PKG_NAME[@]}"; do printf '%s %s %s\n' "$GR_FAMILY" "${GR_PKG_NAME[$j]}" "${GR_PKG_VER[$j]}"; done > "$arch/packages.txt"
        cp -- "$(_gr_p /etc/os-release)" "$arch/os-release"
        _gr_emit schema 1 boot_order "$(_gr_jstr "$GR_NV_ORDER")" boot_current "$(_gr_jstr "$GR_NV_CURRENT")" \
            esp_disk "$(_gr_jstr "$GR_ESP_DISK")" esp_partno "$GR_ESP_PARTNO" esp_partuuid "$(_gr_jstr "$GR_ESP_PARTUUID")" \
            entries "$(for i in "${GR_RM_IDX[@]}"; do _gr_entry_json "$i"; printf '\n'; done | _gr_arr)" > "$arch/nvram-entries.json"
        ( cd "$arch" && sha256sum -- nvram.before.txt nvram-entries.json packages.txt os-release > ARCHIVE.SHA256SUMS )
    } 2>/dev/null || { GR_ERROR="the archive couldn't be completed, so nothing was removed"; rm -rf --one-file-system -- "$arch"; return 4; }
    return 0
}

_gr_step() { GR_STEPS+=("{\"step\":$(_gr_jstr "$1"),\"target\":$(_gr_jstr "$2"),\"ok\":$3,\"detail\":$(_gr_jstr "${4:-}")}"); }

# _gr_write_removal RESULT MODE: REMOVAL.json in the archive, atomically.
_gr_write_removal() {
    local result="$1" mode="$2" doc
    doc=$(_gr_emit schema 1 kind '"lamboot-remove-grub-removal"' result "$(_gr_jstr "$result")" mode "$(_gr_jstr "$mode")" \
        started "$(_gr_jstr "$GR_STARTED")" finished "$(_gr_jstr "$([[ $result == in_progress ]] && echo '' || _gr_now)")" \
        host "$(_gr_jstr "$(lamboot_hostname)")" distro_id "$(_gr_jstr "$GR_OS_ID")" distro_version "$(_gr_jstr "$GR_OS_VERSION")" \
        family "$(_gr_jstr "$GR_FAMILY")" esp "$(_gr_jstr "$GR_ESP")" esp_partuuid "$(_gr_jstr "$GR_ESP_PARTUUID")" \
        esp_disk "$(_gr_jstr "$GR_ESP_DISK")" esp_partno "${GR_ESP_PARTNO:-0}" esp_dir "$(_gr_jstr "$GR_GRUB_DIR")" \
        archive "$(_gr_jstr "$GR_ARCHIVE")" boot_order_before "$(_gr_jstr "$GR_NV_ORDER")" \
        proofs "$(_gr_proofs_json)" \
        removal_mode "$(_gr_jstr "$GR_MODE")" mode_reason "$(_gr_jstr "$GR_WHY")" \
        staying_packages "$(printf '%s\n' "${GR_STAY[@]}" | awk 'NF' | while IFS= read -r line; do _gr_jstr "$line"; printf '\n'; done | _gr_arr)" \
        added_esp_files "$(printf '%s\n' "${GR_ADDED[@]}" | awk 'NF' | _gr_arr)" \
        replaced_esp_files "$(printf '%s\n' "${GR_REPLACED[@]}" | awk 'NF' | _gr_arr)" \
        removed_esp_dir "$(_gr_jstr "$GR_DONE_DIR")" \
        removed_esp_files "$(printf '%s\n' "${GR_DONE_FILES[@]}" | awk 'NF' | _gr_arr)" \
        removed_nvram_entries "$(printf '%s\n' "${GR_DONE_ENTRIES[@]}" | awk 'NF' | _gr_arr)" \
        removed_packages "$(printf '%s\n' "${GR_DONE_PKGS[@]}" | awk 'NF' | _gr_arr)" \
        steps "$(printf '%s\n' "${GR_STEPS[@]}" | awk 'NF' | _gr_arr)" \
        left "$(_gr_left_json | _gr_arr)" \
        kept_packages "$(_gr_jstr "$(_gr_kept_packages "$GR_FAMILY")")" \
        rollback "$(_gr_jstr "lamboot-migrate remove-grub rollback")") || return 1
    _gr_json_checked "$doc" || { GR_ERROR="REMOVAL.json didn't come out as valid JSON"; return 1; }
    printf '%s\n' "$doc" | _gr_atomic_write "$GR_ARCHIVE/REMOVAL.json"
}

# _gr_remove_packages: the package step of a removal. It goes first, so that a
# refusal or a failure that removed nothing leaves GRUB's files and firmware
# entries as they were. 0 all gone, 1 nothing was removed, 2 some were.
_gr_remove_packages() {
    local j rc=0 out line said="" gone="" left=""
    (( ${#GR_PKG_NAME[@]} > 0 )) || return 0
    # The package state may have changed since the plan was last checked.
    if ! _gr_simulate_purge "$GR_FAMILY" "${GR_PKG_NAME[@]}"; then
        _gr_step package_purge "${GR_PKG_NAME[*]}" false "$GR_ERROR"
        return 1
    fi
    out=$(_gr_purge "$GR_FAMILY" "${GR_PKG_NAME[@]}") || rc=$?
    for j in "${!GR_PKG_NAME[@]}"; do
        if _gr_pkg_version "$GR_FAMILY" "${GR_PKG_NAME[$j]}" >/dev/null; then
            left+="${left:+ }${GR_PKG_NAME[$j]}"
        else
            gone+="${gone:+ }${GR_PKG_NAME[$j]}"
            GR_DONE_PKGS+=("$(_gr_pkg_json "${GR_PKG_NAME[$j]}" "${GR_PKG_VER[$j]}")"); _gr_step package_purge "${GR_PKG_NAME[$j]}" true
        fi
    done
    (( rc != 0 )) || [[ -n "$left" ]] || return 0
    said=$(_gr_pkg_said "$out")
    while IFS= read -r line; do warn "$GR_FAMILY: $(terminal_safe "$line")"; done < <(printf '%s\n' "$out" | awk 'NF' | tail -n 20)
    _gr_step package_purge "${left:-$gone}" false "exit $rc${left:+, still installed: $left}: $said"
    if [[ -z "$gone" ]]; then
        GR_ERROR="the package manager failed (exit $rc) and removed nothing, so GRUB's files and firmware entries were not touched: $said"
        return 1
    fi
    [[ -n "$left" ]] || return 0
    GR_ERROR="the package manager failed (exit $rc) after removing only some packages: $said"
    warn "removed: $gone"
    warn "still installed: $left"
    warn "not touched: the GRUB files on the ESP and the firmware entries"
    warn "to put the removed packages back: lamboot-migrate remove-grub rollback"
    return 2
}

# _gr_put ESP REL SOURCE_FILE: REL becomes a copy of SOURCE_FILE, never half
# written, and is recorded as added or replaced.
_gr_put() {
    local esp="$1" rel="$2" src="$3" existed=0 tmp
    [[ ! -f "$esp/$rel" ]] || existed=1
    cmp -s -- "$src" "$esp/$rel" && return 0
    tmp="$esp/$rel.lamboot-new"
    if ! { mkdir -p -- "$esp/${rel%/*}" && cp -- "$src" "$tmp" && mv -f -- "$tmp" "$esp/$rel" && cmp -s -- "$src" "$esp/$rel"; } 2>/dev/null; then
        rm -f -- "$tmp"
        _gr_step esp_file_write "$rel" false "couldn't write it"
        return 1
    fi
    if (( existed )); then GR_REPLACED+=("$(_gr_jstr "$rel")")
    else GR_ADDED+=("{\"path\":$(_gr_jstr "$rel"),\"sha256\":$(_gr_jstr "$(_gr_sha "$esp/$rel")")}"); fi
    _gr_step esp_file_write "$rel" true
}

# What the boot paths need once GRUB is gone is written before anything is
# deleted, so there is no moment without a loader.
_gr_write_boot_files() {
    local esp="$1" op rel tmp rc=0
    if (( GR_CSV_NEEDED )); then
        make_temp_dir tmp grubcsv || return 1
        _gr_utf16 "$GR_CSV_TEXT" > "$tmp/csv" || return 1
        _gr_put "$esp" "$GR_CSV_REL" "$tmp/csv" || return 1
    fi
    for op in "${GR_FB_OPS[@]}"; do
        [[ "$op" == put\|* ]] || continue
        rel="${op#*|}"; rel="${rel%%|*}"
        _gr_put "$esp" "$rel" "$esp/${op##*|}" || rc=1
    done
    return "$rc"
}

# _gr_execute ESP MODE: the deletions, in order: packages, firmware entries, the
# ESP directory. Every step is recorded. A package step that fails stops there;
# after it a failing step doesn't stop the others, and the result says "partial".
# Returns 0 or 2 (1 when nothing was removed: the record couldn't be written, or
# the packages were refused or failed whole).
_gr_execute() {
    local esp="$1" mode="$2" i j num nfail=0 dir="$GR_GRUB_DIR" name lc
    GR_STEPS=() GR_DONE_ENTRIES=() GR_DONE_PKGS=() GR_DONE_FILES=() GR_DONE_DIR="" GR_ADDED=() GR_REPLACED=()
    GR_STARTED=$(_gr_now)
    _gr_write_removal in_progress "$mode" || { GR_ERROR="${GR_ERROR:-the removal record couldn not be written}; nothing was removed"; return 1; }

    local prc=0
    _gr_remove_packages || prc=$?
    case "$prc" in
        1) _gr_write_removal failed "$mode"; return 1 ;;
        2) _gr_write_removal partial "$mode"; return 2 ;;
    esac
    # A package manager that failed after removing everything still left a step
    # that isn't ok.
    [[ " ${GR_STEPS[*]} " != *'"ok":false'* ]] || nfail=$((nfail + 1))

    if ! _gr_write_boot_files "$esp"; then
        GR_ERROR="the files the firmware's other boot paths need couldn't be written, so GRUB's entries and files were not touched"
        warn "$GR_ERROR"
        _gr_write_removal partial "$mode"
        return 2
    fi

    for i in "${GR_RM_IDX[@]}"; do
        num="${GR_NV_NUM[$i]}"
        if _gr_run "$GR_TIMEOUT" efibootmgr -q -B -b "$num" >/dev/null 2>&1; then
            GR_DONE_ENTRIES+=("$(_gr_entry_json "$i")"); _gr_step nvram_delete "Boot$num" true
        else
            nfail=$((nfail + 1)); _gr_step nvram_delete "Boot$num" false "efibootmgr couldn't delete it"
        fi
    done

    name="${dir#EFI/}"; lc="${name,,}"
    if [[ "$dir" =~ ^EFI/[^/]+$ && -n "$esp" && "$esp" != / && " $GR_PROTECTED_DIRS " != *" $lc "* && -d "$esp/$dir" && ! -L "$esp/$dir" ]]; then
        local f left=0 op
        local -a gone=("${GR_RM_FILES[@]}")
        for op in "${GR_FB_OPS[@]}"; do [[ "$op" != move\|* ]] || { f="${op#*|}"; gone+=("${f%%|*}"); }; done
        for f in "${gone[@]}"; do
            rm -f -- "${esp:?}/$f"
            if [[ -e "$esp/$f" || -L "$esp/$f" ]]; then left=1; _gr_step esp_file_remove "$f" false "still there"
            else GR_DONE_FILES+=("$(_gr_jstr "$f")"); _gr_step esp_file_remove "$f" true; fi
        done
        # Directories the removal emptied go, the distro's own too when no shim file is in it.
        find "${esp:?}/$dir" -xdev -depth -type d -empty -delete 2>/dev/null
        if (( left )); then nfail=$((nfail + 1))
        elif [[ ! -e "$esp/$dir" ]]; then GR_DONE_DIR="$dir"; _gr_step esp_dir_remove "$dir" true; fi
    else
        nfail=$((nfail + 1)); _gr_step esp_dir_remove "$dir" false "refused: not a plain EFI/<name> directory"
    fi

    if (( nfail == 0 )); then
        _gr_write_removal "$GR_MODE" "$mode" || return 2
        printf '%s\n' "$GR_ARCHIVE/REMOVAL.json" | _gr_atomic_write "$GR_STATE/remove-grub.last" || true
        return 0
    fi
    printf '%s\n' "$GR_ARCHIVE/REMOVAL.json" | _gr_atomic_write "$GR_STATE/remove-grub.last" || true
    _gr_write_removal partial "$mode"
    return 2
}

# _gr_hook: a test can run a command between the archive and the last proof check.
_gr_hook() { [[ -z "$GR_HOOK" ]] || "$GR_HOOK" "$1" >/dev/null 2>&1 || true; }

# _gr_finish_disarm OUTCOME MODE: a single shot ends here, whatever it concluded.
_gr_finish_disarm() {
    _gr_record_attempt "$1" "$2" "${3:-}" || warn "couldn't write the attempt record in $GR_STATE"
    rm -f -- "$GR_ARMED" "$GR_EXEC"
    _gr_remove_oneshot
}

# ── the boot-time step ──────────────────────────────────────────────────────

# _gr_restrict_to_armed: only what the armed state named may go. Anything
# that appeared since is left and listed.
_gr_restrict_to_armed() {
    local i keep=() obj ok n j
    for i in "${GR_RM_IDX[@]}"; do
        ok=0
        for obj in "${GR_ARMED_ENTRIES[@]}"; do
            if [[ "$(_gr_jfield "$obj" label)" == "${GR_NV_LABEL[$i]}" && "$(_gr_lc "$(_gr_jfield "$obj" loader)")" == "$(_gr_lc "${GR_NV_LOADER[$i]}")" \
                && "$(_gr_jfield "$obj" partuuid)" == "${GR_NV_GUID[$i]}" ]]; then ok=1; break; fi
        done
        if (( ok )); then keep+=("$i"); else GR_LEFT+=("nvram|Boot${GR_NV_NUM[$i]} ${GR_NV_LABEL[$i]}|appeared after the removal was armed"); fi
    done
    GR_RM_IDX=("${keep[@]}")
    local -a names=() vers=()
    for j in "${!GR_PKG_NAME[@]}"; do
        ok=0
        for obj in "${GR_ARMED_PKGS[@]}"; do [[ "$(_gr_jfield "$obj" name)" == "${GR_PKG_NAME[$j]}" ]] && ok=1; done
        if (( ok )); then names+=("${GR_PKG_NAME[$j]}"); vers+=("${GR_PKG_VER[$j]}"); else GR_LEFT+=("package|${GR_PKG_NAME[$j]}|installed after the removal was armed"); fi
    done
    GR_PKG_NAME=("${names[@]}"); GR_PKG_VER=("${vers[@]}")
    n=${#GR_PKG_NAME[@]}
    (( n == 0 )) || _gr_simulate_purge "$GR_FAMILY" "${GR_PKG_NAME[@]}"
}

# grub_removal_boot_step: what the one-shot runs. Evaluates P1 to P5; when all
# hold removes the running distro's GRUB and writes REMOVAL.json; when any fails
# removes nothing and records which. Either way the one-shot is spent. It never
# fails the unit: every problem is recorded and the return value is 0.
grub_removal_boot_step() {
    _gr_seams
    local rc=0
    GR_ERROR=""
    _gr_boot_step_inner || rc=$?
    (( rc == 0 )) || warn "the GRUB removal step ended with an internal problem (code $rc): ${GR_ERROR:-no detail}; nothing further was done"
    return 0
}

_gr_boot_step_inner() {
    local esp bid rc=0 removal=""
    if [[ ! -e "$GR_ARMED" ]]; then info "GRUB removal isn't armed; nothing to do"; return 0; fi
    _gr_is_root || { GR_ERROR="the removal step needs root"; return 7; }
    if [[ -e "$GR_EXEC" ]]; then info "an earlier GRUB removal didn't finish; not retrying (see: lamboot-migrate remove-grub status)"; return 0; fi
    local holder lrc=0
    holder=$(try_run_lock "lamboot-migrate remove-grub boot step") || lrc=$?
    if (( lrc == 1 )); then info "another lamboot tool is running (${holder:-unknown}); the GRUB removal stays armed for the next boot"; return 0; fi
    # Taken again in this shell: the one above died with its command substitution.
    if (( lrc != 0 )) || ! try_run_lock "lamboot-migrate remove-grub boot step" >/dev/null; then
        info "the run lock can't be taken; the GRUB removal stays armed for the next boot"; return 0
    fi
    if ! _gr_read_armed; then
        GR_PROOF_FAILED="" GR_PROOF_REASON="the armed state couldn't be read"
        _gr_finish_disarm error armed_boot; warn "$GR_PROOF_REASON; disarmed, nothing removed"; return 0
    fi
    esp="$GR_ARMED_ESP"
    if [[ $LAMBOOT_DRY_RUN -eq 1 ]]; then
        if ! _gr_eval_proofs "$esp" "$GR_ARMED_INIT"; then info "dry run: proof $GR_PROOF_FAILED fails ($GR_PROOF_REASON), so the step would remove nothing and disarm"
        elif _gr_resolve "$esp" && _gr_restrict_to_armed; then info "dry run: all proofs hold"; _gr_print_plan
        else info "dry run: the step would refuse: $GR_ERROR"; fi
        info "dry run: nothing was changed and the removal stays as it is"
        return 0
    fi
    bid=$(_gr_boot_id) || bid=""
    if [[ -n "$bid" && "$bid" == "$GR_ARMED_BOOT_ID" ]]; then
        info "this is the boot that armed the removal; nothing is judged yet, GRUB stays and the removal stays armed"
        return 0
    fi
    GR_ERROR=""
    if ! _gr_eval_proofs "$esp" "$GR_ARMED_INIT"; then
        _gr_finish_disarm proof_failed armed_boot
        warn "GRUB was NOT removed: proof $GR_PROOF_FAILED failed: $GR_PROOF_REASON. The removal is disarmed; arm it again on purpose after fixing this."
        return 0
    fi
    _gr_resolve "$esp"; rc=$?
    if (( rc != 0 )); then
        GR_PROOF_FAILED="" GR_PROOF_REASON="$GR_ERROR"
        _gr_finish_disarm refused armed_boot
        warn "GRUB was NOT removed: $GR_ERROR. The removal is disarmed."
        return 0
    fi
    if [[ "$GR_GRUB_DIR" != "$GR_ARMED_DIR" ]]; then
        GR_PROOF_FAILED="" GR_PROOF_REASON="the GRUB directory is $GR_GRUB_DIR now, and $GR_ARMED_DIR when the removal was armed"
        _gr_finish_disarm refused armed_boot; warn "GRUB was NOT removed: $GR_PROOF_REASON. The removal is disarmed."; return 0
    fi
    # What was armed as a removal isn't quietly turned into something else: the
    # package state changed since the user confirmed it.
    if [[ "$(_gr_jget "$GR_ARMED" removal_mode)" != disabled && "$GR_MODE" == disabled ]]; then
        GR_PROOF_FAILED="" GR_PROOF_REASON="the packages can't be removed any more: $GR_WHY"
        _gr_finish_disarm refused armed_boot
        warn "GRUB was NOT removed: $GR_PROOF_REASON. The removal is disarmed; arm it again to disable GRUB instead."
        return 0
    fi
    # What was armed as disabling never purges, whatever apt says by now.
    if [[ "$(_gr_jget "$GR_ARMED" removal_mode)" == disabled && "$GR_MODE" != disabled ]]; then
        _gr_disable "$(_gr_jget "$GR_ARMED" mode_reason)"
    fi
    if ! _gr_restrict_to_armed; then
        GR_PROOF_FAILED="" GR_PROOF_REASON="$GR_ERROR"
        _gr_finish_disarm refused armed_boot; warn "GRUB was NOT removed: $GR_ERROR. The removal is disarmed."; return 0
    fi
    if ! _gr_archive "$esp" "$GR_ARMED_BACKUP"; then
        GR_PROOF_FAILED="" GR_PROOF_REASON="$GR_ERROR"
        _gr_finish_disarm refused armed_boot; warn "GRUB was NOT removed: $GR_ERROR. The removal is disarmed."; return 0
    fi
    _gr_hook after-archive
    if ! _gr_eval_proofs "$esp" "$GR_ARMED_INIT"; then
        GR_PROOF_REASON="changed before the first deletion: $GR_PROOF_REASON"
        _gr_finish_disarm proof_failed armed_boot
        warn "GRUB was NOT removed: proof $GR_PROOF_FAILED failed on the last check: $GR_PROOF_REASON. The removal is disarmed."
        return 0
    fi
    mv -f -- "$GR_ARMED" "$GR_EXEC" || { GR_PROOF_REASON="can't mark the removal as started"; _gr_finish_disarm error armed_boot; return 0; }
    rc=0
    _gr_execute "$esp" armed_boot || rc=$?
    removal="$GR_ARCHIVE/REMOVAL.json"
    GR_PROOF_FAILED="" GR_PROOF_REASON=""
    case "$rc" in
        0) _gr_finish_disarm "$GR_MODE" armed_boot "$removal"; info "GRUB $GR_MODE. Everything is archived in $GR_ARCHIVE; undo with: lamboot-migrate remove-grub rollback" ;;
        2) _gr_finish_disarm partial armed_boot "$removal"; warn "GRUB removal finished with problems; see $removal" ;;
        *) GR_PROOF_REASON="$GR_ERROR"; _gr_finish_disarm error armed_boot "$removal"; warn "GRUB removal failed before it changed anything: $GR_ERROR" ;;
    esac
    return 0
}

# ── immediate mode ──────────────────────────────────────────────────────────

# grub_removal_boot_is_proven ESP: 0 when P1 to P5 hold on this boot (and
# everything else needed to remove is in order), 1 when they don't. GR_ERROR
# or GR_PROOF_REASON says why not.
grub_removal_boot_is_proven() {
    _gr_seams
    local esp="${1:-}" rc init
    GR_ERROR=""
    _gr_resolve "$esp"; rc=$?
    (( rc == 0 )) || return 1
    GR_ARMED_BIN="$GR_LAMBOOT_BIN"; GR_ARMED_SHA=$(_gr_sha "$esp/$GR_LAMBOOT_BIN") || return 1
    _gr_detect_init >/dev/null 2>&1 && init="$GR_INIT" || init=systemd
    [[ "$init" == openrc ]] || init=systemd
    _gr_eval_proofs "$esp" "$init"
}

# grub_removal_now ESP: remove at once. With all proofs holding the typed word
# is remove-grub; with any failing it is remove-grub-without-boot-test and the
# prompt says a LamBoot failure then needs rescue media. No flag, answer file or
# environment variable stands in for the word. The same archive is taken first.
grub_removal_now() {
    _gr_seams
    local esp="${1:-}" rc proven=0 token question init bdir mode armed=0
    GR_ERROR=""
    _gr_is_root || { GR_ERROR="removing GRUB needs root"; return 7; }
    [[ -n "$esp" ]] || { GR_ERROR="grub_removal_now needs the ESP mount point"; return 1; }
    [[ ! -e "$GR_EXEC" ]] || { GR_ERROR="an earlier removal was interrupted; see 'remove-grub status' first"; return 4; }
    _gr_resolve "$esp"; rc=$?
    (( rc == 0 )) || return "$rc"
    GR_ARMED_BIN="$GR_LAMBOOT_BIN"; GR_ARMED_SHA=$(_gr_sha "$esp/$GR_LAMBOOT_BIN") || { GR_ERROR="can't read the LamBoot binary"; return 4; }
    init=systemd; _gr_detect_init >/dev/null 2>&1 && init="$GR_INIT"; [[ "$init" == openrc ]] || init=systemd
    _gr_eval_proofs "$esp" "$init" && proven=1
    local verb=REMOVE
    [[ "$GR_MODE" != disabled ]] || verb=DISABLE
    if (( proven )); then
        token=remove-grub; mode=immediate
        question="$verb $GR_OS_NAME's GRUB NOW: the GRUB files in $GR_GRUB_DIR (shim files stay), ${#GR_RM_IDX[@]} firmware entry(ies), packages ${GR_PKG_NAME[*]:-none}. LamBoot proved it booted this system (all five proofs hold). The files are archived first"
    else
        token=remove-grub-without-boot-test; mode=immediate_without_boot_test
        question="$verb $GR_OS_NAME's GRUB NOW WITHOUT A BOOT TEST: proof $GR_PROOF_FAILED does not hold ($GR_PROOF_REASON). If LamBoot then fails to boot this machine, you will need rescue media to start it again. the GRUB files in $GR_GRUB_DIR (shim files stay), ${#GR_RM_IDX[@]} firmware entry(ies), packages ${GR_PKG_NAME[*]:-none}. The files are archived first"
    fi
    [[ -e "$GR_ARMED" ]] && armed=1
    [[ "$GR_MODE" != disabled ]] || question+=". The packages ${GR_STAY[*]} stay: $GR_WHY"
    if [[ $LAMBOOT_DRY_RUN -eq 1 ]]; then
        _gr_print_plan
        info "dry run: $question; nothing was asked and nothing was changed"
        return 0
    fi
    rc=0
    confirm_destructive "$question" "$token" || rc=$?
    if (( rc != 0 )); then GR_ERROR="not confirmed (the word is $token); nothing was removed"; return 5; fi

    acquire_run_lock "lamboot-migrate --remove-grub=now"
    _gr_state_dir_ready || { GR_ERROR="can't create the root-only state directory $GR_STATE"; return 1; }
    backup_before_mutation migrate --nvram "$(_gr_p /etc/default/grub)" "$(_gr_p /etc/grub.d)" "$(_gr_p /boot/grub/grub.cfg)"
    bdir="$LAMBOOT_BACKUP_REF"
    _gr_archive "$esp" "$bdir" || return 4
    _gr_hook after-archive
    if (( proven )) && ! _gr_eval_proofs "$esp" "$init"; then
        GR_ERROR="proof $GR_PROOF_FAILED stopped holding before the first deletion ($GR_PROOF_REASON); nothing was removed"
        return 4
    fi
    rc=0
    _gr_execute "$esp" "$mode" || rc=$?
    GR_PROOF_FAILED="" GR_PROOF_REASON=""
    # A removal that changed nothing leaves an armed one as it was.
    if (( armed && rc != 1 )); then rm -f -- "$GR_ARMED"; _gr_remove_oneshot; fi
    case "$rc" in
        0) _gr_record_attempt "$GR_MODE" "$mode" "$GR_ARCHIVE/REMOVAL.json"; success "GRUB $GR_MODE; archived in $GR_ARCHIVE; undo with: lamboot-migrate remove-grub rollback" ;;
        2) _gr_record_attempt partial "$mode" "$GR_ARCHIVE/REMOVAL.json"; warn "GRUB removal finished with problems; see $GR_ARCHIVE/REMOVAL.json"; return 2 ;;
        *) _gr_record_attempt error "$mode" "$GR_ARCHIVE/REMOVAL.json"; return 1 ;;
    esac
    return 0
}

# ── rollback ────────────────────────────────────────────────────────────────

_gr_cached_packages() {
    local fam="$1" name ver f found=() missing=0 i
    for i in "${!RB_PKG_NAME[@]}"; do
        name="${RB_PKG_NAME[$i]}"; ver="${RB_PKG_VER[$i]}"; f=""
        case "$fam" in
            apt) f=$(compgen -G "$(_gr_p /var/cache/apt/archives)/${name}_${ver//:/%3a}_*.deb" | head -n1) ;;
            pacman) f=$(compgen -G "$(_gr_p /var/cache/pacman/pkg)/${name}-${ver}-*.pkg.tar.*" | head -n1) ;;
        esac
        if [[ -n "$f" ]]; then found+=("$f"); else missing=1; fi
    done
    (( missing == 0 && ${#found[@]} > 0 )) || return 1
    RB_CACHED=("${found[@]}")
}

RB_PKG_NAME=() RB_PKG_VER=() RB_CACHED=()
# grub_removal_rollback [DIR]: put back what REMOVAL.json says was removed: the
# ESP files byte for byte (through the snapshot library), the firmware entries
# with their numbers, and the boot order. Packages are reinstalled from the cache
# when every package is cached, and the command is printed either way. On a
# removal that is armed and hasn't run, it is the same as disarming. DIR is the
# archive (the directory holding REMOVAL.json) or the backup directory around it;
# the default is the latest removal.
grub_removal_rollback() {
    _gr_seams
    local arg="${1:-}" arch rem esp fam bdisk bpart buuid rc=0 line i num obj loader label active order token cmd partial=0 found
    GR_ERROR=""
    _gr_is_root || { GR_ERROR="rollback needs root"; return 7; }
    if [[ -z "$arg" && -e "$GR_ARMED" ]]; then
        grub_removal_disarm
        return $?
    fi
    if [[ -z "$arg" ]]; then
        [[ -f "$GR_ATTEMPT" ]] && arg=$(_gr_jget "$GR_ATTEMPT" removal_json)
        [[ -n "$arg" ]] || { GR_ERROR="no removal is recorded, so there is nothing to roll back"; return 3; }
        arg="${arg%/REMOVAL.json}"
    fi
    if [[ -f "$arg/REMOVAL.json" ]]; then arch="$arg"
    else
        arch=$(find "$arg" -maxdepth 2 -name REMOVAL.json -printf '%h\n' 2>/dev/null | LC_ALL=C sort | tail -n 1)
    fi
    [[ -n "$arch" && -f "$arch/REMOVAL.json" && ! -L "$arch/REMOVAL.json" ]] || { GR_ERROR="no REMOVAL.json in $arg"; return 4; }
    rem="$arch/REMOVAL.json"
    [[ "$(_gr_jget "$rem" kind)" == lamboot-remove-grub-removal ]] || { GR_ERROR="$rem isn't a GRUB removal record"; return 4; }
    case "$(_gr_jget "$rem" result)" in removed|disabled|partial|in_progress) ;; *) GR_ERROR="the record says '$(_gr_jget "$rem" result)', so there is nothing to put back"; return 4 ;; esac
    esp=$(_gr_jget "$rem" esp); fam=$(_gr_jget "$rem" family); bdisk=$(_gr_jget "$rem" esp_disk); bpart=$(_gr_jget "$rem" esp_partno); buuid=$(_gr_jget "$rem" esp_partuuid)
    [[ -d "$esp" && "$bdisk" =~ ^/dev/[A-Za-z0-9._/-]+$ && "$bpart" =~ ^[0-9]+$ ]] || { GR_ERROR="the record's ESP, disk or partition isn't usable"; return 4; }
    ( cd "$arch" && sha256sum -c --quiet ARCHIVE.SHA256SUMS >/dev/null 2>&1 ) || { GR_ERROR="the archive's own checksums don't match, so nothing was restored"; return 4; }
    esp_snapshot_verify "$arch/esp" >/dev/null 2>&1 || { GR_ERROR="the archived ESP files don't verify, so nothing was restored"; return 4; }
    _gr_esp_identity "$esp" || return 4
    [[ "$GR_ESP_PARTUUID" == "$buuid" ]] || { GR_ERROR="the ESP mounted at $esp ($GR_ESP_PARTUUID) isn't the one GRUB was removed from ($buuid)"; return 4; }

    if [[ $LAMBOOT_DRY_RUN -eq 1 ]]; then
        esp_snapshot_restore "$arch/esp" "$esp" --dry-run >/dev/null 2>&1 || true
        info "dry run: would restore ${#ESP_SNAPSHOT_RESTORED[@]} ESP file(s) and the firmware entries recorded in $rem; nothing was changed"
        return 0
    fi
    token=restore-grub
    confirm_explicit "RESTORE GRUB from $arch: its ESP directory, firmware entries and boot order" "$token" || { GR_ERROR="not confirmed (--yes, or the word $token); nothing was restored"; return 5; }
    acquire_run_lock "lamboot-migrate remove-grub rollback"

    # A kept shim file may have been updated since; only a missing one is put back.
    local leave=()
    while IFS= read -r line; do
        [[ "$(_gr_jfield "$line" kind)" == esp_file ]] || continue
        line=$(_gr_jfield "$line" item)
        if _gr_is_kept "${line##*/}"; then leave+=("--leave-present=$line"); fi
    done < <(_gr_jlist "$rem" left)
    esp_snapshot_restore "$arch/esp" "$esp" "${leave[@]}" >/dev/null || { GR_ERROR="the ESP files couldn't be restored (see the snapshot library's message above)"; return 1; }
    # What the removal added goes again, unless something has changed it since.
    while IFS= read -r line; do
        [[ -n "$line" ]] || continue
        loader=$(_gr_jfield "$line" path)
        [[ "$loader" =~ ^EFI/(BOOT|LamBoot|lamboot)/[^/]+$ && -f "$esp/$loader" ]] || continue
        if [[ "$(_gr_sha "$esp/$loader")" == "$(_gr_jfield "$line" sha256)" ]]; then rm -f -- "${esp:?}/$loader"
        else warn "$loader has changed since the removal added it; it is left"; partial=1; fi
    done < <(_gr_jlist "$rem" added_esp_files)
    info "restored the GRUB files on the ESP"

    _gr_nvram_load || { GR_ERROR="the ESP is back but the firmware entries couldn't be read: $GR_ERROR"; return 2; }
    local archived_entries=()
    while IFS= read -r line; do [[ -n "$line" ]] && archived_entries+=("$line"); done < <(_gr_jlist "$arch/nvram-entries.json" entries)
    _gr_restore_entries "$bdisk" "$bpart" "${archived_entries[@]}" || partial=1
    order=$(_gr_jget "$rem" boot_order_before)
    if _gr_nvram_load && [[ -n "$order" ]]; then
        local want="" n
        for n in ${order//,/ }; do
            n="${GR_AS[$n]:-$n}"
            _gr_nv_index "$n" >/dev/null && want+="${want:+,}$n"
        done
        [[ -z "$want" ]] || _gr_run "$GR_TIMEOUT" efibootmgr -q -o "$want" >/dev/null 2>&1 || { warn "couldn't restore BootOrder $want"; partial=1; }
    fi

    RB_PKG_NAME=() RB_PKG_VER=()
    while IFS= read -r line; do
        [[ -n "$line" ]] || continue
        RB_PKG_NAME+=("$(_gr_jfield "$line" name)"); RB_PKG_VER+=("$(_gr_jfield "$line" version)")
    done < <(_gr_jlist "$rem" removed_packages)
    local pkgmsg="none were removed"
    if (( ${#RB_PKG_NAME[@]} > 0 )); then
        local spec=""
        case "$fam" in
            apt) for i in "${!RB_PKG_NAME[@]}"; do spec+=" ${RB_PKG_NAME[$i]}=${RB_PKG_VER[$i]}"; done; cmd="apt-get install$spec" ;;
            dnf) for i in "${!RB_PKG_NAME[@]}"; do spec+=" ${RB_PKG_NAME[$i]}-${RB_PKG_VER[$i]}"; done; cmd="dnf install$spec" ;;
            zypper) for i in "${!RB_PKG_NAME[@]}"; do spec+=" ${RB_PKG_NAME[$i]}=${RB_PKG_VER[$i]}"; done; cmd="zypper install --oldpackage$spec" ;;
            pacman) cmd="pacman -S ${RB_PKG_NAME[*]}" ;;
        esac
        if _gr_cached_packages "$fam"; then
            case "$fam" in
                apt) if _gr_run "$GR_PKG_TIMEOUT" dpkg -i "${RB_CACHED[@]}" >/dev/null 2>&1; then pkgmsg="reinstalled from the package cache"; else pkgmsg="cached, but dpkg failed; run: $cmd"; partial=1; fi ;;
                pacman) if _gr_run "$GR_PKG_TIMEOUT" pacman -U --noconfirm "${RB_CACHED[@]}" >/dev/null 2>&1; then pkgmsg="reinstalled from the package cache"; else pkgmsg="cached, but pacman failed; run: $cmd"; partial=1; fi ;;
            esac
        else
            pkgmsg="not in the package cache; run: $cmd"
        fi
        info "packages: $pkgmsg"
    fi

    _gr_nvram_load >/dev/null 2>&1 || true
    found=0
    for obj in "${archived_entries[@]}"; do _gr_nv_index "$(_gr_jfield "$obj" number)" >/dev/null && found=$((found + 1)); done
    if (( found != ${#archived_entries[@]} )); then partial=1; fi
    _gr_emit schema 1 kind '"lamboot-remove-grub-rollback"' at "$(_gr_jstr "$(_gr_now)")" removal "$(_gr_jstr "$rem")" \
        result "$(_gr_jstr "$([[ $partial == 0 ]] && echo restored || echo partial)")" \
        entries_expected "${#archived_entries[@]}" entries_present "$found" packages "$(_gr_jstr "$pkgmsg")" | _gr_atomic_write "$arch/ROLLBACK.json"
    GR_PROOF_FAILED="" GR_PROOF_REASON=""; GR_GRUB_DIR=$(_gr_jget "$rem" esp_dir)
    rm -f -- "$GR_STATE/remove-grub.last"
    _gr_record_attempt rolled_back rollback "$rem"
    if (( partial )); then warn "rollback finished with problems; see $arch/ROLLBACK.json"; return 2; fi
    success "GRUB is back: ESP files, firmware entries and boot order restored"
    return 0
}
