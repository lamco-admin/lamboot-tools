#!/bin/bash
# lamboot-toolkit-help.sh — help registry driver for lamboot-tools
#
# Single source of truth for per-tool command metadata. Drives three surfaces:
#
#   1. --help (terse, clap-style + after-help summary)
#   2. <tool> help [<subcommand>] (structured deep help)
#   3. man pages (generated via bin/registry-to-man)
#
# Governed by SPEC-LAMBOOT-TOOLKIT-V1.md §10. Changes to the registry schema
# require spec amendment.
#
# Usage pattern in each tool:
#
#     source /usr/lib/lamboot-tools/lamboot-toolkit-help.sh
#
#     register_subcommand \
#         --name "check" \
#         --category "Diagnostics" \
#         --summary "Run ESP health check" \
#         --syntax "lamboot-esp check [--esp PATH]" \
#         --example "sudo lamboot-esp check" \
#         --example "sudo lamboot-esp check --esp /boot/efi --json" \
#         --offline-capable true \
#         --requires-root true \
#         --doc-url "https://github.com/lamco-admin/lamboot-tools"
#
#     dispatch_help "$@"
#
# The registry lives in LAMBOOT_HELP_REGISTRY (newline-separated records,
# each record is tab-separated fields). Bash 3.2-compatible (no associative
# array requirement).

LAMBOOT_HELP_REGISTRY=""

# Record separator is ASCII 0x1F (US, Unit Separator). Tab cannot be used
# because bash `read` collapses consecutive whitespace IFS characters,
# which drops empty fields. 0x1F is non-whitespace, preserving empties.
readonly LAMBOOT_HELP_FS=$'\x1f'

# Field order in each registry record (0x1F-separated):
#   1. name
#   2. aliases (comma-separated; empty OK)
#   3. category
#   4. summary
#   5. syntax
#   6. args (pipe-separated "name:desc" pairs; empty OK). A literal pipe inside
#      a description is stored as 0x1D, so it can't split the argument; the
#      readers in this file turn it back, and dump_registry_records writes it
#      as "/" for registry-to-man, which splits on pipes.
#   7. examples (double-pipe-separated; empty OK)
#   8. notes
#   9. offline_capable (true/false)
#  10. requires_root (true, false, or "when:TEXT" for a subcommand that needs
#      root only for part of its work, TEXT saying which part; a reader that
#      only knows true and false sees it as false)
#  11. see_also (comma-separated; empty OK)
#  12. doc_url
#  13. maturity (stable/beta/experimental)

# registry_maturity_valid VALUE: exit 0 for the maturity labels the spec allows
# (SPEC-LAMBOOT-TOOLKIT-V1 section 10: stable, beta, experimental), else 1. Set
# LAMBOOT_STRICT_REGISTRY=1 (every test does) and register_subcommand refuses
# anything else instead of storing it.
registry_maturity_valid() {
    case "${1:-}" in stable|beta|experimental) return 0 ;; *) return 1 ;; esac
}

# Where each tool's reference page is: <base>/<tool>/. register_subcommand gives
# every entry its own tool's address, so no tool carries a copy.
# tools/lamboot_toolkit/registry.py mirrors this constant.
LAMBOOT_TOOL_DOC_BASE="https://lamco.ai/products/lamboot-tools/tools"
# lamboot-migrate has a page of its own inside the product.
LAMBOOT_MIGRATE_DOC_URL="https://lamco.ai/products/lamboot-tools/migrate/"
# GRUB removal has a page of its own under it.
LAMBOOT_GRUB_REMOVAL_DOC_URL="${LAMBOOT_MIGRATE_DOC_URL}grub-removal/"

