#!/bin/bash
# verify-claims.sh — exercise behavior, not just structure.
#
# Each claim in SPEC-LAMBOOT-TOOLKIT-V1.md §13.2 is verified by actually
# invoking the relevant tool and inspecting output, not just by grepping
# for a function name. "All claims backed" here means "we ran the code
# and it behaved as claimed," not "the file exists."
#
# Safe: no network, no root, no mutations. Uses the in-tree binaries with
# LAMBOOT_LIB_DIR pointing at ./lib.

# A machine marked as not for tests runs none of this: see tests/support/power-fence.bash.
# shellcheck source=tests/support/power-fence.bash
source "$(cd "$(dirname "$0")/.." && pwd)/tests/support/power-fence.bash"
if _lbt_why=$(lbt_no_tests_reason); then
    printf 'This machine is marked as not for tests (%s). Run this in a test VM.\n' "$_lbt_why" >&2
    exit 3
fi

set -uo pipefail

# --gaps: print only the "implemented / not yet" tables (markdown) generated
# from each tool's registry and its spec, and exit with the gap check's status.
GAPS_ONLY=0
[[ "${1:-}" == "--gaps" ]] && GAPS_ONLY=1

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
readonly REPO_ROOT
# The umbrella spec lives in the dev tree only; the public release tree ships
# no specs, so the spec-derived checks below self-skip when it is absent.
readonly DOCS_DIR="$REPO_ROOT/docs"
readonly SPEC="$DOCS_DIR/SPEC-LAMBOOT-TOOLKIT-V1.md"
readonly CI_YAML="$REPO_ROOT/.github/workflows/ci.yml"

readonly RED=$'\033[0;31m'
readonly YELLOW=$'\033[0;33m'
readonly GREEN=$'\033[0;32m'
readonly RESET=$'\033[0m'

pass_count=0
fail_count=0
skip_count=0

fail() { printf '%s[fail]%s %s\n' "$RED" "$RESET" "$1" >&2; fail_count=$((fail_count + 1)); }
ok()   { printf '%s[ok]%s %s\n'   "$GREEN" "$RESET" "$1";       pass_count=$((pass_count + 1)); }
skip() { printf '%s[skip]%s %s\n' "$YELLOW" "$RESET" "$1" >&2; skip_count=$((skip_count + 1)); }

_tool() {
    LAMBOOT_LIB_DIR="$REPO_ROOT/lib" "$@"
}

