# Helpers for the offline regeneration tests (loaded, holds no tests).
#
# The sandbox tests need a guest root that can run a shell. A fixture of small
# text files can't hold bash and its libraries, so the helper copies the host's
# bash and a few tools, with their shared libraries, into a scratch root under
# BATS_FILE_TMPDIR. Nothing is mounted, no loop device is used, no sudo.

OSB_FIXTURES="$BATS_TEST_DIRNAME/fixtures/small"
OSB_LIB="$BATS_TEST_DIRNAME/../lib/lamboot-offline-sandbox.sh"
OSB_WRITER="$BATS_TEST_DIRNAME/../tools/lamboot_toolkit/bls_writer.py"
OSB_VERSIONS=("6.19.10+deb14-amd64" "7.3.5+deb14-amd64")

osb_copy_bin() {
    local name="$1" dest="$2" bin lib
    # The host's own program, never one of the suite's stand-ins (the suite puts a
    # sleep and the power commands first on PATH; a copy of those is a script whose
    # interpreter the guest root doesn't have).
    bin=$(readlink -f "$(PATH=${PATH//"${LBT_SUITE_DIR:-/nonexistent}/bin:"/} command -v "$name")") || return 1
    mkdir -p "$dest/usr/bin"
    cp "$bin" "$dest/usr/bin/$name"
    while read -r lib; do
        [ -n "$lib" ] || continue
        mkdir -p "$dest$(dirname "$lib")"
        [ -e "$dest$lib" ] || cp -L "$lib" "$dest$lib"
    done < <(ldd "$bin" 2>/dev/null | awk '/=> \//{print $3} /^[[:space:]]*\//{print $1}')
}

# osb_build_base_root DEST: the Debian fixture root plus what a sandbox needs.
osb_build_base_root() {
    local dest="$1" b
    mkdir -p "$dest"
    cp -a "$OSB_FIXTURES/offline-root-debian/root/." "$dest/"
    mkdir -p "$dest"/{dev,proc,tmp,run,bin,sbin,boot/efi}
    for b in bash mkdir sleep mount unshare cat ln rm; do osb_copy_bin "$b" "$dest"; done
    cp "$OSB_FIXTURES/offline-root-sandbox/kernel-install-good" "$dest/usr/bin/kernel-install-good"
}

# osb_sandbox_usable: exit 0 when real bwrap runs here; prints the reason otherwise.
osb_sandbox_usable() {
    command -v bwrap >/dev/null 2>&1 || { echo "bwrap isn't installed"; return 1; }
    bwrap --version >/dev/null 2>&1 || { echo "bwrap --version fails"; return 1; }
    local out
    # What the library's own check asks for: a container can grant the user
    # namespace and still refuse the hostname or /proc.
    out=$(bwrap --unshare-all --unshare-user --die-with-parent --new-session --cap-drop ALL --uid 0 --gid 0 \
            --hostname lamboot-offline --ro-bind / / --dev /dev --proc /proc --tmpfs /tmp --tmpfs /run true 2>&1) \
        || { echo "unprivileged user namespaces aren't available: ${out%%$'\n'*}"; return 1; }
}

# osb_require_sandbox: skip the test, with a message the summary can be grepped for.
osb_require_sandbox() {
    local why
    why=$(osb_sandbox_usable) || skip "SANDBOX-SKIP: $why ($(command -v bwrap || echo no bwrap), $(bwrap --version 2>&1 | head -n1))"
}

# osb_new_case [SCRIPT]: fresh root and ESP for one test, kernel-install SCRIPT installed.
osb_new_case() {
    local script="${1:-kernel-install-good}"
    ROOT="$BATS_TEST_TMPDIR/root"
    ESP="$BATS_TEST_TMPDIR/esp"
    rm -rf "$ROOT" "$ESP"
    cp -a "$BATS_FILE_TMPDIR/base-root" "$ROOT"
    cp -a "$OSB_FIXTURES/offline-root-debian/esp" "$ESP"
    mkdir -p "$ESP/EFI/LamBoot"
    if [ "$script" != none ]; then
        cp "$OSB_FIXTURES/offline-root-sandbox/$script" "$ROOT/usr/bin/kernel-install"
        chmod 755 "$ROOT/usr/bin/kernel-install"
    fi
    OUT="$BATS_TEST_TMPDIR/out"
    rm -rf "$OUT"
    mkdir -p "$OUT"
    CANARY="$BATS_TEST_TMPDIR/host-canary"
    printf 'host secret\n' > "$CANARY"
    printf '%s\n' "$CANARY" > "$ROOT/etc/hostile-targets"
}

osb_tree_digest() {
    (cd "$1" && find . -printf '%p %y %m %s %l\n' | LC_ALL=C sort && find . -type f -print0 | LC_ALL=C sort -z | xargs -0 sha256sum) | sha256sum
}

osb_load() {
    lbt_isolate_env
    lbt_load_lib
    # shellcheck source=../lib/lamboot-offline-sandbox.sh
    source "$OSB_LIB"
}

# osb_run COMMAND...: like bats' run, but in this shell. The library refuses to
# create a temporary directory inside a command substitution, which run uses.
osb_run() {
    local capture="$BATS_TEST_TMPDIR/osb-run.out"
    status=0
    "$@" >"$capture" 2>&1 || status=$?
    output=$(<"$capture")
}

# osb_absent ERE FILE: fail the test when the pattern matches (a bare "! grep"
# doesn't fail a bats test unless it's the last command).
osb_absent() {
    if grep -Eq -- "$1" "$2"; then
        echo "found /$1/ in $2:" >&2
        grep -En -- "$1" "$2" >&2
        return 1
    fi
}

# osb_absent_in_code ERE FILE: the same, ignoring comment lines.
osb_absent_in_code() {
    if grep -Ev '^[[:space:]]*#' "$2" | grep -Eq -- "$1"; then
        echo "found /$1/ in the code of $2" >&2
        return 1
    fi
}
