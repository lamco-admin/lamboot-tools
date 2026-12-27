#!/usr/bin/env bats
# A real install, run with no way back to the source tree. The other suites run
# the tools from the checkout, where every data file sits beside them, so a file
# no install rule writes passes all of them and fails on every installed system.
#
# Four installs: the sourced and the inlined form, each under /usr (a DESTDIR
# stage, laid over the real /usr in a bubblewrap sandbox with the checkout
# hidden) and under a scratch prefix (run where it is). The Proxmox companion is
# installed into each. Nothing here can change the system: the sandboxed runs
# see it read-only, and the other commands only read.

load support/helpers
load support/dev-only

FORMS="usr-sourced usr-inlined prefix-sourced prefix-inlined"

setup_file() {
    export STAGED="$BATS_FILE_TMPDIR"
    local repo form target
    repo=$(cd "$BATS_TEST_DIRNAME/.." && pwd)
    for form in $FORMS; do
        local mk=(make -C "$repo" --no-print-directory ENABLE_UNITS=0 BUILD_DIR="$STAGED/build-$form")
        case "$form" in *-inlined) target=install-inlined ;; *) target=install ;; esac
        case "$form" in
            usr-*)
                "${mk[@]}" "$target" DESTDIR="$STAGED/$form" PREFIX=/usr >"$STAGED/$form.log" 2>&1
                "${mk[@]}" install-pve DESTDIR="$STAGED/$form" PREFIX=/usr >>"$STAGED/$form.log" 2>&1 ;;
            *)
                "${mk[@]}" "$target" PREFIX="$STAGED/$form" >"$STAGED/$form.log" 2>&1
                "${mk[@]}" install-pve PREFIX="$STAGED/$form" >>"$STAGED/$form.log" 2>&1 ;;
        esac
    done
}

setup() {
    lbt_isolate_env
    cd "$BATS_TEST_TMPDIR" || return 1
    FAILED=""
}

# The root of a form's installed files: the /usr of a stage, or the prefix.
tree_of() {
    case "$1" in
        usr-*) printf '%s' "$STAGED/$1/usr" ;;
        *) printf '%s' "$STAGED/$1" ;;
    esac
}

need_overlay() {
    lbt_need bwrap
    mkdir -p "$BATS_TEST_TMPDIR/probe"
    bwrap --unshare-pid --ro-bind / / --overlay-src /usr --overlay-src "$BATS_TEST_TMPDIR/probe" --ro-overlay /usr --proc /proc true 2>/dev/null \
        || skip "bubblewrap can't lay a tree over /usr or mount /proc here (it needs 0.11, user namespaces and an unmasked /proc)"
}

# staged FORM CMD...: run CMD as an installed system would see it.
staged() {
    local form="$1"
    shift
    local unset=(env -u LAMBOOT_LIB_DIR -u LAMBOOT_FINDINGS_DIR -u LAMBOOT_TOOLKIT_VERSION)
    case "$form" in
        usr-*)
            # The root is new and empty, so the checkout isn't in it, and every
            # directory above an installed file belongs to the user running
            # the test: the tools refuse a library that "nobody" owns, which is
            # how real root's directories look in a user namespace.
            bwrap --die-with-parent --unshare-net --unshare-pid --tmpfs / \
                --overlay-src /usr --overlay-src "$STAGED/$form/usr" --ro-overlay /usr \
                --symlink usr/bin /bin --symlink usr/sbin /sbin --symlink usr/lib /lib \
                --symlink usr/lib64 /lib64 --ro-bind /etc /etc --ro-bind-try /sys /sys \
                --dev /dev --proc /proc --tmpfs /run --tmpfs /tmp \
                --bind "$BATS_TEST_TMPDIR" "$BATS_TEST_TMPDIR" --chdir "$BATS_TEST_TMPDIR" \
                "${unset[@]}" "$@" </dev/null ;;
        *) "${unset[@]}" PATH="$STAGED/$form/bin:$PATH" "$@" </dev/null ;;
    esac
}