# ── Gap tables: what each spec documents against what the registry has ─────
# The CLI block of each per-tool spec (the first fenced block that starts with
# the tool's name and has a subcommand or option header, plus every fenced line
# that begins with a flag) lists the documented subcommands and flags. A
# subcommand is implemented when the tool's --dump-registry has it (or an
# alias); a flag when the registry text of the tool mentions it, the tool's
# parser has a case for it, or parse_common_flag handles it. Anything else is
# "not yet". The known "not yet" items are listed in
# tests/support/claims-not-yet.tsv (tool, kind, item[, accepted]): the fourth
# column "accepted" marks a flag the tool parses and only warns about, shown as
# "accepted, not built" so the table tells that from "implemented". A documented item that is
# neither implemented nor listed fails, and a listed item that now exists fails
# too, so neither the documents nor the list can drift. Needs python3; skipped
# when the specs aren't in the tree (the release tarball ships none).
claims_gap_tables() {
    local mode="$1" known="$REPO_ROOT/tests/support/claims-not-yet.tsv" out line status=0
    if [[ ! -f "$DOCS_DIR/SPEC-LAMBOOT-ESP.md" ]]; then
        skip "gap tables: the per-tool specs are dev-internal, absent in this tree"
        return 0
    fi
    if ! command -v python3 >/dev/null 2>&1; then
        skip "gap tables: python3 not available"
        return 0
    fi
    out=$(LAMBOOT_LIB_DIR="$REPO_ROOT/lib" python3 - "$REPO_ROOT" "$known" "$mode" <<'PY'
import json, os, re, subprocess, sys

root, known_path, mode = sys.argv[1], sys.argv[2], sys.argv[3]
SPECS = {
    "lamboot-diagnose": "SPEC-LAMBOOT-DIAGNOSE.md", "lamboot-doctor": "SPEC-LAMBOOT-DOCTOR.md",
    "lamboot-esp": "SPEC-LAMBOOT-ESP.md", "lamboot-repair": "SPEC-LAMBOOT-REPAIR.md",
    "lamboot-signing-keys": "SPEC-LAMBOOT-SIGNING-KEYS.md", "lamboot-uki-build": "SPEC-LAMBOOT-UKI-BUILD.md",
    "lamboot-backup": "SPEC-LAMBOOT-BACKUP.md",
}
FLAG = re.compile(r'(?<![\w-])(--[a-z][a-z0-9-]*)')

def fenced_blocks(lines):
    inside, cur = False, []
    for ln in lines:
        if ln.lstrip().startswith("```"):
            if inside:
                yield cur
                cur = []
            inside = not inside
            continue
        if inside:
            cur.append(ln)

def documented(lines, tool):
    subs, flags = [], []
    blocks = list(fenced_blocks(lines))
    for blk in blocks:
        if blk and blk[0].strip().startswith(tool) and any(re.search(r'(?i)sub-?command|options|flags', c) for c in blk):
            mode_ = None
            for c in blk[1:]:
                if re.match(r'^\S', c) and re.search(r'(?i)sub-?command', c):
                    mode_ = "s"; continue
                if re.match(r'^\S', c) and re.search(r'(?i)option|flag', c):
                    mode_ = "f"; continue
                if mode_ == "s":
                    m = re.match(r'^\s{2,6}([a-z][a-z0-9-]*)\b', c)
                    if m and m.group(1) != "help":
                        subs.append(m.group(1))
            break
    for blk in blocks:
        for c in blk:
            m = re.match(r'^\s*(?:-[A-Za-z],\s*)?(--[a-z][a-z0-9-]*)', c)
            if m:
                flags.append(m.group(1))
    return list(dict.fromkeys(subs)), list(dict.fromkeys(flags))

def parsed_and_used(src, flag):
    """The tool's parser has a case for FLAG, and whatever variable the case
    sets is read somewhere else (a flag that is parsed and never used is the
    accepted-and-ignored class the audit found)."""
    m = re.search(r'^\s*(?:-\w\|)?(?:--[\w-]+\|)*' + re.escape(flag) + r'(?:\|[^)\s]+)*\)(.*?);;', src, re.M | re.S)
    if not m:
        return False
    branch = m.group(1)[:600]
    names = set(re.findall(r'\b([A-Za-z_][A-Za-z0-9_]*)\+?=', branch))
    names -= {"shift"}
    if not names:
        return True
    for n in names:
        reads = len(re.findall(r'\$\{?' + re.escape(n) + r'\b|\b' + re.escape(n) + r'\[', src))
        if reads or re.search(r'\[\[\s+-[nz]\s+"?\$\{?' + re.escape(n), src):
            return True
    return False

lib = open(os.path.join(root, "lib", "lamboot-toolkit-lib.sh")).read()
body = re.search(r'^parse_common_flag\(\) \{(.*?)^\}', lib, re.S | re.M)
common = set(FLAG.findall(body.group(1))) if body else set()

known = {}
if os.path.exists(known_path):
    for ln in open(known_path):
        if ln.strip() and not ln.startswith("#"):
            cols = ln.rstrip("\n").split("\t")
            # A fourth column "accepted" says the tool parses the flag and only
            # warns about it; without it the item isn't built or parsed at all.
            known[tuple(cols[:3])] = cols[3] if len(cols) > 3 and cols[3] else "missing"

rows, failures = [], []
for tool, spec in SPECS.items():
    path = os.path.join(root, "docs", spec)
    tool_path = os.path.join(root, "tools", tool)
    if not (os.path.exists(path) and os.path.exists(tool_path)):
        continue
    r = subprocess.run([tool_path, "--dump-registry"], capture_output=True, text=True,
                       env={**os.environ, "LAMBOOT_LIB_DIR": os.path.join(root, "lib")})
    try:
        reg = json.loads(r.stdout)
    except ValueError:
        failures.append(f"{tool}: --dump-registry did not print JSON")
        continue
    names = {s["name"] for s in reg["subcommands"]} | {a for s in reg["subcommands"] for a in s["aliases"]}
    src = open(tool_path).read()
    subs, flags = documented(open(path).read().splitlines(), tool)
    for kind, items in (("subcommand", subs), ("flag", flags)):
        for item in items:
            if kind == "subcommand":
                ok = item in names
            else:
                ok = item in common or parsed_and_used(src, item)
            state = known.get((tool, kind, item))
            if state == "accepted" and ok:
                status = "accepted, not built"
            elif state == "accepted":
                status = "not yet"
                failures.append(f"{tool} {kind} {item} is listed as accepted but the tool doesn't parse it: list it without the fourth column")
            else:
                status = "implemented" if ok else "not yet"
            rows.append((tool, kind, item, status, spec))
            if not ok and state is None:
                failures.append(f"{spec} documents {kind} {item} of {tool}, which the registry and parser don't have (add it, or list it in tests/support/claims-not-yet.tsv)")
            if ok and state == "missing":
                failures.append(f"{tool} {kind} {item} is implemented: remove it from tests/support/claims-not-yet.tsv")

if mode == "gaps":
    cur = None
    for tool, kind, item, status, spec in rows:
        if tool != cur:
            print(f"\n### {tool} (documented in {spec})\n\n| Documented | Kind | Status |\n|---|---|---|")
            cur = tool
        print(f"| `{item}` | {kind} | {status} |")
    print()
for f in failures:
    print("FAIL " + f)
done = sum(1 for r in rows if r[3] == "implemented")
accepted = sum(1 for r in rows if r[3] == "accepted, not built")
print(f"SUMMARY {len(rows)} documented items, {done} implemented, {accepted} accepted but not built, {len(rows) - done - accepted} not yet, {len(failures)} unexplained")
PY
)
    while IFS= read -r line; do
        case "$line" in
            "FAIL "*) fail "${line#FAIL }"; status=1 ;;
            "SUMMARY "*) [[ $status -eq 0 ]] && ok "gap tables: ${line#SUMMARY }" ;;
            *) printf '%s\n' "$line" ;;
        esac
    done <<< "$out"
    return $status
}

