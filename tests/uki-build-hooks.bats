#!/usr/bin/env bats
# The kernel-update hooks under contrib/kernel-hooks/: each calls
# lamboot-uki-build with the right arguments, and each exits 0 whatever the
# tool does, with the failure logged, so a kernel package operation is never
# broken by it. The tool is a stub on PATH that records its arguments.

# pty-under-timeout: a hook run on a terminal must exit 7 and not prompt
bats_require_minimum_version 1.5.0
load fixtures/small/uki-harness/helpers

HOOKS="$BATS_TEST_DIRNAME/../contrib/kernel-hooks"

setup() {
    uki_setup
    export LAMBOOT_UKI_HOOK_LOG="$BATS_TEST_TMPDIR/hook.log"
    ARGV="$BATS_TEST_TMPDIR/argv"
    # tool_exits CODE [MESSAGE]: the stub tool records one argument per line and exits CODE.
    tool_exits() {
        uki_stub_on_path lamboot-uki-build "printf '%s\n' \"\$@\" >> '$ARGV'; printf -- '---\n' >> '$ARGV'; [ -n '${2:-}' ] && echo '${2:-}'; exit $1"
    }
    tool_exits 0
}

args_of_call() { awk -v n="$1" 'BEGIN { c = 1 } $0 == "---" { c++; next } c == n' "$ARGV" | paste -sd' '; }

@test "the Debian postinst hook run with a version calls install --kernel VERSION" {
    run "$HOOKS/debian/postinst.d/zz-lamboot-uki" 6.8.12-amd64 /boot/vmlinuz-6.8.12-amd64
    [ "$status" -eq 0 ]
    [ "$(args_of_call 1)" = "install --auto --kernel 6.8.12-amd64" ]
}

@test "the Debian postrm hook calls remove --kernel VERSION" {
    run "$HOOKS/debian/postrm.d/zz-lamboot-uki" 6.8.10-amd64
    [ "$status" -eq 0 ]
    [ "$(args_of_call 1)" = "remove --auto --kernel 6.8.10-amd64" ]
}

@test "every hook exits 0 when the tool fails, and the failure is logged and said on stderr" {
    local code
    for code in 1 4 7 8 127 137; do
        tool_exits "$code" "refused: no initramfs"
        run --separate-stderr "$HOOKS/debian/postinst.d/zz-lamboot-uki" 6.8.12-amd64
        [ "$status" -eq 0 ]
        [[ "$stderr" == *"no UKI was installed for 6.8.12-amd64 (exit $code)"* ]]
        grep -q "install failed with exit $code: refused: no initramfs" "$LAMBOOT_UKI_HOOK_LOG"
    done
    tool_exits 4 "the running kernel"
    run --separate-stderr "$HOOKS/debian/postrm.d/zz-lamboot-uki" 6.8.12-amd64
    [ "$status" -eq 0 ]
    grep -q "remove failed with exit 4" "$LAMBOOT_UKI_HOOK_LOG"
    run --separate-stderr "$HOOKS/kernel-install/91-lamboot-uki.install" add 6.8.12-amd64 /e
    [ "$status" -eq 0 ]
    printf 'usr/lib/modules/6.8.12-amd64/vmlinuz\n' | "$HOOKS/pacman/lamboot-uki-pacman"
    [ "$?" -eq 0 ]
}

@test "exit 3 (nothing to do) is not a failure and prints nothing on stderr" {
    tool_exits 3
    run --separate-stderr "$HOOKS/debian/postinst.d/zz-lamboot-uki" 6.8.12-amd64
    [ "$status" -eq 0 ]
    [ -z "$stderr" ]
    if grep -q failed "$LAMBOOT_UKI_HOOK_LOG"; then echo "this must not match: grep -q failed $LAMBOOT_UKI_HOOK_LOG"; return 1; fi
}

@test "with no tool installed, or an unwritable log, a hook still exits 0 and the note goes to stderr" {
    rm -f "$BATS_TEST_TMPDIR/bin/lamboot-uki-build"
    PATH="$BATS_TEST_TMPDIR/nobin:/usr/bin:/bin" run --separate-stderr "$HOOKS/debian/postinst.d/zz-lamboot-uki" 6.8.12-amd64
    [ "$status" -eq 0 ]
    grep -q "isn't installed" "$LAMBOOT_UKI_HOOK_LOG"
    tool_exits 1 "boom"
    LAMBOOT_UKI_HOOK_LOG=/nonexistent-dir/log run --separate-stderr "$HOOKS/debian/postinst.d/zz-lamboot-uki" 6.8.12-amd64
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"install failed with exit 1: boom"* ]]
}