# planned FORM SETUP TOOL ARG...: the installed TOOL's own code with its root and
# lock steps replaced, for a dry run that reads what the real one reads. SETUP
# is a directory put ahead on PATH.
planned() {
    local form="$1" dir="$2" tool="$3"
    shift 3
    staged "$form" bash -c '
        PATH="$1:$PATH"; exe=$(command -v "$2"); shift 2
        . <(grep -v "^main \"\$@\"$" "$exe")
        maybe_escalate() { :; }; require_root() { :; }; acquire_run_lock() { :; }
        main "$@"' "$(staged "$form" bash -c 'command -v "$1"' bash "$tool")" "$dir" "$tool" "$@"
}

# expect FORM WANT-CODES PATTERN CMD...: note a failure and go on, so one run
# names everything that is wrong.
expect() {
    local form="$1" codes="$2" pattern="$3" out rc=0
    shift 3
    if [[ "$1" == planned ]]; then
        shift
        out=$(planned "$form" "$@" 2>&1) || rc=$?
    else
        out=$(staged "$form" "$@" 2>&1) || rc=$?
    fi
    if [[ " $codes " != *" $rc "* ]]; then
        FAILED+="$form: $* exited $rc: ${out:0:300}"$'\n'
    elif [[ -n "$pattern" && "$out" != *$pattern* ]]; then
        FAILED+="$form: $* didn't print '$pattern': ${out:0:300}"$'\n'
    fi
}

verdict() { [[ -z "$FAILED" ]] || { printf '%s' "$FAILED" >&2; return 1; }; }

installed_tools() {
    local f
    for f in "$(tree_of "$1")"/bin/lamboot-*; do
        case "${f##*/}" in lamboot-capcheck | lamboot-reader) continue ;; esac
        printf '%s\n' "${f##*/}"
    done
}

# every_tool_answers FORM
every_tool_answers() {
    local form="$1" t sub subs
    for t in $(installed_tools "$form"); do
        expect "$form" 0 "" "$t" --version
        expect "$form" 0 "" "$t" --help
        subs=$(staged "$form" "$t" --dump-registry 2>/dev/null | jq -r '.subcommands[]?.name') || subs=""
        [[ -n "$subs" ]] || FAILED+="$form: $t --dump-registry names no subcommand"$'\n'
        for sub in $subs; do
            expect "$form" 0 "" "$t" "$sub" --help
        done
        if grep -qx help <<<"$subs"; then expect "$form" 0 "" "$t" help; fi
    done
}