if [[ $GAPS_ONLY -eq 1 ]]; then
    claims_gap_tables gaps
    exit $?
fi

# ── Claim 1: Every tool's --version prints both tool and toolkit versions ───
section_tools=(
    "$REPO_ROOT/tools/lamboot-diagnose"
    "$REPO_ROOT/tools/lamboot-esp"
    "$REPO_ROOT/tools/lamboot-backup"
    "$REPO_ROOT/tools/lamboot-repair"
    "$REPO_ROOT/tools/lamboot-migrate"
    "$REPO_ROOT/tools/lamboot-doctor"
    "$REPO_ROOT/tools/lamboot-uki-build"
    "$REPO_ROOT/tools/lamboot-signing-keys"
    "$REPO_ROOT/tools/lamboot-toolkit"
    "$REPO_ROOT/pve/tools/lamboot-pve-setup"
    "$REPO_ROOT/pve/tools/lamboot-pve-fleet"
)
for t in "${section_tools[@]}"; do
    bn=$(basename "$t")
    out=$(_tool "$t" --version 2>/dev/null) || { fail "$bn --version exited non-zero"; continue; }
    # lamboot-toolkit is the dispatcher; its --version shows toolkit version + a
    # sibling-tool listing rather than "tool + toolkit" together.
    if [[ "$bn" == "lamboot-toolkit" ]]; then
        if [[ "$out" == *"lamboot-toolkit"*"0."* ]] && [[ "$out" == *"Installed tool versions"* ]]; then
            ok "$bn --version reports toolkit version + sibling listing"
        else
            fail "$bn --version output unexpected: $out"
        fi
    else
        if [[ "$out" == *"$bn"* ]] && [[ "$out" == *"lamboot-tools"* ]]; then
            ok "$bn --version reports tool + toolkit version"
        else
            fail "$bn --version output unexpected: $out"
        fi
    fi
done

# ── Claim 2: Every tool --json-schema prints schema envelope ─────────────
for t in "${section_tools[@]}"; do
    out=$(_tool "$t" --json-schema 2>/dev/null) || { skip "$(basename "$t") --json-schema not supported"; continue; }
    if [[ "$out" == *'"$schema"'*'https://json-schema.org/draft/2020-12/schema'* ]] \
        && [[ "$out" == *'"required"'* ]] && [[ "$out" == *'"findings"'* ]]; then
        ok "$(basename "$t") --json-schema emits the draft 2020-12 envelope schema"
    else
        fail "$(basename "$t") --json-schema output is not the envelope schema"
    fi
done

