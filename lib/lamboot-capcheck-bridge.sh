#!/bin/bash
# lamboot-capcheck-bridge.sh — convert capcheck JSON into diagnose-shaped
# findings so lamboot-doctor's policy matrix can act on them.
#
# Capcheck (Rust) discovers firmware capabilities and matches a curated
# quirks DB. Doctor (Bash) translates findings into remediation actions
# via its policy matrix. The bridge translates capcheck's check + quirk
# records into doctor finding objects with stable dotted IDs and the
# same severity/status vocabulary diagnose uses.
#
# Mapping rules (capcheck addendum):
#
#   capcheck status   →  doctor severity   →  default policy
#   pass               info                    none (filtered)
#   info               info                    none (filtered)
#   skip               info                    none (filtered)
#   warn               warning                 manual
#   fail               error                   confirm (or auto with --auto)
#   error              error                   manual (probe failed; can't act)
#
#   capcheck quirk severity → doctor severity
#   critical → critical (typed confirmation always)
#   major    → error
#   high     → error
#   minor    → warning
#   low      → info (benign; every Q35 guest matches one)
#   info     → info (filtered)
#
# Finding ID prefixes:
#   capcheck.domain.<domain>.<check>   for check results
#   capcheck.quirk.<quirk-id>          for quirk matches
#
# Remediation: `command` is text for people. What the doctor may run is
# `remediation.action`, the argv array of capcheck's own run_command action,
# with `remediation.risk` beside it (the schema's form). A check whose probe
# errored has neither: there is nothing to act on until the probe works.
#
# A GRUB regeneration step (update-grub, grub2-mkconfig and the like) is
# offered only to a system GRUB manages. CAPCHECK_BOOTLOADERS is the
# comma-separated list of loaders diagnose found (bootloader.layout); empty
# means unknown, and nothing is left out.

CAPCHECK_BIN_OVERRIDE="${CAPCHECK_BIN_OVERRIDE:-}"
CAPCHECK_BRIDGE_DEBUG="${CAPCHECK_BRIDGE_DEBUG:-0}"
CAPCHECK_BOOTLOADERS="${CAPCHECK_BOOTLOADERS:-}"

# ── Discovery ────────────────────────────────────────────────────────────

# capcheck_available — returns 0 if lamboot-capcheck can be found. An override
# must be an executable that no other user can replace (resolve_helper_binary
# checks it), and a refused override never falls back to PATH. Without the
# shared library there is no trust check, so nothing is available.
capcheck_available() {
    declare -F resolve_helper_binary >/dev/null 2>&1 || return 1
    resolve_helper_binary "$CAPCHECK_BIN_OVERRIDE" lamboot-capcheck >/dev/null
}

_capcheck_bin() {
    resolve_helper_binary "$CAPCHECK_BIN_OVERRIDE" lamboot-capcheck
}

# capcheck_version — prints "lamboot-capcheck X.Y.Z" or empty on failure.
capcheck_version() {
    capcheck_available || return 1
    "$(_capcheck_bin)" --version 2>/dev/null
}

# ── Audit invocation ────────────────────────────────────────────────────

# capcheck_run_audit — runs `lamboot-capcheck --json audit` and writes
# the raw JSON to stdout. Returns 0 on success, non-zero on failure.
# Honors LAMBOOT_OFFLINE_DISK by passing --target-root if a disk is mounted.
capcheck_run_audit() {
    capcheck_available || {
        [[ "$CAPCHECK_BRIDGE_DEBUG" == "1" ]] && echo "capcheck-bridge: not on PATH" >&2
        return 2
    }
    local bin args=()
    bin=$(_capcheck_bin) || return 2

    # An offline target that wasn't mounted would be audited as the host:
    # the host's firmware and shim say nothing about the target's disk.
    if [[ -n "${LAMBOOT_OFFLINE_DISK:-}" && -z "${LAMBOOT_OFFLINE_MOUNT:-}" ]]; then
        [[ "$CAPCHECK_BRIDGE_DEBUG" == "1" ]] && echo "capcheck-bridge: offline target with no mounted root; not auditing the host" >&2
        return 3
    fi

    # Offline-mode forwarding: the diagnose tool exposes the disk mount
    # point in $LAMBOOT_OFFLINE_MOUNT after attaching; if present, point
    # capcheck at it via --target-root.
    if [[ -n "${LAMBOOT_OFFLINE_MOUNT:-}" ]]; then
        args+=("--target-root" "$LAMBOOT_OFFLINE_MOUNT")
    fi

    args+=("--json" "audit")

    [[ "$CAPCHECK_BRIDGE_DEBUG" == "1" ]] && echo "capcheck-bridge: invoking $bin ${args[*]}" >&2
    "$bin" "${args[@]}" 2>/dev/null
}

