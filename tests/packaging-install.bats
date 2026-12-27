#!/usr/bin/env bats
# make install, make install-inlined, make install-pve and scripts/install-pve:
# what each puts down, that every installed tool runs from the staged tree
# with nothing in the environment, and that uninstall removes it all.
#
# Everything installs under BATS_TEST_TMPDIR. A DESTDIR stage holds the file
# list; a scratch PREFIX with no DESTDIR holds an install the tools can run
# from, because the library path is set at install time. ENABLE_UNITS=0 keeps
# the install from touching systemd even when the suite runs as root.

load support/helpers
load support/dev-only

setup() {
    lbt_isolate_env
    STAGE="$BATS_TEST_TMPDIR/stage"
    PFX="$BATS_TEST_TMPDIR/prefix"
    mkdir -p "$STAGE" "$PFX"
    MK=(make -C "$LBT_REPO" --no-print-directory ENABLE_UNITS=0 BUILD_DIR="$BATS_TEST_TMPDIR/build")
}

# Every file, link and non-empty directory left under a tree, one per line.
leftovers() { find "$1" -mindepth 1 ! -type d -print -o -type d -empty -print | sort; }
files_of() { (cd "$1" && find . ! -type d | sort); }

clean_run() { env -i PATH=/usr/bin:/bin HOME="$BATS_TEST_TMPDIR" TERM=dumb "$@"; }

@test "install then uninstall leaves no file behind" {
    run "${MK[@]}" install DESTDIR="$STAGE" PREFIX=/usr
    [ "$status" -eq 0 ]
    [ -n "$(files_of "$STAGE")" ]
    run "${MK[@]}" uninstall DESTDIR="$STAGE" PREFIX=/usr
    [ "$status" -eq 0 ]
    [ -z "$(find "$STAGE" ! -type d)" ] || { find "$STAGE" ! -type d >&2; false; }
}

@test "install, install-pve and uninstall leave no file behind" {
    run "${MK[@]}" install DESTDIR="$STAGE" PREFIX=/usr
    [ "$status" -eq 0 ]
    run "${MK[@]}" install-pve DESTDIR="$STAGE" PREFIX=/usr
    [ "$status" -eq 0 ]
    run "${MK[@]}" uninstall DESTDIR="$STAGE" PREFIX=/usr
    [ "$status" -eq 0 ]
    [ -z "$(find "$STAGE" ! -type d)" ] || { find "$STAGE" ! -type d >&2; false; }
}

@test "no directory named for the toolkit survives an uninstall" {
    "${MK[@]}" install DESTDIR="$STAGE" PREFIX=/usr >/dev/null
    "${MK[@]}" install-pve DESTDIR="$STAGE" PREFIX=/usr >/dev/null
    "${MK[@]}" uninstall DESTDIR="$STAGE" PREFIX=/usr >/dev/null
    [ -z "$(find "$STAGE" -name '*lamboot*')" ] || { find "$STAGE" -name '*lamboot*' >&2; false; }
}

@test "install-inlined then uninstall leaves no file behind" {
    run "${MK[@]}" install-inlined DESTDIR="$STAGE" PREFIX=/usr
    [ "$status" -eq 0 ]
    run "${MK[@]}" uninstall DESTDIR="$STAGE" PREFIX=/usr
    [ "$status" -eq 0 ]
    [ -z "$(find "$STAGE" ! -type d)" ] || { find "$STAGE" ! -type d >&2; false; }
}

@test "the package form (alternatives, no library for pve) uninstalls clean too" {
    run "${MK[@]}" install DESTDIR="$STAGE" PREFIX=/usr INSPECT_MODE=alternatives INSTALL_FIRMWARE=0
    [ "$status" -eq 0 ]
    run "${MK[@]}" install-pve DESTDIR="$STAGE" PREFIX=/usr PVE_WITH_LIB=0
    [ "$status" -eq 0 ]
    run "${MK[@]}" uninstall DESTDIR="$STAGE" PREFIX=/usr INSPECT_MODE=alternatives
    [ -z "$(find "$STAGE" ! -type d)" ] || { find "$STAGE" ! -type d >&2; false; }
}