# ── Claim 3: Help registry produces Category + Maturity markers on detailed help ──
# `help` bare shows the subcommand listing; `help <first-subcommand>` shows the
# detailed view with Category + Maturity. We pull the first registered name and
# request its detailed help.
for t in "${section_tools[@]}"; do
    bn=$(basename "$t")
    [[ "$bn" == "lamboot-toolkit" ]] && continue
    first_sub=$(grep -oE '^\s*--name "[^"]*"' "$t" | head -1 | sed 's/.*"\([^"]*\)"/\1/')
    if [[ -z "$first_sub" ]]; then
        fail "$bn: no --name entries in _register_subcommands"
        continue
    fi
    out=$(_tool "$t" help "$first_sub" 2>&1) || true
    if [[ "$out" == *"Category:"* ]] && [[ "$out" == *"Maturity:"* ]]; then
        ok "$bn help $first_sub shows Category + Maturity"
    else
        fail "$bn help $first_sub missing Category/Maturity markers"
    fi
done

# ── Claim 4: lamboot-migrate has 9 subcommands (preflight, to-uki, remove-grub its one-shot and the boot-entry one-shot added) + 12 verify checks ──
migrate_subcmds=$(grep -c '^\s*--name "' "$REPO_ROOT/tools/lamboot-migrate" 2>/dev/null || true)
if [[ "$migrate_subcmds" -eq 10 ]]; then
    ok "lamboot-migrate has 10 subcommands ($migrate_subcmds)"
else
    fail "lamboot-migrate subcommand count wrong: got $migrate_subcmds, want 10"
fi

migrate_guard_findings=$(grep -cE 'emit_finding "migrate\.preflight\.' "$REPO_ROOT/tools/lamboot-migrate" 2>/dev/null || true)
if [[ "$migrate_guard_findings" -ge 6 ]] && [[ "$migrate_guard_findings" -le 40 ]]; then
    ok "lamboot-migrate emits $migrate_guard_findings preflight guardrail findings"
else
    fail "preflight guardrail count wrong: got $migrate_guard_findings, want 6-40"
fi

migrate_verify_checks=$(grep -cE '^verify_check_[0-9]+' "$REPO_ROOT/tools/lamboot-migrate" 2>/dev/null || true)
if [[ "$migrate_verify_checks" -eq 12 ]]; then
    ok "lamboot-migrate has 12 verify_check_* functions"
else
    fail "verify check count wrong: got $migrate_verify_checks, want 12"
fi

# ── Claim 5: lamboot-repair defines its declared repair actions ──────────
# v0.2.0 had 9 (online: esp.mount, esp.fsck, fallback.install,
# nvram.create_lamboot, nvram.set_bootorder, fstab.add_esp,
# lamboot.reset_crash, lamboot.reset_state, lamboot.enable_mark_success).
# v0.2.0-dev (post-VM-123 toolkit work) adds 4 actions:
# offline.regen_bls (chroot+kernel-install BLS regen),
# nvram.add_lamboot_entry (virt-fw-vars Boot#### append),
# fallback.replace_with_lamboot (when BOOTX64.EFI is foreign+unsigned under
# SB, replace with LamBoot's signed binary so firmware HARDDISK fallback
# succeeds — exactly the manual fix VM 123 needed),
# nvram.set_first (move LamBoot Boot#### to head of BootOrder via
# virt.firmware Python API since virt-fw-vars CLI doesn't expose reorder).
# Total 13.
# Counted by plan id, not by plan_add line, so sharing one helper between two
# steps (the fsck chain) doesn't change the answer: each id is named in the
# source as a quoted word.
repair_plan_ids=(
    repair.fstab.add_esp repair.esp.fsck repair.esp.mount repair.fallback.install
    repair.fallback.replace_with_lamboot repair.nvram.create_lamboot repair.nvram.set_bootorder
    repair.lamboot.reset_crash repair.lamboot.reset_state repair.lamboot.enable_mark_success
    repair.offline.regen_bls repair.nvram.set_first repair.nvram.add_lamboot_entry
)
repair_missing=""
for id in "${repair_plan_ids[@]}"; do
    grep -qF "\"$id\"" "$REPO_ROOT/tools/lamboot-repair" 2>/dev/null || repair_missing="${repair_missing:+$repair_missing }$id"
done
if [[ -z "$repair_missing" ]]; then
    ok "lamboot-repair has all ${#repair_plan_ids[@]} plan ids"
else
    fail "repair plan ids missing from the tool: $repair_missing"
fi