@test "a hostile version is one argument and runs nothing" {
    run "$HOOKS/debian/postinst.d/zz-lamboot-uki" "x';touch $BATS_TEST_TMPDIR/PWNED;'" 
    [ "$status" -eq 0 ]
    [ ! -e "$BATS_TEST_TMPDIR/PWNED" ]
    [ "$(awk 'NR == 4' "$ARGV")" = "x';touch $BATS_TEST_TMPDIR/PWNED;'" ]
    run "$HOOKS/kernel-install/91-lamboot-uki.install" add "\$(touch $BATS_TEST_TMPDIR/PWNED2)" /e
    [ ! -e "$BATS_TEST_TMPDIR/PWNED2" ]
}

@test "the kernel-install plugin passes the image, the version and each initramfs that exists" {
    printf 'k' > "$BATS_TEST_TMPDIR/vmlinuz"; printf 'i' > "$BATS_TEST_TMPDIR/initrd"
    run "$HOOKS/kernel-install/91-lamboot-uki.install" add 6.8.12-amd64 /boot/entry "$BATS_TEST_TMPDIR/vmlinuz" "$BATS_TEST_TMPDIR/initrd" /missing/initrd
    [ "$status" -eq 0 ]
    [ "$(args_of_call 1)" = "install --auto --kernel $BATS_TEST_TMPDIR/vmlinuz --uname 6.8.12-amd64 --initrd $BATS_TEST_TMPDIR/initrd" ]
    run "$HOOKS/kernel-install/91-lamboot-uki.install" remove 6.8.10-amd64 /boot/entry
    [ "$(args_of_call 2)" = "remove --auto --kernel 6.8.10-amd64" ]
    : > "$ARGV"
    run "$HOOKS/kernel-install/91-lamboot-uki.install" add 6.8.12-amd64 /boot/entry
    [ "$(args_of_call 1)" = "install --auto --kernel 6.8.12-amd64" ]
    mkdir -p "$BATS_TEST_TMPDIR/stage"; printf 'i' > "$BATS_TEST_TMPDIR/stage/initrd"
    : > "$ARGV"
    KERNEL_INSTALL_STAGING_AREA="$BATS_TEST_TMPDIR/stage" run "$HOOKS/kernel-install/91-lamboot-uki.install" add 6.8.12-amd64 /boot/entry "$BATS_TEST_TMPDIR/vmlinuz"
    [ "$(args_of_call 1)" = "install --auto --kernel $BATS_TEST_TMPDIR/vmlinuz --uname 6.8.12-amd64 --initrd $BATS_TEST_TMPDIR/stage/initrd" ]
}

@test "the kernel-install plugin stands aside when kernel-install builds the UKI itself" {
    KERNEL_INSTALL_LAYOUT=uki run "$HOOKS/kernel-install/91-lamboot-uki.install" add 6.8.12-amd64 /boot/entry
    [ "$status" -eq 0 ]
    [ ! -s "$ARGV" ]
}

@test "the pacman hook installs for a kernel that exists and removes for one that is gone" {
    mkdir -p "$BATS_TEST_TMPDIR/modules/7.3.10-arch1-1"; : > "$BATS_TEST_TMPDIR/modules/7.3.10-arch1-1/vmlinuz"
    printf 'usr/lib/modules/7.3.10-arch1-1/vmlinuz\nusr/lib/modules/7.2.0-arch1-1/vmlinuz\nusr/lib/modules/../etc/vmlinuz\n' \
        | LAMBOOT_UKI_MODULES_DIR="$BATS_TEST_TMPDIR/modules" "$HOOKS/pacman/lamboot-uki-pacman"
    [ "$(args_of_call 1)" = "install --auto --kernel 7.3.10-arch1-1" ]
    [ "$(args_of_call 2)" = "remove --auto --kernel 7.2.0-arch1-1" ]
    [ -z "$(args_of_call 3)" ]
    grep -q "^Exec = /usr/share/lamboot-tools/kernel-hooks/pacman/lamboot-uki-pacman" "$HOOKS/pacman/zz-lamboot-uki.hook"
}

@test "the hooks are executable and shellcheck-clean" {
    local f
    for f in debian/postinst.d/zz-lamboot-uki debian/postrm.d/zz-lamboot-uki kernel-install/91-lamboot-uki.install pacman/lamboot-uki-pacman; do
        [ -x "$HOOKS/$f" ]
        lbt_need shellcheck
        shellcheck "$HOOKS/$f"
    done
    true
}

# install-hook: the package ships the files, a person asks for them to be written.