@test "install-pve alone, then uninstall-pve, leaves no file behind" {
    run "${MK[@]}" install-pve DESTDIR="$STAGE" PREFIX=/usr
    [ "$status" -eq 0 ]
    run "${MK[@]}" uninstall-pve DESTDIR="$STAGE" PREFIX=/usr
    [ "$status" -eq 0 ]
    [ -z "$(find "$STAGE" ! -type d)" ] || { find "$STAGE" ! -type d >&2; false; }
}

@test "uninstall-pve keeps the library while the core tools are installed" {
    "${MK[@]}" install DESTDIR="$STAGE" PREFIX=/usr >/dev/null
    "${MK[@]}" install-pve DESTDIR="$STAGE" PREFIX=/usr >/dev/null
    "${MK[@]}" uninstall-pve DESTDIR="$STAGE" PREFIX=/usr >/dev/null
    [ -f "$STAGE/usr/lib/lamboot-tools/lamboot-toolkit-lib.sh" ]
    [ -x "$STAGE/usr/bin/lamboot-diagnose" ]
    [ ! -e "$STAGE/usr/bin/lamboot-pve-setup" ]
}

@test "uninstall removes all five pve tools" {
    "${MK[@]}" install-pve DESTDIR="$STAGE" PREFIX=/usr >/dev/null
    local t
    for t in setup fleet migrate monitor ovmf-vars; do
        [ -x "$STAGE/usr/bin/lamboot-pve-$t" ] || { echo "not installed: lamboot-pve-$t" >&2; false; }
    done
    "${MK[@]}" uninstall DESTDIR="$STAGE" PREFIX=/usr >/dev/null
    for t in setup fleet migrate monitor ovmf-vars; do
        [ ! -e "$STAGE/usr/bin/lamboot-pve-$t" ] || { echo "left behind: lamboot-pve-$t" >&2; false; }
    done
}

@test "install-pve installs the library the pve tools source" {
    "${MK[@]}" install-pve DESTDIR="$STAGE" PREFIX=/usr >/dev/null
    [ -f "$STAGE/usr/lib/lamboot-tools/lamboot-toolkit-lib.sh" ]
    [ -f "$STAGE/usr/lib/lamboot-tools/lamboot-toolkit-help.sh" ]
}

@test "every installed tool answers --help and --version from a clean environment under any prefix" {
    run "${MK[@]}" install PREFIX="$PFX" INSPECT_MODE=direct
    [ "$status" -eq 0 ]
    run "${MK[@]}" install-pve PREFIX="$PFX"
    [ "$status" -eq 0 ]
    local t name
    for t in "$PFX"/bin/lamboot-*; do
        name=$(basename "$t")
        case "$name" in lamboot-capcheck | lamboot-reader) continue ;; esac
        run clean_run "$t" --help
        [ "$status" -eq 0 ] || { echo "$name --help exited $status: $output" >&2; false; }
        run clean_run "$t" --version
        [ "$status" -eq 0 ] || { echo "$name --version exited $status: $output" >&2; false; }
    done
}

@test "the pve tools find their library under the install prefix with no environment variable" {
    "${MK[@]}" install-pve PREFIX="$PFX" >/dev/null
    grep -qE "(LAMBOOT_LIB_DIR:-|_lamboot_lib_dirs=\()$PFX/lib/lamboot-tools" "$PFX/bin/lamboot-pve-setup"
    grep -qE "(LAMBOOT_LIB_DIR:-|_lamboot_lib_dirs=\()$PFX/lib/lamboot-tools" "$PFX/bin/lamboot-pve-fleet"
    run clean_run "$PFX/bin/lamboot-pve-setup" --version
    [ "$status" -eq 0 ]
    run clean_run "$PFX/bin/lamboot-pve-fleet" --version
    [ "$status" -eq 0 ]
    run clean_run "$PFX/bin/lamboot-pve-migrate" --version
    [ "$status" -eq 0 ]
}