register_subcommand() {
    local name="" aliases="" category="" summary="" syntax="" args=""
    local examples="" notes="" offline="false" root="false" see_also=""
    local doc_url="" maturity="stable"

    while [[ $# -gt 0 ]]; do
        # Every flag here takes a value; `shift 2` with one word left fails
        # without shifting and the loop would never end.
        if [[ $# -lt 2 ]]; then
            printf 'register_subcommand: %s needs a value\n' "$1" >&2
            return 1
        fi
        case "$1" in
            --name)             name="$2"; shift 2 ;;
            --alias)            aliases="${aliases:+$aliases,}$2"; shift 2 ;;
            --category)         category="$2"; shift 2 ;;
            --summary)          summary="$2"; shift 2 ;;
            --syntax)           syntax="$2"; shift 2 ;;
            --arg)              args="${args:+$args|}${2//|/$'\x1d'}"; shift 2 ;;
            --example)          examples="${examples:+$examples||}$2"; shift 2 ;;
            --notes)            notes="$2"; shift 2 ;;
            --offline-capable)  offline="$2"; shift 2 ;;
            --requires-root)    root="$2"; shift 2 ;;
            --see-also)         see_also="${see_also:+$see_also,}$2"; shift 2 ;;
            --doc-url)          doc_url="$2"; shift 2 ;;
            --maturity)         maturity="$2"; shift 2 ;;
            *)                  printf 'register_subcommand: unknown flag %s\n' "$1" >&2
                                return 1 ;;
        esac
    done

    case "$root" in
        true|false|when:?*) ;;
        *) printf 'register_subcommand: --requires-root takes true, false or when:TEXT, not %s\n' "$root" >&2; return 1 ;;
    esac
    if [[ "${LAMBOOT_STRICT_REGISTRY:-0}" == 1 ]] && ! registry_maturity_valid "$maturity"; then
        printf 'register_subcommand: --maturity %s is not one of stable, beta, experimental\n' "$maturity" >&2
        return 1
    fi
    [[ -z "$name" ]] && { printf 'register_subcommand: --name required\n' >&2; return 1; }
    [[ -z "$summary" ]] && { printf 'register_subcommand: --summary required\n' >&2; return 1; }
    [[ -z "$syntax" ]] && { printf 'register_subcommand: --syntax required\n' >&2; return 1; }

    if [[ -z "$doc_url" ]]; then
        case "${LAMBOOT_TOOL_NAME:-lamboot-tools}" in
            lamboot-migrate)
                case "$name" in
                    remove-grub|remove-grub-armed) doc_url="$LAMBOOT_GRUB_REMOVAL_DOC_URL" ;;
                    *) doc_url="$LAMBOOT_MIGRATE_DOC_URL" ;;
                esac ;;
            *) doc_url="$LAMBOOT_TOOL_DOC_BASE/${LAMBOOT_TOOL_NAME:-lamboot-tools}/" ;;
        esac
    fi

    local record
    record=$(printf '%s\x1f%s\x1f%s\x1f%s\x1f%s\x1f%s\x1f%s\x1f%s\x1f%s\x1f%s\x1f%s\x1f%s\x1f%s' \
        "$name" "$aliases" "$category" "$summary" "$syntax" "$args" \
        "$examples" "$notes" "$offline" "$root" "$see_also" "$doc_url" "$maturity")

    if [[ -z "$LAMBOOT_HELP_REGISTRY" ]]; then
        LAMBOOT_HELP_REGISTRY="$record"
    else
        LAMBOOT_HELP_REGISTRY="${LAMBOOT_HELP_REGISTRY}"$'\n'"${record}"
    fi
}

_lookup_subcommand() {
    local target="$1"
    while IFS=$'\x1f' read -r name aliases _rest; do
        [[ -z "$name" ]] && continue
        if [[ "$name" == "$target" ]]; then
            printf '%s' "$name"
            return 0
        fi
        IFS=',' read -ra alias_arr <<< "$aliases"
        for a in "${alias_arr[@]}"; do
            if [[ "$a" == "$target" ]]; then
                printf '%s' "$name"
                return 0
            fi
        done
    done <<< "$LAMBOOT_HELP_REGISTRY"
    return 1
}