@test "install-hook refuses a system that has neither ukify nor objcopy, and writes nothing" {
    uki_root; root_can_build
    rm "$ROOT/usr/bin/ukify"
    run "$DRV" install-hook --family debian --hook-dir "$HOOKS" --root "$ROOT" --yes
    [ "$status" -eq 7 ]
    [[ "$output" == *"neither ukify nor objcopy"* ]]
    [ ! -e "$ROOT/etc/kernel/postinst.d/zz-lamboot-uki" ]
}

@test "install-hook refuses a system without the systemd stub" {
    uki_root; root_can_build
    rm "$ROOT/usr/lib/systemd/boot/efi/linuxx64.efi.stub"
    run "$DRV" install-hook --family debian --hook-dir "$HOOKS" --root "$ROOT" --yes
    [ "$status" -eq 7 ]
    [[ "$output" == *"systemd-stub not found"* ]]
}

@test "install-hook writes the Debian pair, refuses to replace a different hook, and --force saves it first" {
    uki_root; root_can_build
    run "$DRV" install-hook --family debian --hook-dir "$HOOKS" --root "$ROOT" --yes
    [ "$status" -eq 0 ]
    [ -x "$ROOT/etc/kernel/postinst.d/zz-lamboot-uki" ]
    [ -x "$ROOT/etc/kernel/postrm.d/zz-lamboot-uki" ]
    cmp "$HOOKS/debian/postinst.d/zz-lamboot-uki" "$ROOT/etc/kernel/postinst.d/zz-lamboot-uki"
    run "$DRV" install-hook --family debian --hook-dir "$HOOKS" --root "$ROOT" --yes
    [ "$status" -eq 0 ]
    printf '#!/bin/sh\necho mine\n' > "$ROOT/etc/kernel/postinst.d/zz-lamboot-uki"
    run "$DRV" install-hook --family debian --hook-dir "$HOOKS" --root "$ROOT" --yes
    [ "$status" -eq 4 ]
    grep -q mine "$ROOT/etc/kernel/postinst.d/zz-lamboot-uki"
    run "$DRV" install-hook --family debian --hook-dir "$HOOKS" --root "$ROOT" --yes --force
    [ "$status" -eq 0 ]
    cmp "$HOOKS/debian/postinst.d/zz-lamboot-uki" "$ROOT/etc/kernel/postinst.d/zz-lamboot-uki"
    [ -n "$(find "$LAMBOOT_BACKUP_ROOT" -name zz-lamboot-uki -path '*files*')" ]
}

@test "install-hook knows the kernel-install and pacman families, --dry-run writes nothing, and a hook directory others can write is refused" {
    uki_root; root_can_build
    run "$DRV" install-hook --family kernel-install --hook-dir "$HOOKS" --root "$ROOT" --yes
    [ "$status" -eq 0 ]
    [ -x "$ROOT/etc/kernel/install.d/91-lamboot-uki.install" ]
    run "$DRV" install-hook --family pacman --hook-dir "$HOOKS" --root "$ROOT" --yes
    [ "$status" -eq 0 ]
    [ -f "$ROOT/etc/pacman.d/hooks/zz-lamboot-uki.hook" ]
    rm -rf "$ROOT/etc/kernel/install.d"
    run "$DRV" install-hook --family kernel-install --hook-dir "$HOOKS" --root "$ROOT" --dry-run
    [ "$status" -eq 0 ]
    [ ! -e "$ROOT/etc/kernel/install.d" ]
    cp -r "$HOOKS" "$BATS_TEST_TMPDIR/open-hooks"; chmod -R go+w "$BATS_TEST_TMPDIR/open-hooks"
    run "$DRV" install-hook --family debian --hook-dir "$BATS_TEST_TMPDIR/open-hooks" --root "$ROOT" --yes
    [ "$status" -eq 4 ]
    run "$DRV" install-hook --family plan9 --hook-dir "$HOOKS" --root "$ROOT"
    [ "$status" -eq 1 ]
}

# A hook runs inside apt, dnf, pacman or kernel-install, where nobody can be asked
# a question: it passes --auto, closes the tool's standard input, and so the tool
# never prompts or opens a terminal. Each family's hook is checked.

stdin_probe() {   # the stub tool records where its standard input points and whether it is a terminal
    uki_stub_on_path lamboot-uki-build "printf '%s\n' \"\$@\" >> '$ARGV'; printf -- '---\n' >> '$ARGV'; readlink /proc/\$\$/fd/0 >> '$BATS_TEST_TMPDIR/stdin.log'; if [ -t 0 ]; then echo tty >> '$BATS_TEST_TMPDIR/stdin.log'; fi; exit \${PROBE_EXIT:-0}"
}