# every_tool_reads_its_data FORM: one harmless command per tool that reaches a
# file the install has to have written.
every_tool_reads_its_data() {
    local form="$1" tree version pages finding stub="$BATS_TEST_TMPDIR/stubs-$1"
    case "$form" in usr-*) tree=/usr ;; *) tree=$(tree_of "$form") ;; esac
    version=$(awk -F'"' '/^(readonly )?LAMBOOT_TOOLKIT_VERSION="/ { print $2; exit }' "$LBT_LIB")
    pages=$(find "$LBT_REPO/docs/findings" -maxdepth 1 -name '*.md' ! -name INDEX.md ! -name README.md | wc -l)

    expect "$form" 0 "# esp.free_space" lamboot-diagnose explain esp.free_space
    expect "$form" 0 "# fleet.vm." lamboot-diagnose explain fleet.vm.101.integration
    expect "$form" 0 "" lamboot-diagnose explain --list
    [[ "$(staged "$form" lamboot-diagnose explain --list 2>/dev/null | wc -l)" -eq "$pages" ]] \
        || FAILED+="$form: explain --list doesn't list the $pages pages"$'\n'
    expect "$form" 0 "# esp.free_space" lamboot-toolkit explain esp.free_space
    expect "$form" 0 "" lamboot-toolkit verify

    # The doctor reads policy-default.toml to plan. The scan is canned, and the
    # tools it would call are stand-ins that only say they ran.
    mkdir -p "$stub"
    finding='{"id":"fstab.esp_entry","category":"fstab","severity":"error","status":"fail","title":"t","message":"m","context":{},"remediation":{"summary":"s","command":"","doc_url":"u","action":{"argv":["lamboot-repair","--fix-fstab"],"risk":"moderate"}}}'
    jq -nc --argjson f "$finding" '{schema_version:"v1",tool:"lamboot-diagnose",version:"0",toolkit_version:"0",timestamp:"2026-01-01T00:00:00Z",host:"h",run_id:"2026-01-01T00-00-00-abcdef",command:"lamboot-diagnose",dry_run:false,exit_code:2,summary:{status:"fail",findings_total:1,findings_by_severity:{critical:0,error:1,warning:0,info:0}},findings:[$f],actions_taken:[],backup_dir:null}' >"$stub/report.json"
    printf '#!/bin/sh\ncat "%s"\nexit 2\n' "$stub/report.json" >"$stub/lamboot-diagnose"
    printf '#!/bin/sh\necho "stand-in: $0 $*"\n' >"$stub/lamboot-repair"
    cp "$stub/lamboot-repair" "$stub/lamboot-esp"
    chmod +x "$stub"/lamboot-*
    expect "$form" "0 2 3" "fstab.esp_entry" planned "$stub" lamboot-doctor --dry-run --json

    # Libraries a tool loads only when it needs them.
    expect "$form" 0 "bls_writer.py" bash -c 'export LAMBOOT_LIB_DIR="$1"; . "$1/lamboot-toolkit-lib.sh"; . "$1/lamboot-offline-sandbox.sh"; _osb_writer_path' bash "$tree/lib/lamboot-tools"
    # Without systemd's stub on this machine the hook step names the package.
    if compgen -G '/usr/lib/systemd/boot/efi/linux*.efi.stub' > /dev/null; then
        expect "$form" 0 "zz-lamboot-uki" planned "$stub" lamboot-uki-build install-hook --dry-run --family debian
    else
        expect "$form" 7 "install systemd-boot-efi" planned "$stub" lamboot-uki-build install-hook --dry-run --family debian
    fi
    expect "$form" 0 "install -m 0755" bash -c 'exe=$(command -v lamboot-pve-setup); . "$exe"; hookscript_fix'
    expect "$form" 0 "" lamboot-backup list --json
    expect "$form" 0 "" lamboot-signing-keys status --json
    expect "$form" "0 2 3" "" lamboot-migrate status --json
    expect "$form" 0 "$version" lamboot-nvram --version
    expect "$form" 0 "lamboot-tools $version" lamboot-pve-monitor --version
    expect "$form" 0 "lamboot-tools $version" lamboot-pve-ovmf-vars --version
    # Debian's source leaves lamboot-inspect out; it is LamBoot's.
    if [[ -f "$LBT_REPO/tools/lamboot-inspect" ]]; then
        expect "$form" "0 2" "" lamboot-inspect diagnose --path "$BATS_TEST_TMPDIR/trust.log"
    fi
}

prepare() {
    cp "$LBT_REPO/tests/fixtures/small/diagnose-common/trust-lvm-ubuntu.log" "$BATS_TEST_TMPDIR/trust.log"
}

@test "installed under /usr, sourced: every tool and subcommand answers" {
    need_overlay
    lbt_need jq
    every_tool_answers usr-sourced
    verdict
}

@test "installed under /usr, inlined: every tool and subcommand answers" {
    need_overlay
    lbt_need jq
    every_tool_answers usr-inlined
    verdict
}

@test "installed under a scratch prefix, sourced: every tool and subcommand answers" {
    lbt_need jq
    every_tool_answers prefix-sourced
    verdict
}

@test "installed under a scratch prefix, inlined: every tool and subcommand answers" {
    lbt_need jq
    every_tool_answers prefix-inlined
    verdict
}

@test "installed under /usr, sourced: every tool reads its data files" {
    lbt_unless_repacked tools/lamboot-inspect
    need_overlay
    lbt_need jq python3
    prepare
    every_tool_reads_its_data usr-sourced
    verdict
}

@test "installed under /usr, inlined: every tool reads its data files" {
    lbt_unless_repacked tools/lamboot-inspect
    need_overlay
    lbt_need jq python3
    prepare
    every_tool_reads_its_data usr-inlined
    verdict
}