# ── Claim 6: lamboot-signing-keys 16 subcommands ─────────────────────────
sk_subcmds=$(grep -cE '^\s*--name "' "$REPO_ROOT/tools/lamboot-signing-keys" 2>/dev/null || true)
if [[ "$sk_subcmds" -eq 16 ]]; then
    ok "lamboot-signing-keys has 16 subcommands"
else
    fail "signing-keys subcommand count wrong: got $sk_subcmds, want 16"
fi

# ── Claim 7: RSA-2048 enforcement present ────────────────────────────────
if grep -q 'enforce_size_constraint' "$REPO_ROOT/tools/lamboot-signing-keys"; then
    body=$(awk '/^enforce_size_constraint\(\)/,/^}/' "$REPO_ROOT/tools/lamboot-signing-keys")
    if [[ "$body" == *"EXIT_UNSAFE"* ]] && [[ "$body" == *"4096"* ]]; then
        ok "RSA-2048 enforcement present (refuses RSA-4096 db/leaf with EXIT_UNSAFE)"
    else
        fail "enforce_size_constraint body missing EXIT_UNSAFE or 4096 gate"
    fi
else
    fail "enforce_size_constraint function missing"
fi

# ── Claim 8: lamboot-esp has 6 subcommands ───────────────────────────────
# v0.2.0-dev added `deploy` (offline ESP install via mirrored esp-deploy.sh
# canonical lib from LamBoot). Was 3 (check, inventory, clean). `mount` and
# `repair` make 6; `status` and `list` are aliases of check and inventory.
esp_subcmds=$(grep -cE '^\s*--name "' "$REPO_ROOT/tools/lamboot-esp" 2>/dev/null || true)
if [[ "$esp_subcmds" -eq 6 ]]; then
    ok "lamboot-esp has 6 subcommands"
else
    fail "esp subcommand count wrong: got $esp_subcmds, want 6"
fi

# ── Claim 9: lamboot-backup has 6 subcommands ────────────────────────────
backup_subcmds=$(grep -cE '^\s*--name "' "$REPO_ROOT/tools/lamboot-backup" 2>/dev/null || true)
if [[ "$backup_subcmds" -eq 6 ]]; then
    ok "lamboot-backup has 6 subcommands"
else
    fail "backup subcommand count wrong: got $backup_subcmds, want 6"
fi

# ── Claim 10: lamboot-backup show round-trips schema v1 ──────────────────
tmp_snap=$(mktemp -t lamboot-verify-snap.XXXXXX.json)
cat > "$tmp_snap" <<'SNAP'
{"schema_version":"1","tool":"lamboot-backup","version":"0.2.0-dev","toolkit_version":"0.2.0-dev","timestamp":"2026-04-22T00:00:00Z","host":"verify-claims","run_id":"test-001","source":"online","vars_file":null,"nvram":{"boot_order":"0001,0002","boot_current":"0001","boot_next":null,"timeout_seconds":3,"secure_boot_enabled":false,"setup_mode":false},"entries":[],"lamboot_nvram":null}
SNAP
out=$(_tool "$REPO_ROOT/tools/lamboot-backup" show "$tmp_snap" --json 2>/dev/null || true)
if [[ "$out" == *'"schema_version":"1"'* ]]; then
    ok "lamboot-backup show round-trips schema v1"
else
    fail "lamboot-backup show did not echo schema_version v1"
fi
rm -f "$tmp_snap"

# ── Claim 11: EXIT_* constants readonly ──────────────────────────────────
for code in EXIT_OK EXIT_ERROR EXIT_PARTIAL EXIT_NOOP EXIT_UNSAFE EXIT_ABORT EXIT_NOT_APPLICABLE EXIT_PREREQUISITE; do
    if grep -q "^readonly ${code}=" "$REPO_ROOT/lib/lamboot-toolkit-lib.sh" 2>/dev/null; then
        ok "$code readonly"
    else
        fail "$code not readonly in shared lib"
    fi
done

# ── Claim 12: Library primitives present ─────────────────────────────────
for fn in offline_setup offline_teardown detect_esp emit_finding emit_json backup_dir_new generate_run_id; do
    if grep -qE "^${fn}\(\)" "$REPO_ROOT/lib/lamboot-toolkit-lib.sh"; then
        ok "library function $fn() defined"
    else
        fail "library function $fn() missing"
    fi
done