_categories_in_order() {
    printf '%s\n' "$LAMBOOT_HELP_REGISTRY" \
        | awk -F$'\x1f' 'NF>0 {print $3}' \
        | awk '!seen[$0]++'
}

# One line per flag parse_common_flag accepts (tests/lib-help-global-flags.bats
# holds the two together).
print_global_flags() {
    printf 'Global flags (every subcommand):\n'
    printf '  %-22s %s\n' \
        '--help, -h' 'Show this help' \
        '--version' 'Print tool + toolkit version' \
        '--json' 'Emit unified JSON output' \
        '--json-schema' 'Print the JSON schema this tool emits' \
        '--verbose, -v' 'Informational output beyond default' \
        '--quiet, -q' 'Only warnings and errors' \
        '--no-color' 'Disable ANSI color (auto on non-TTY)' \
        '--dry-run' 'Print planned actions without executing' \
        '--yes, -y' 'Answer the confirmation of the operation you named' \
        '--auto' "Run routine steps unattended; it doesn't answer that confirmation unless the command says so" \
        '--force' 'Answer routine questions (see each command for what else it does)' \
        '--offline DISK' 'Operate on an unmounted disk or image, where a command has an offline form. A VM'\''s disk needs the VM off, on every node of a cluster' \
        '--backup-dir DIR' 'Where backups go, for commands that make one' \
        '--with-remediation' 'Show the full remediation of each finding' \
        '--suggest-next-command' 'Print the recommended follow-up command (changes nothing)'
}

print_full_listing() {
    local tool_name="${LAMBOOT_TOOL_NAME:-lamboot-tool}"
    printf '%s: subcommand reference\n\n' "$tool_name"

    local cat
    while IFS= read -r cat; do
        [[ -z "$cat" ]] && continue
        printf '%s:\n' "$cat"
        while IFS=$'\x1f' read -r name aliases category summary _syntax _args _examples _notes offline root _see_also _doc_url maturity; do
            [[ -z "$name" ]] && continue
            [[ "$category" != "$cat" ]] && continue

            local display="$name"
            [[ -n "$aliases" ]] && display="$name ($aliases)"

            local tags=""
            [[ "$offline" == "true" ]] && tags="${tags} [offline]"
            [[ "$root" == "true" ]] && tags="${tags} [root]"
            [[ "$root" == when:* ]] && tags="${tags} [root: part]"
            [[ "$maturity" == "beta" ]] && tags="${tags} [beta]"
            [[ "$maturity" == "experimental" ]] && tags="${tags} [experimental]"

            printf '  %-28s %s%s\n' "$display" "$summary" "$tags"
        done <<< "$LAMBOOT_HELP_REGISTRY"
        printf '\n'
    done < <(_categories_in_order)

    print_global_flags
    printf '\nExit codes:\n'
    printf '  0 ok   1 error   2 partial   3 noop   4 unsafe\n'
    printf '  5 abort   6 not_applicable   7 prerequisite_missing\n'
    printf '  8 busy   127 library_missing\n'
}