@test "scripts/install-pve runs with no make on the PATH and gives the same files as make install-pve" {
    local bin="$BATS_TEST_TMPDIR/nomake" c
    mkdir -p "$bin"
    for c in sh sed awk install find cp rm rmdir dirname basename chmod cat mkdir mktemp; do
        ln -s "$(command -v "$c")" "$bin/$c"
    done
    run env -i PATH="$bin" DESTDIR="$STAGE" PREFIX=/usr "$LBT_REPO/scripts/install-pve" install
    [ "$status" -eq 0 ]
    mkdir -p "$BATS_TEST_TMPDIR/stage2"
    "${MK[@]}" install-pve DESTDIR="$BATS_TEST_TMPDIR/stage2" PREFIX=/usr >/dev/null
    diff -r "$STAGE" "$BATS_TEST_TMPDIR/stage2"
    run env -i PATH="$bin" DESTDIR="$STAGE" PREFIX=/usr "$LBT_REPO/scripts/install-pve" uninstall
    [ "$status" -eq 0 ]
    [ -z "$(find "$STAGE" ! -type d)" ]
}

@test "the install holds the inspect unit, the sample units and the examples" {
    "${MK[@]}" install DESTDIR="$STAGE" PREFIX=/usr >/dev/null
    [ -f "$STAGE/usr/lib/systemd/system/lamboot-inspect.service" ]
    [ -f "$STAGE/usr/share/doc/lamboot-tools/examples/systemd/lamboot-diagnose-report.timer" ]
    [ -f "$STAGE/usr/share/doc/lamboot-tools/examples/systemd/lamboot-diagnose-report.service" ]
}

@test "a staged install enables nothing and the sample units stay out of the unit directory" {
    "${MK[@]}" install DESTDIR="$STAGE" PREFIX=/usr >/dev/null
    [ -z "$(find "$STAGE" -path '*system/*.wants*' -o -name 'lamboot-diagnose-report*' -path '*lib/systemd*')" ]
}

@test "the pve install holds the monitor units, the hookscript and the tmpfiles snippet, and enables nothing" {
    "${MK[@]}" install-pve DESTDIR="$STAGE" PREFIX=/usr >/dev/null
    [ -f "$STAGE/usr/lib/systemd/system/lamboot-monitor.service" ]
    [ -f "$STAGE/usr/lib/systemd/system/lamboot-monitor.timer" ]
    [ -f "$STAGE/usr/lib/systemd/system/lamboot-pve-monitor.service" ]
    [ -x "$STAGE/usr/share/lamboot-toolkit-pve/lamboot-hookscript.pl" ]
    grep -q '^d /var/log/lamboot' "$STAGE/usr/lib/tmpfiles.d/lamboot-toolkit-pve.conf"
    [ -z "$(find "$STAGE" -name '*.wants')" ]
}

@test "the core install carries no pve man page and the pve install carries them" {
    "${MK[@]}" install DESTDIR="$STAGE" PREFIX=/usr >/dev/null
    [ -z "$(find "$STAGE/usr/share/man" -name 'lamboot-pve-*')" ]
    "${MK[@]}" install-pve DESTDIR="$STAGE" PREFIX=/usr >/dev/null
    [ -f "$STAGE/usr/share/man/man1/lamboot-pve-setup.1" ]
}

@test "in alternatives mode lamboot-inspect is not a file on PATH and has no man page of its own" {
    lbt_unless_repacked tools/lamboot-inspect-alternative
    "${MK[@]}" install DESTDIR="$STAGE" PREFIX=/usr INSPECT_MODE=alternatives >/dev/null
    [ ! -e "$STAGE/usr/bin/lamboot-inspect" ]
    [ ! -e "$STAGE/usr/share/man/man1/lamboot-inspect.1" ]
    [ -x "$STAGE/usr/lib/lamboot-tools/lamboot-inspect-alternative" ]
    [ -f "$STAGE/usr/lib/lamboot-tools/man/lamboot-inspect.1.gz" ]
    [ -x "$STAGE/usr/lib/lamboot-tools/lamboot-inspect" ]
}

