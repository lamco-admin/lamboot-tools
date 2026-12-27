#!/usr/bin/env bats
# Every `help SUBCOMMAND` page names its own tool's reference page on lamco.ai.
# The address comes from the help library (and its Python mirror), never from a
# tool. The three tools mirrored from lamboot-dev are changed there.

load support/helpers

setup() {
    lbt_isolate_env
    lbt_need jq
    BASE="https://lamco.ai/products/lamboot-tools/tools"
}

# page_of TOOL [SUBCOMMAND]: where its help points. lamboot-migrate has a page
# of its own, and GRUB removal has one under it.
page_of() {
    case "$1" in
        lamboot-migrate)
            case "${2:-}" in
                remove-grub|remove-grub-armed) printf '%s' "${BASE%/tools}/migrate/grub-removal/" ;;
                *) printf '%s' "${BASE%/tools}/migrate/" ;;
            esac ;;
        *) printf '%s/%s/' "$BASE" "$1" ;;
    esac
}

# every_tool: the tools of this tree that are written here, one path per line.
every_tool() {
    local f
    for f in "$LBT_REPO"/tools/lamboot-* "$LBT_REPO"/pve/tools/lamboot-pve-{fleet,migrate,setup}; do
        case "${f##*/}" in
            lamboot-inspect|lamboot-inspect-alternative) continue ;;
        esac
        [ -f "$f" ] && printf '%s\n' "$f"
    done
}

@test "every subcommand of every tool is documented at its tool's reference page" {
    local tool name reg sub url bad="" n=0
    while IFS= read -r tool; do
        name=${tool##*/}
        reg=$("$tool" --dump-registry </dev/null)
        while IFS=$'\t' read -r sub url; do
            [ "$url" = "$(page_of "$name" "$sub")" ] || bad+="$name $sub: $url"$'\n'
        done < <(jq -r '.subcommands[] | [.name, .doc_url] | @tsv' <<<"$reg")
        n=$((n + 1))
    done < <(every_tool)
    [ "$n" -ge 13 ]
    [ -z "$bad" ] || { echo "$bad" >&2; false; }
}

@test "every help page ends with that address" {
    local tool name sub page
    while IFS= read -r tool; do
        name=${tool##*/}
        sub=$("$tool" --dump-registry </dev/null | jq -r '.subcommands[0].name // empty')
        [ -n "$sub" ] || { echo "$name registers no subcommand" >&2; false; }
        page=$("$tool" help "$sub" </dev/null)
        [[ "$page" == *"DOCUMENTATION:"*"  $(page_of "$name" "$sub")"* ]] || { echo "$name help $sub:" >&2; echo "$page" >&2; false; }
    done < <(every_tool)
}

@test "no tool carries an address of its own" {
    cd "$LBT_REPO"
    run grep -rnE -e '--doc-url|doc_url="http|(^|[^_A-Z])DOC_URL[ =]|lamboot\.dev' tools/lamboot-* tools/lamboot_nvram pve/tools/lamboot-pve-{fleet,migrate,setup}
    [ "$status" -eq 1 ] || { echo "$output" >&2; false; }
}

@test "the Python tools' base is the help library's" {
    local bash_base py_base
    bash_base=$(sed -n 's/^LAMBOOT_TOOL_DOC_BASE="\(.*\)"$/\1/p' "$LBT_REPO/lib/lamboot-toolkit-help.sh")
    py_base=$(sed -n 's/^TOOL_DOC_BASE = "\(.*\)"$/\1/p' "$LBT_REPO/tools/lamboot_toolkit/registry.py")
    [ "$bash_base" = "$BASE" ]
    [ "$py_base" = "$BASE" ]
}

@test "the two GRUB removal subcommands name the GRUB removal page" {
    local sub page
    for sub in remove-grub remove-grub-armed; do
        page=$("$LBT_REPO/tools/lamboot-migrate" help "$sub" </dev/null)
        [[ "$page" == *"DOCUMENTATION:"*"  $(page_of lamboot-migrate "$sub")"* ]] || { echo "$page" >&2; false; }
    done
}