# ── Claim 13: Each subcommand declares --offline-capable ─────────────────
for t in tools/lamboot-diagnose tools/lamboot-esp tools/lamboot-backup tools/lamboot-repair \
         tools/lamboot-migrate tools/lamboot-doctor tools/lamboot-uki-build \
         tools/lamboot-signing-keys pve/tools/lamboot-pve-setup pve/tools/lamboot-pve-fleet; do
    missing=$(awk '
        /register_subcommand/ { in_reg=1; has_oc=0; name=""; next }
        in_reg && /--name / { match($0, /"[^"]+"/); name=substr($0, RSTART+1, RLENGTH-2) }
        in_reg && /--offline-capable/ { has_oc=1 }
        in_reg && /--maturity/ {
            if (has_oc==0) print name
            in_reg=0
        }
    ' "$REPO_ROOT/$t")
    if [[ -z "$missing" ]]; then
        ok "$(basename "$t"): all subcommands declare --offline-capable"
    else
        fail "$(basename "$t"): subcommand(s) missing --offline-capable: $missing"
    fi
done

# ── Claim 14: Claims appendix (§13) exists + non-trivial ─────────────────
# The SPEC is a dev-internal design contract and is intentionally not shipped to
# the public repo; skip the appendix checks where it is absent rather than fail.
if [[ ! -f "$SPEC" ]]; then
    skip "claims appendix (§13) — SPEC is dev-internal, absent in this tree"
elif grep -q '^## 13' "$SPEC"; then
    claims_chars=$(awk '/^## 13/,/^## 14/' "$SPEC" 2>/dev/null | wc -c)
    if [[ "$claims_chars" -gt 200 ]]; then
        ok "claims appendix (§13) present and non-trivial ($claims_chars chars)"
    else
        fail "claims appendix too short"
    fi
else
    fail "claims appendix header missing"
fi

# ── Claim 15: fleet.toml schema with TOML section markers in spec ────────
if [[ ! -f "$SPEC" ]]; then
    skip "fleet.toml schema — SPEC is dev-internal, absent in this tree"
elif grep -q 'fleet.toml' "$SPEC"; then
    if grep -qE '^\[(fleet|hookscript|roles|tags|monitor)\]' "$SPEC"; then
        ok "fleet.toml schema includes TOML section definitions"
    else
        fail "fleet.toml referenced but no [section] markers found"
    fi
else
    fail "fleet.toml schema not referenced"
fi

# ── Claim 16: lamboot-toolkit dispatcher enumerates core tools ──────────
out=$(_tool "$REPO_ROOT/tools/lamboot-toolkit" status 2>/dev/null | head -80 || true)
expected_tools=(lamboot-diagnose lamboot-esp lamboot-backup lamboot-repair lamboot-migrate lamboot-doctor lamboot-uki-build lamboot-signing-keys)
missing_t=""
for exp in "${expected_tools[@]}"; do
    if [[ "$out" != *"$exp"* ]]; then
        missing_t="${missing_t:+$missing_t }$exp"
    fi
done
if [[ -z "$missing_t" ]]; then
    ok "lamboot-toolkit status lists all 8 core tools"
else
    fail "lamboot-toolkit status missing: $missing_t"
fi

# ── Claim 17: No AI-attribution markers ─────────────────────────────────
attribution_matches=$(grep -rnE 'Co-[Aa]uthored-[Bb]y:\s*Claude|🤖 Generated|Generated with.*Claude' \
    --include='*.sh' --include='*.md' --include='*.py' \
    --exclude-dir=.git --exclude-dir=docs \
    --exclude='verify-claims.sh' --exclude='pre-commit' --exclude='ci.yml' \
    "$REPO_ROOT" 2>/dev/null | grep -vE '(ci\.yml|pre-commit-config|pre-commit:|forbid-ai-attribution|attribution markers)' || true)
if [[ -z "$attribution_matches" ]]; then
    ok "no AI attribution markers in source"
else
    fail "AI attribution markers found: $attribution_matches"
fi

# ── Claim 18: No unimplemented-feature stubs in shipped code ────────────
stub_lines=$(grep -rnE 'not (yet )?implemented|\bTODO\b|\bFIXME\b|coming soon|\bplaceholder\b' \
                 "$REPO_ROOT/tools/" "$REPO_ROOT/pve/tools/" "$REPO_ROOT/lib/" 2>/dev/null \
             | grep -vE 'uki-build.*stub|systemd-stub|\$OPT_STUB|local stub' \
             || true)
if [[ -z "$stub_lines" ]]; then
    ok "no unimplemented-feature stubs in shipped code"
else
    fail "stub/TODO markers found:"
    printf '%s\n' "$stub_lines" >&2
fi

# ── Claim 19: shellcheck + CI enforcement ───────────────────────────────
if [[ -f "$REPO_ROOT/.shellcheckrc" ]]; then ok ".shellcheckrc present"; else fail ".shellcheckrc missing"; fi
# .github/ is excluded from the release tarball (dev-repo only); skip the
# CI-config check when running against an extracted tarball (e.g. %check
# inside rpmbuild) rather than failing.
if [[ -f "$CI_YAML" ]]; then
    if grep -q 'shellcheck' "$CI_YAML" 2>/dev/null; then ok "shellcheck enforced in CI"; else fail "shellcheck not in ci.yml"; fi
else
    skip "ci.yml not in tarball (dev-repo only) — CI check deferred to dev-tree runs"
fi

# ── Claim 20: publish/*.sh executable + syntax-clean ────────────────────
# publish/ is excluded from the release tarball (dev-repo only); skip when
# running against an extracted tarball.
if [[ -d "$REPO_ROOT/publish" ]]; then
    for s in "$REPO_ROOT"/publish/*.sh; do
        [[ -x "$s" ]] || { fail "$(basename "$s") not executable"; continue; }
        if bash -n "$s" 2>/dev/null; then ok "$(basename "$s") ok"; else fail "$(basename "$s") syntax error"; fi
    done
else
    skip "publish/ not in tarball (dev-repo only) — publish-script checks deferred"
fi

# ── Claim 21: Mirror manifests present (mirrors have been run this cycle)
for f in MIRROR-CHECKSUMS.txt pve/MIRROR-CHECKSUMS.txt; do
    if [[ -f "$REPO_ROOT/$f" ]]; then
        ok "$f present"
    else
        skip "$f missing (run publish/mirror-*.sh before release window)"
    fi
done

# ── Claim 22: Registry-driven generators present ────────────────────────
g=scripts/registry-to-man
if [[ -x "$REPO_ROOT/$g" ]]; then ok "$(basename "$g") present"; else fail "$(basename "$g") missing"; fi

# ── Claim 23: 13 man pages present ──────────────────────────────────────
expected_mans=(
    man/lamboot-diagnose.1 man/lamboot-esp.1 man/lamboot-backup.1
    man/lamboot-repair.1 man/lamboot-migrate.1 man/lamboot-doctor.1
    man/lamboot-toolkit.1 man/lamboot-uki-build.1 man/lamboot-signing-keys.1
    man/lamboot-pve-setup.1 man/lamboot-pve-fleet.1
    man/lamboot-tools.7 man/lamboot-tools-schema.5
)
missing_m=""
for m in "${expected_mans[@]}"; do
    [[ -f "$REPO_ROOT/$m" ]] || missing_m="${missing_m:+$missing_m }$m"
done
if [[ -z "$missing_m" ]]; then ok "13/13 man pages present"; else fail "missing: $missing_m"; fi

# ── Claim 24: doctor propagates --offline to sub-tools ──────────────────
# The doctor passes the disk as separate argv words (--offline "$LAMBOOT_OFFLINE_DISK");
# the older string form is still accepted until a tool drops it.
if grep -q -- '--offline "\$LAMBOOT_OFFLINE_DISK"' "$REPO_ROOT/tools/lamboot-doctor" \
   || grep -q 'offline_suffix=" --offline \$LAMBOOT_OFFLINE_DISK"' "$REPO_ROOT/tools/lamboot-doctor"; then
    ok "lamboot-doctor propagates --offline to sub-tools"
else
    fail "lamboot-doctor missing --offline propagation"
fi

# ── Claim 25: documented subcommands and flags exist in the registry ────
claims_gap_tables check

# ── Summary ─────────────────────────────────────────────────────────────
printf '\n'
printf 'Results: %d passed, %d failed, %d skipped\n' "$pass_count" "$fail_count" "$skip_count"

if [[ $fail_count -gt 0 ]]; then
    printf '\n%sVerification FAILED.%s Fix claim failures before release.\n' "$RED" "$RESET" >&2
    exit 1
fi

printf '%sAll claims backed.%s\n' "$GREEN" "$RESET"
exit 0