@test "scripts/enable-units changes nothing without root and says what to run" {
    [ "$(id -u)" -ne 0 ] || skip "runs as root: it would enable units"
    run "$LBT_REPO/scripts/enable-units" enable lamboot-inspect.service
    [ "$status" -eq 0 ]
    [[ "$output" == *"systemctl enable lamboot-inspect.service"* ]]
}

# The units name the monitor by a placeholder the installers fill in, so the
# unit starts the file the same install put down (LABQ-02). A DESTDIR stage
# holds the units; the path inside them is the real one, without the stage.
unit_exec() { grep -h '^ExecStart=' "$1" | sed -E 's/^ExecStart=([^ ]*).*/\1/'; }

install_pve_both_ways() {
    # $@: the variables to give both installers
    local fake="$BATS_TEST_TMPDIR/nomake" c
    mkdir -p "$fake" "$BATS_TEST_TMPDIR/stage-script"
    for c in sh sed awk install find cp rm rmdir dirname basename chmod cat mkdir mktemp; do
        ln -sf "$(command -v "$c")" "$fake/$c"
    done
    "${MK[@]}" install-pve DESTDIR="$STAGE" "$@" >/dev/null
    env -i PATH="$fake" DESTDIR="$BATS_TEST_TMPDIR/stage-script" "$@" "$LBT_REPO/scripts/install-pve" install >/dev/null
}

@test "the monitor units run the tool where the install put it, under the default prefix" {
    install_pve_both_ways
    for stage in "$STAGE" "$BATS_TEST_TMPDIR/stage-script"; do
        for unit in lamboot-monitor.service lamboot-pve-monitor.service; do
            f="$stage/usr/local/lib/systemd/system/$unit"
            [ -f "$f" ]
            [ "$(unit_exec "$f")" = "/usr/local/bin/lamboot-pve-monitor" ]
            [ -x "$stage/usr/local/bin/lamboot-pve-monitor" ]
            ! grep -q '@BINDIR@' "$f"
        done
    done
}

@test "the monitor units run /usr/bin under the packages' prefix" {
    install_pve_both_ways PREFIX=/usr
    for stage in "$STAGE" "$BATS_TEST_TMPDIR/stage-script"; do
        for unit in lamboot-monitor.service lamboot-pve-monitor.service; do
            [ "$(unit_exec "$stage/usr/lib/systemd/system/$unit")" = "/usr/bin/lamboot-pve-monitor" ]
        done
        [ -x "$stage/usr/bin/lamboot-pve-monitor" ]
    done
}

@test "the monitor units follow another prefix and an explicit BINDIR" {
    install_pve_both_ways PREFIX=/opt/lbt
    for stage in "$STAGE" "$BATS_TEST_TMPDIR/stage-script"; do
        [ "$(unit_exec "$stage/opt/lbt/lib/systemd/system/lamboot-pve-monitor.service")" = "/opt/lbt/bin/lamboot-pve-monitor" ]
        [ -x "$stage/opt/lbt/bin/lamboot-pve-monitor" ]
    done
    rm -rf "$STAGE" "$BATS_TEST_TMPDIR/stage-script"
    mkdir -p "$STAGE"
    install_pve_both_ways PREFIX=/usr BINDIR=/srv/tools/bin
    for stage in "$STAGE" "$BATS_TEST_TMPDIR/stage-script"; do
        [ "$(unit_exec "$stage/usr/lib/systemd/system/lamboot-monitor.service")" = "/srv/tools/bin/lamboot-pve-monitor" ]
        [ -x "$stage/srv/tools/bin/lamboot-pve-monitor" ]
    done
}