run_each_hook() {   # run_each_hook: every hook once, each with standard input closed inside the command
    bash -c '"$0" 6.8.12-amd64 /boot/vmlinuz <&-' "$HOOKS/debian/postinst.d/zz-lamboot-uki"
    bash -c '"$0" 6.8.10-amd64 <&-' "$HOOKS/debian/postrm.d/zz-lamboot-uki"
    bash -c '"$0" add 6.8.12-amd64 /e <&-' "$HOOKS/kernel-install/91-lamboot-uki.install"
    bash -c '"$0" remove 6.8.10-amd64 /e <&-' "$HOOKS/kernel-install/91-lamboot-uki.install"
    mkdir -p "$BATS_TEST_TMPDIR/mods/7.3.10-arch1-1"; : > "$BATS_TEST_TMPDIR/mods/7.3.10-arch1-1/vmlinuz"
    printf 'usr/lib/modules/7.3.10-arch1-1/vmlinuz\nusr/lib/modules/7.2.0-arch1-1/vmlinuz\n' \
        | LAMBOOT_UKI_MODULES_DIR="$BATS_TEST_TMPDIR/mods" "$HOOKS/pacman/lamboot-uki-pacman"
}

@test "every hook passes --auto to the tool, which gets /dev/null for standard input and no terminal" {
    stdin_probe
    run_each_hook
    # six calls in all: install and remove for each family, and pacman's two
    [ "$(grep -c '^---$' "$ARGV")" -eq 6 ]
    [ "$(grep -c '^--auto$' "$ARGV")" -eq 6 ]
    [ "$(sort -u "$BATS_TEST_TMPDIR/stdin.log")" = "/dev/null" ]
}

@test "every hook treats the tool's exit 3 as a success: no message, no failure in the log, exit 0" {
    local rc
    PROBE_EXIT=3; export PROBE_EXIT
    stdin_probe
    rc=0
    run_each_hook 2> "$BATS_TEST_TMPDIR/err" || rc=$?
    [ "$rc" -eq 0 ]
    [ ! -s "$BATS_TEST_TMPDIR/err" ]
    if grep -q failed "$LAMBOOT_UKI_HOOK_LOG"; then echo "a failure was logged"; return 1; fi
    [ "$(grep -c 'exit 3' "$LAMBOOT_UKI_HOOK_LOG")" -eq 6 ]
}

@test "a hook run on a terminal with an encrypted key and no passphrase source fails fast with exit 7 in the log and no prompt" {
    command -v script >/dev/null 2>&1 || skip "script(1) not installed"
    command -v sbsign >/dev/null 2>&1 && command -v openssl >/dev/null 2>&1 && command -v objcopy >/dev/null 2>&1 || skip "sbsigntool, openssl or objcopy not installed"
    uki_root
    uki_add_kernel 6.8.12-amd64
    openssl genrsa -aes256 -passout pass:lbt-hook-pass -out "$BATS_TEST_TMPDIR/enc.key" 2048 2>/dev/null
    openssl req -x509 -new -key "$BATS_TEST_TMPDIR/enc.key" -passin pass:lbt-hook-pass -out "$BATS_TEST_TMPDIR/enc.crt" -subj /CN=lbt-hook -days 2
    printf 'key = %s\ncert = %s\n' "$BATS_TEST_TMPDIR/enc.key" "$BATS_TEST_TMPDIR/enc.crt" > "$BATS_TEST_TMPDIR/hook.conf"
    chmod 0600 "$BATS_TEST_TMPDIR/hook.conf"
    uki_stub_on_path lamboot-uki-build "exec '$DRV' \"\$@\" --root '$ROOT' --esp '$ESP' --stage-dir '$STAGE' --backend objcopy --config '$BATS_TEST_TMPDIR/hook.conf'"
    run bash -c 'printf "lbt-hook-pass\\n" | timeout 120 script -qefc "$0 6.8.12-amd64 /boot/vmlinuz" /dev/null' "$HOOKS/debian/postinst.d/zz-lamboot-uki"
    [ "$status" -eq 0 ]
    [[ "$output" != *"Passphrase for"* ]]
    grep -q 'install failed with exit 7' "$LAMBOOT_UKI_HOOK_LOG"
    [ -z "$(ls "$ESP/EFI/Linux")" ]
}

@test "each hook looks in /usr/local too, and says on the terminal when the tool isn't found" {
    for f in debian/postinst.d/zz-lamboot-uki debian/postrm.d/zz-lamboot-uki kernel-install/91-lamboot-uki.install pacman/lamboot-uki-pacman; do
        grep -qx 'PATH="$PATH:/usr/local/sbin:/usr/local/bin"' "$HOOKS/$f"
        grep -q "lamboot-uki-build isn't found, so the unified kernel image isn't updated" "$HOOKS/$f"
    done
}