print_subcommand_detail() {
    local target="$1"

    local resolved
    resolved=$(_lookup_subcommand "$target") || {
        printf 'error: unknown subcommand: %s\n' "$target" >&2
        printf 'try: %s help\n' "${LAMBOOT_TOOL_NAME:-tool}" >&2
        return 1
    }

    while IFS=$'\x1f' read -r name aliases category summary syntax args examples notes offline root see_also doc_url maturity; do
        [[ "$name" != "$resolved" ]] && continue

        printf '%s %s\n' "${LAMBOOT_TOOL_NAME:-tool}" "$name"
        [[ -n "$aliases" ]] && printf 'Aliases: %s\n' "$aliases"
        printf 'Category: %s\n' "$category"
        printf 'Maturity: %s\n' "$maturity"
        printf '\n  %s\n\n' "$summary"

        printf 'SYNTAX:\n  %s\n\n' "$syntax"

        if [[ -n "$args" ]]; then
            printf 'ARGUMENTS:\n'
            local max_name=0
            IFS='|' read -ra arg_arr <<< "$args"
            for a in "${arg_arr[@]}"; do
                local an="${a%%:*}"
                [[ ${#an} -gt $max_name ]] && max_name=${#an}
            done
            for a in "${arg_arr[@]}"; do
                local an="${a%%:*}"
                local ad="${a#*:}"
                printf '  %-*s  %s\n' "$max_name" "${an//$'\x1d'/|}" "${ad//$'\x1d'/|}"
            done
            printf '\n'
        fi

        if [[ -n "$examples" ]]; then
            printf 'EXAMPLES:\n'
            # Examples are joined by "||"; a single pipe belongs to the example.
            IFS=$'\x1e' read -ra ex_arr <<< "${examples//||/$'\x1e'}"
            for ex in "${ex_arr[@]}"; do
                [[ -z "$ex" ]] && continue
                printf '  %s\n' "$ex"
            done
            printf '\n'
        fi

        if [[ -n "$notes" ]]; then
            printf 'NOTES:\n'
            printf '%s\n' "$notes" | fold -s -w 76 | sed 's/^/  /'
            printf '\n'
        fi

        printf 'OFFLINE:\n  %s\n\n' "$([[ "$offline" == "true" ]] && printf 'Yes: Supports --offline DISK' || printf 'No: Requires online system')"
        case "$root" in
            true)    printf 'PRIVILEGE:\n  Requires root (sudo)\n\n' ;;
            when:*)  printf 'PRIVILEGE:\n  Requires root only when %s\n\n' "${root#when:}" ;;
            *)       printf 'PRIVILEGE:\n  Runs unprivileged\n\n' ;;
        esac

        if [[ -n "$see_also" ]]; then
            printf 'SEE ALSO:\n  %s\n\n' "$see_also"
        fi

        [[ -n "$doc_url" ]] && printf 'DOCUMENTATION:\n  %s\n' "$doc_url"

        return 0
    done <<< "$LAMBOOT_HELP_REGISTRY"
}

print_after_help() {
    local tool_name="${LAMBOOT_TOOL_NAME:-lamboot-tool}"
    printf 'COMMANDS:\n'
    printf '  Commands and subcommands available under %s.\n' "$tool_name"
    printf '  Run `%s help` for full documentation or `%s help <cmd>` for details.\n\n' \
        "$tool_name" "$tool_name"

    local cat
    while IFS= read -r cat; do
        [[ -z "$cat" ]] && continue
        printf '  %s\n' "$cat"
        while IFS=$'\x1f' read -r name aliases category summary _rest; do
            [[ -z "$name" ]] && continue
            [[ "$category" != "$cat" ]] && continue
            local display="$name"
            [[ -n "$aliases" ]] && display="$name ($aliases)"
            printf '    %-32s %s\n' "$display" "$summary"
        done <<< "$LAMBOOT_HELP_REGISTRY"
        printf '\n'
    done < <(_categories_in_order)
}