@test "the continuous monitor unit is installed beside the oneshot, enabled by neither, and removed with them" {
    install_pve_both_ways PREFIX=/usr
    for stage in "$STAGE" "$BATS_TEST_TMPDIR/stage-script"; do
        [ -f "$stage/usr/lib/systemd/system/lamboot-pve-monitor.service" ]
        [ -z "$(find "$stage" -name '*.wants*')" ]
    done
    "${MK[@]}" uninstall-pve DESTDIR="$STAGE" PREFIX=/usr >/dev/null
    [ ! -e "$STAGE/usr/lib/systemd/system/lamboot-pve-monitor.service" ]
    env -i PATH="$BATS_TEST_TMPDIR/nomake" DESTDIR="$BATS_TEST_TMPDIR/stage-script" PREFIX=/usr "$LBT_REPO/scripts/install-pve" uninstall >/dev/null
    [ -z "$(find "$BATS_TEST_TMPDIR/stage-script" ! -type d)" ]
}

@test "every packaged unit's ExecStart names a file the same install holds" {
    "${MK[@]}" install-pve DESTDIR="$STAGE" PREFIX=/usr PVE_WITH_LIB=0 >/dev/null
    for f in "$STAGE"/usr/lib/systemd/system/lamboot-*monitor*.service; do
        [ -x "$STAGE$(unit_exec "$f")" ] || { echo "$f runs $(unit_exec "$f"), which isn't installed" >&2; false; }
    done
}

@test "uninstall removes the directories the install created, and leaves a clean stage (LABQ-10)" {
    install_pve_both_ways
    for stage in "$STAGE" "$BATS_TEST_TMPDIR/stage-script"; do
        [ -d "$stage/usr/local/share/man/man1" ]
    done
    "${MK[@]}" uninstall-pve DESTDIR="$STAGE" >/dev/null
    env -i PATH="$BATS_TEST_TMPDIR/nomake" DESTDIR="$BATS_TEST_TMPDIR/stage-script" "$LBT_REPO/scripts/install-pve" uninstall >/dev/null
    for stage in "$STAGE" "$BATS_TEST_TMPDIR/stage-script"; do
        [ -z "$(find "$stage" -mindepth 1)" ] || { find "$stage" -mindepth 1 >&2; false; }
    done
}

@test "uninstall keeps a directory that existed before the install, even when it is empty now" {
    mkdir -p "$STAGE/usr/local/share/doc" "$STAGE/usr/local/lib"
    "${MK[@]}" install-pve DESTDIR="$STAGE" >/dev/null
    "${MK[@]}" uninstall-pve DESTDIR="$STAGE" >/dev/null
    [ -d "$STAGE/usr/local/share/doc" ]
    [ -d "$STAGE/usr/local/lib" ]
    [ ! -e "$STAGE/usr/local/lib/systemd" ]
    [ ! -e "$STAGE/usr/local/share/man/man1" ]
}

@test "uninstall never removes a directory that holds something the install didn't put there" {
    install_pve_both_ways
    mkdir -p "$STAGE/usr/local/share/man/man1" "$STAGE/usr/local/lib/systemd/system"
    printf x > "$STAGE/usr/local/share/man/man1/other.1"
    printf x > "$STAGE/usr/local/lib/systemd/other.service"
    "${MK[@]}" uninstall-pve DESTDIR="$STAGE" >/dev/null
    [ -f "$STAGE/usr/local/share/man/man1/other.1" ]
    [ -f "$STAGE/usr/local/lib/systemd/other.service" ]
    [ ! -e "$STAGE/usr/local/lib/lamboot-tools" ]
}

@test "a second install and an uninstall still remove the directories the first one created" {
    "${MK[@]}" install-pve DESTDIR="$STAGE" >/dev/null
    "${MK[@]}" install-pve DESTDIR="$STAGE" >/dev/null
    "${MK[@]}" uninstall-pve DESTDIR="$STAGE" >/dev/null
    [ -z "$(find "$STAGE" -mindepth 1)" ] || { find "$STAGE" -mindepth 1 >&2; false; }
}