@test "installed under a scratch prefix, sourced: every tool reads its data files" {
    lbt_unless_repacked tools/lamboot-inspect
    lbt_need jq python3 bwrap
    prepare
    every_tool_reads_its_data prefix-sourced
    verdict
}

@test "installed under a scratch prefix, inlined: every tool reads its data files" {
    lbt_unless_repacked tools/lamboot-inspect
    lbt_need jq python3 bwrap
    prepare
    every_tool_reads_its_data prefix-inlined
    verdict
}

# named_paths TREE: every file of the toolkit's own that the installed programs,
# units and samples name, as a path below the prefix.
named_paths() {
    # Comments are left out, and so is /var/lib, which holds state, not files an
    # install writes.
    grep -rhvE '^[[:space:]]*#' \
        "$1/bin" "$1/lib" "$1/share/lamboot-tools" "$1/share/doc" "$1/share/lamboot-toolkit-pve" 2>/dev/null \
        | grep -ohE '(var/)?(share|lib)/lamboot-(tools|toolkit-pve)(/[A-Za-z0-9_][A-Za-z0-9._-]*)*' \
        | grep -vE '^var/|\.(md|schema\.json)$' | sort -u
    # Library files named by file name alone.
    grep -rhE '^[^#]*(source_lib_file +|\$\{?_lamboot_lib_dir\}?/|\$\{?dir\}?/|_FILE = ")[A-Za-z0-9_]' "$1/bin" "$1/lib" 2>/dev/null \
        | grep -ohE '(lamboot[-_][A-Za-z0-9_-]+\.(sh|tsv)|esp-deploy\.sh|_nvram_set_first_boot\.py|bls_writer\.py|trust_events\.json)' \
        | sort -u
}

@test "every file the installed programs name is one the install wrote" {
    lbt_unless_repacked tools/lamboot-inspect
    local form tree name found missing=""
    for form in $FORMS; do
        tree=$(tree_of "$form")
        while IFS= read -r name; do
            case "$name" in
                */*) [[ -e "$tree/$name" ]] && continue ;;
                *)
                    # An inlined tool carries the shell libraries in itself.
                    [[ "$form" == *-inlined && "$name" == *.sh ]] && continue
                    found=$(find "$tree/lib/lamboot-tools" -name "$name" -print -quit)
                    [[ -n "$found" ]] && continue ;;
            esac
            missing+="$form: $name"$'\n'
        done < <(named_paths "$tree")
        # The sources' own search lists name files beside the checkout too.
        [[ -f "$tree/share/lamboot-tools/policy-default.toml" ]] || missing+="$form: share/lamboot-tools/policy-default.toml"$'\n'
        [[ -f "$tree/share/lamboot-tools/findings/esp.free_space.md" ]] || missing+="$form: share/lamboot-tools/findings/"$'\n'
    done
    [[ -z "$missing" ]] || { printf 'named but not installed:\n%s' "$missing" >&2; return 1; }
}

@test "every program a unit starts or waits for is in the same install" {
    local form root prefix unit path missing=""
    for form in $FORMS; do
        case "$form" in usr-*) root="$STAGED/$form" prefix=usr ;; *) root="" prefix="" ;; esac
        for unit in "$(tree_of "$form")"/lib/systemd/system/*.service "$(tree_of "$form")"/share/doc/lamboot-tools/examples/systemd/*.service; do
            while IFS= read -r path; do
                # Without its source (Debian main) the verdict unit's own
                # condition skips it.
                [[ "${path##*/}" != lamboot-inspect || -f "$LBT_REPO/tools/lamboot-inspect" ]] || continue
                [[ -x "$root$path" ]] || missing+="$form: ${unit##*/} names $path"$'\n'
            done < <(grep -ohE '(/[A-Za-z0-9._-]+)+/bin/lamboot-[a-z-]+' "$unit" | sort -u)
        done
    done
    [[ -z "$missing" ]] || { printf '%s' "$missing" >&2; return 1; }
}