# ── Finding translation ─────────────────────────────────────────────────

# Map capcheck check status to doctor severity (lowercase).
_severity_from_status() {
    case "$1" in
        fail)  printf 'error' ;;
        warn)  printf 'warning' ;;
        error) printf 'error' ;;
        *)     printf 'info' ;;
    esac
}

# Map capcheck quirk severity to doctor severity.
_severity_from_quirk() {
    case "$1" in
        critical) printf 'critical' ;;
        major|high) printf 'error' ;;
        minor) printf 'warning' ;;
        *) printf 'info' ;;
    esac
}

# capcheck_to_findings_jq — emit a JSON array of doctor-shaped findings
# from capcheck audit JSON on stdin. Requires jq. Filters out info/skip
# checks so only actionable items survive.
capcheck_to_findings_jq() {
    command -v jq >/dev/null 2>&1 || {
        echo "capcheck-bridge: jq not available; install jq to integrate capcheck" >&2
        return 2
    }
    jq -c --arg loaders "$CAPCHECK_BOOTLOADERS" '
      def sev_check(s):
        if   s == "fail"  then "error"
        elif s == "warn"  then "warning"
        elif s == "error" then "error"
        else "info" end ;
      def sev_quirk(s):
        # Quirk severity vocabulary (per CHANGELOG v0.7.8):
        #   critical → hardware damage / unrecoverable (e.g. NVRAM-delete bricks firmware)
        #   major/high → workflow-breaking but recoverable
        #   minor/low → cosmetic, performance, or convenience
        #   info → purely informational
        if   s == "critical" then "critical"
        elif s == "major"    then "error"
        elif s == "high"     then "error"
        elif s == "minor"    then "warning"
        else "info" end ;
      def strip_domain_prefix(n):
        n | tostring | sub("^[^.]*\\.";"") ;
      # POSIX-ish shell quote: single-quote each argv element that contains
      # anything besides [A-Za-z0-9/._-=:+], escape embedded single quotes.
      def shellq:
        if test("^[A-Za-z0-9/._\\-=:+]+$") then .
        else "'\''" + (. | gsub("'\''"; "'\''\\'\'''\''")) + "'\''" end ;
      def join_argv(argv):
        argv | map(shellq) | join(" ") ;
      # A GRUB step is meaningless on a system GRUB does not manage.
      def grub_step(a):
        (a.argv[0] // "") | IN("update-grub", "grub-mkconfig", "grub2-mkconfig", "grub-install", "grub2-install") ;
      def grub_absent:
        ($loaders | split(",") | map(select(. != ""))) as $l
        | ($l | length) > 0 and (($l | index("grub")) == null) ;
      def offered(actions):
        (actions // [])
        | map(select(.kind == "run_command"))
        | map(select((grub_absent and grub_step(.)) | not)) ;
      def left_out(actions):
        (actions // [])
        | map(select(.kind == "run_command"))
        | any(grub_absent and grub_step(.)) ;
      # Pick the first auto-applicable action: RunCommand with risk=safe and
      # idempotent=true; fall back to first RunCommand of any risk; else null.
      def first_safe_action(actions):
        offered(actions)
        | (
            (map(select(.risk == "safe" and (.idempotent // false)))) +
            (map(select(.risk == "moderate"))) +
            .
          )
        | first ;
      def command_text(action):
        if action == null then "" else join_argv(action.argv) end ;
      # What the doctor may run, as an argument vector with its risk beside it.
      # The command text above is only for people to read; it is never handed
      # to a shell. No action means neither key.
      def action_fields(action; risk):
        if action == null then {}
        else {action: action.argv, risk: (if risk == "none" then (action.risk // "moderate") else risk end)} end ;
      # Risk classifier: highest risk across all actions present.
      def highest_risk(actions):
        offered(actions)
        | map(.risk)
        | (if any(. == "destructive") then "destructive"
           elif any(. == "moderate")  then "moderate"
           elif any(. == "safe")      then "safe"
           else "none" end) ;
      def summary_for(c; actions):
        (c.remediation // "")
        + (if left_out(actions) then " (A GRUB step capcheck suggests is left out, because GRUB does not manage this system boot entries.)" else "" end) ;
      [
        .domains[] as $d
        | $d.checks[]
        | select(.status == "fail" or .status == "warn" or .status == "error")
        | . as $c
        | (if $c.status == "error" then null else first_safe_action($c.actions) end) as $act
        | "capcheck.domain.\($d.name).\(strip_domain_prefix($c.name))" as $fid
        | {
            id: $fid,
            category: "capcheck/\($d.name)",
            severity: sev_check($c.status),
            status: (if $c.status == "warn" then "warn" else "fail" end),
            title: $c.human,
            description: ($c.human + (if $c.remediation then "\nRemediation: \($c.remediation)" else "" end)),
            evidence: ($c.evidence // {}),
            actions: ($c.actions // []),
            remediation: ({
              summary: summary_for($c; $c.actions),
              command: command_text($act),
              doc_url: ""
            } + (if $c.status == "error" then {} else action_fields($act; highest_risk($c.actions)) end))
          }
      ]
      +
      [
        .quirks_matched[]
        | . as $q
        | {
            id: "capcheck.quirk.\($q.id)",
            category: "capcheck/quirk",
            severity: sev_quirk($q.severity),
            status: "warn",
            title: $q.title,
            description: "\($q.one_line)\nAction: \($q.remediation_short // "(see docs)")",
            evidence: { matched_on: $q.matched_on },
            actions: [],
            remediation: {
              summary: ($q.remediation_short // ""),
              command: "",
              doc_url: $q.doc_url
            }
          }
      ]
    ' | _capcheck_fill_doc_urls
}

# _capcheck_fill_doc_urls: read the findings array on stdin and print it with
# each check finding's doc_url set from finding_doc_url, which knows which page
# documents an id. jq can't call the library, so the program above leaves the
# URL empty. A quirk keeps the doc_url capcheck's database gave it.
_capcheck_fill_doc_urls() {
    local findings id map="" sep=""
    findings=$(cat)
    if ! declare -F finding_doc_url >/dev/null; then
        printf '%s\n' "$findings"
        return 0
    fi
    while IFS= read -r id; do
        [[ -n "$id" ]] || continue
        map+="${sep}\"$(json_escape "$id")\":\"$(json_escape "$(finding_doc_url "$id")")\""
        sep=","
    done < <(printf '%s' "$findings" | jq -r '.[] | select(.remediation.doc_url == "") | .id')
    printf '%s' "$findings" | jq -c --argjson urls "{${map}}" \
        'map(if .remediation.doc_url == "" and ($urls[.id] != null) then .remediation.doc_url = $urls[.id] else . end)'
}

# capcheck_emit_diagnose_findings — high-level entry point. Runs audit,
# translates, prints the resulting array suitable for splicing into a
# diagnose `findings` field. Returns 0 even when capcheck isn't
# available — emits an empty array — so callers can unconditionally
# include the bridge.
#
# Note: capcheck's exit code is non-zero when WARN/FAIL findings exist
# (per SDS-8 §4.6) — that's expected. We ignore the exit code and trust
# the JSON output if it parses.
capcheck_emit_diagnose_findings() {
    if ! capcheck_available; then
        printf '[]'
        return 0
    fi
    if ! command -v jq >/dev/null 2>&1; then
        printf '[]'
        return 0
    fi
    local audit
    audit=$(capcheck_run_audit || true)
    if [[ -z "$audit" ]]; then
        printf '[]'
        return 0
    fi
    # Validate JSON before translating; capcheck might have errored mid-output.
    if ! printf '%s' "$audit" | jq -e . >/dev/null 2>&1; then
        printf '[]'
        return 0
    fi
    printf '%s' "$audit" | capcheck_to_findings_jq
}

# ── Standalone test ─────────────────────────────────────────────────────

# Allow `bash lamboot-capcheck-bridge.sh test` to dump translated findings.
if [[ "${BASH_SOURCE[0]:-$0}" == "${0}" ]] && [[ "${1:-}" == "test" ]]; then
    if capcheck_available; then
        echo "# capcheck binary: $(_capcheck_bin)"
        echo "# capcheck version: $(capcheck_version)"
        echo "# translated findings:"
        capcheck_emit_diagnose_findings | jq '.'
    else
        echo "lamboot-capcheck not on PATH; bridge inert"
        exit 0
    fi
fi