# ── an armed GRUB removal runs lamboot-migrate at the next boot ──────────

@test "uninstall cancels an armed removal that runs this copy, and leaves another copy's alone" {
    local pfx="$BATS_TEST_TMPDIR/pfx" armed="$BATS_TEST_TMPDIR/armed.json" log="$BATS_TEST_TMPDIR/calls"
    local mk=("${MK[@]}" PREFIX="$pfx" GRUB_ARMED="$armed")
    for other in /usr/bin/lamboot-migrate "$pfx/bin/lamboot-migrate"; do
        "${mk[@]}" install >/dev/null
        printf '#!/bin/sh\necho "$*" >> "%s"\n' "$log" > "$pfx/bin/lamboot-migrate"
        printf '{\n "tool_path": "%s"\n}\n' "$other" > "$armed"
        : > "$log"
        run "${mk[@]}" uninstall
        [ "$status" -eq 0 ] || { echo "$output" >&2; false; }
        if [ "$other" = /usr/bin/lamboot-migrate ]; then
            [ ! -s "$log" ]
        else
            [ "$(cat "$log")" = "remove-grub --disarm" ]
        fi
        [ ! -e "$pfx/bin/lamboot-migrate" ]
    done
}

@test "every package's removal script cancels an armed removal that runs its copy" {
    lbt_checkout_only packaging/deb
    local f script armed="$BATS_TEST_TMPDIR/armed.json" log="$BATS_TEST_TMPDIR/calls" stub="$BATS_TEST_TMPDIR/lamboot-migrate"
    printf '#!/bin/sh\necho "$*" >> "%s"\n' "$log" > "$stub"
    chmod +x "$stub"
    printf '{\n "tool_path": "%s"\n}\n' "$stub" > "$armed"
    for f in deb/debian/lamboot-migrate.prerm debian-main/debian/lamboot-tools.prerm aur/lamboot-tools-bin/lamboot-tools-bin.install \
             rpm/lamboot-tools.spec rpm/lamboot-tools-bin.spec rpm/lamboot-migrate-standalone.spec; do
        script=$(awk '/# An armed GRUB removal/ { on = 1 } on { print } on && /^ *fi$/ { exit }' "$LBT_REPO/packaging/$f")
        [ -n "$script" ] || { echo "$f has no disarm step" >&2; false; }
        script=${script//\/var\/lib\/lamboot-tools\/remove-grub.armed.json/$armed}
        script=${script//\/usr\/bin\/lamboot-migrate/$stub}
        : > "$log"
        # The deb scripts name no path (lintian); the stub is first on PATH.
        PATH="$BATS_TEST_TMPDIR:$PATH" sh -e -c "$script"
        [ "$(cat "$log")" = "remove-grub --disarm" ] || { echo "$f didn't disarm" >&2; false; }
    done
}

# A clone or an unpacked tarball belongs to a user, and `sudo make install`
# from it must not hand that user files root runs: the offline boot-entry
# writer refuses one that isn't root's.
@test "no copy the install makes keeps the source's owner" {
    mkdir -p "$BATS_TEST_TMPDIR/bin"
    printf '#!/bin/sh\necho "$*" >> "%s"\nexec %s "$@"\n' "$BATS_TEST_TMPDIR/cp.log" "$(command -v cp)" > "$BATS_TEST_TMPDIR/bin/cp"
    chmod +x "$BATS_TEST_TMPDIR/bin/cp"
    PATH="$BATS_TEST_TMPDIR/bin:$PATH" run "${MK[@]}" install DESTDIR="$STAGE" PREFIX=/usr
    [ "$status" -eq 0 ]
    grep -q lamboot_toolkit "$BATS_TEST_TMPDIR/cp.log"
    ! grep -E '(^| )-[a-zA-Z]*a' "$BATS_TEST_TMPDIR/cp.log" | grep -v -- '--no-preserve=ownership'
}