dispatch_help() {
    if [[ $# -eq 0 ]]; then
        print_full_listing
        return 0
    fi
    print_subcommand_detail "$1"
}

dump_registry() {
    printf '%s\n' "$LAMBOOT_HELP_REGISTRY"
}

# dump_registry_records: the intermediate envelope scripts/registry-to-man
# reads (tool metadata, then the 0x1F records between markers). The Python
# tools print the same thing from lamboot_toolkit.registry.dump.
dump_registry_records() {
    printf 'TOOL_NAME=%s\n' "${LAMBOOT_TOOL_NAME:-unknown-tool}"
    printf 'TOOL_VERSION=%s\n' "${LAMBOOT_TOOL_VERSION:-0.0.0}"
    printf 'TOOLKIT_VERSION=%s\n' "${LAMBOOT_TOOLKIT_VERSION:-}"
    printf -- '---REGISTRY-BEGIN---\n'
    # registry-to-man splits the arguments on pipes and knows only true and
    # false for the root field: a pipe inside a description is written as "/",
    # and "when:TEXT" as false.
    printf '%s\n' "${LAMBOOT_HELP_REGISTRY:-}" | awk -F$'\x1f' -v OFS=$'\x1f' '
        NF >= 10 { gsub(/\035/, "/", $6); if ($10 ~ /^when:/) $10 = "false" }
        { print }'
    printf -- '---REGISTRY-END---\n'
}

# _registry_json_list TEXT SEPARATOR: print TEXT split on SEPARATOR as a JSON
# array of strings ([] for empty text).
_registry_json_list() {
    local text="$1" sep="$2" item out="" part
    local -a parts
    if [[ -n "$text" ]]; then
        IFS=$'\x1e' read -ra parts <<< "${text//"$sep"/$'\x1e'}"
        for part in ${parts[@]+"${parts[@]}"}; do
            item="$(json_escape "$part")"
            out+="${out:+,}\"$item\""
        done
    fi
    printf '[%s]' "$out"
}

# _registry_json_args TEXT: the "name:description|name:description" argument
# list as [{"name","description"}]. Split exactly as the detail help splits it.
_registry_json_args() {
    local text="$1" out="" part an ad
    local -a parts
    if [[ -n "$text" ]]; then
        IFS='|' read -ra parts <<< "$text"
        for part in ${parts[@]+"${parts[@]}"}; do
            an="${part%%:*}"
            ad="${part#*:}"
            [[ "$part" == *:* ]] || ad=""
            an="${an//$'\x1d'/|}"; ad="${ad//$'\x1d'/|}"
            out+="${out:+,}{\"name\":\"$(json_escape "$an")\",\"description\":\"$(json_escape "$ad")\"}"
        done
    fi
    printf '[%s]' "$out"
}

# dump_registry_json: the whole help registry as one JSON document (shape in
# tests/support/registry.schema.json): the source the website's Tool Reference
# and the per-tool offline list are generated from. Exit 0.
dump_registry_json() {
    declare -F json_escape >/dev/null || return 1
    local name aliases category summary syntax args examples notes offline root see_also doc_url maturity
    local first=1
    printf '{"schema_version":"v1","tool":"%s","version":"%s","toolkit_version":"%s","subcommands":[' \
        "$(json_escape "${LAMBOOT_TOOL_NAME:-unknown-tool}")" "$(json_escape "${LAMBOOT_TOOL_VERSION:-0.0.0}")" \
        "$(json_escape "${LAMBOOT_TOOLKIT_VERSION:-}")"
    while IFS=$'\x1f' read -r name aliases category summary syntax args examples notes offline root see_also doc_url maturity; do
        [[ -z "$name" ]] && continue
        (( first )) || printf ','
        first=0
        printf '{"name":"%s","aliases":%s,"category":"%s","summary":"%s","syntax":"%s","args":%s,"examples":%s,"notes":"%s","offline_capable":%s,"requires_root":%s%s,"see_also":%s,"doc_url":"%s","maturity":"%s"}' \
            "$(json_escape "$name")" "$(_registry_json_list "$aliases" ',')" "$(json_escape "$category")" \
            "$(json_escape "$summary")" "$(json_escape "$syntax")" "$(_registry_json_args "$args")" \
            "$(_registry_json_list "$examples" '||')" "$(json_escape "$notes")" \
            "$([[ "$offline" == "true" ]] && printf true || printf false)" \
            "$([[ "$root" == "true" ]] && printf true || printf false)" \
            "$([[ "$root" == when:* ]] && printf ',"requires_root_when":"%s"' "$(json_escape "${root#when:}")")" \
            "$(_registry_json_list "$see_also" ',')" "$(json_escape "$doc_url")" "$(json_escape "$maturity")"
    done <<< "${LAMBOOT_HELP_REGISTRY:-}"
    printf ']}\n'
}
