#!/usr/bin/env bats
# One page per finding id in docs/findings, written from the catalog. These
# tests prove the pages and the catalog agree, that a page never shows a command
# the tools don't have, and that the library's documentation URL lands on the
# page. Nothing here touches the machine the tests run on.

bats_require_minimum_version 1.5.0
load support/helpers
load support/dev-only

REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
CATALOG="$REPO_ROOT/docs/findings/catalog.json"
PAGES="$REPO_ROOT/docs/findings"

setup() {
    lbt_need jq
    lbt_need python3
    lbt_isolate_env
}

# Every id with a page: the fixed ids, the families, and the ids of a family whose values the code lists.
all_ids() {
    jq -r '.ids[].id, .families[].id, (.families[].instances[]?)' "$CATALOG"
}

# Ids that a released version printed and this one doesn't; each keeps a page.
alias_ids() {
    jq -r '.[].old' "$PAGES/aliases.json"
}

# Pages are the flat docs/findings/*.md files other than the two generated indexes.
page_files() {
    local f
    for f in "$PAGES"/*.md; do
        case "${f##*/}" in INDEX.md|README.md) continue ;; esac
        printf '%s\n' "$f"
    done
}

# The pages of ids the tools emit, which have the five sections of the contract.
finding_page_files() {
    local f id
    while IFS= read -r f; do
        id="${f##*/}"; id="${id%.md}"
        grep -qxF -- "$id" <(alias_ids) || printf '%s\n' "$f"
    done < <(page_files)
}

@test "every id and family has a page whose first line is its id" {
    local id
    while IFS= read -r id; do
        [ -f "$PAGES/$id.md" ] || { echo "no page for $id" >&2; return 1; }
        [ "$(head -n 1 "$PAGES/$id.md")" = "# $id" ] || { echo "$id.md: first line is '$(head -n 1 "$PAGES/$id.md")'" >&2; return 1; }
    done < <({ all_ids; alias_ids; })
}

@test "no page exists for an id the catalog or the alias list doesn't have" {
    local f id
    { all_ids; alias_ids; } | sort > "$BATS_TEST_TMPDIR/ids"
    while IFS= read -r f; do
        id="${f##*/}"; id="${id%.md}"
        grep -qxF -- "$id" "$BATS_TEST_TMPDIR/ids" || { echo "page without an id: ${f##*/}" >&2; return 1; }
    done < <(page_files)
    [ ! -d "$PAGES/esp" ] || { echo "the old category directories must be gone" >&2; return 1; }
}

@test "the pages, the index and the handoff files equal a fresh run of the generator" {
    lbt_dev_only docs/findings/_source
    run python3 "$REPO_ROOT/scripts/gen-findings-index.py" --root "$REPO_ROOT" --check all
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
}

@test "every page's metadata block names the page's own id and agrees with the catalog" {
    run python3 -I - "$REPO_ROOT" <<'PY'
import json, re, sys, os
root = sys.argv[1]
cat = json.load(open(os.path.join(root, "docs/findings/catalog.json")))
by = {e["id"]: e for e in cat["ids"] + cat["families"]}
inst = {}
for f in cat["families"]:
    for i in f.get("instances", []):
        inst[i] = f
bad = []
for id_, e in list(by.items()) + list(inst.items()):
    text = open(os.path.join(root, "docs/findings", id_ + ".md"), encoding="utf-8").read()
    m = re.search(r"<!-- finding-meta\n(.*?)\n-->", text, re.S)
    if not m:
        bad.append("%s: no metadata block" % id_)
        continue
    meta = json.loads(m.group(1))
    for key in ("id", "tool", "category", "severities", "statuses"):
        if id_ in inst and key == "id":
            if meta["id"] != id_ or meta.get("family") != e["id"]:
                bad.append("%s: metadata names %r in family %r" % (id_, meta["id"], meta.get("family")))
            continue
        if id_ in inst and key == "category" and e["id"].startswith("capcheck.domain."):
            continue
        if meta.get(key) != e[key]:
            bad.append("%s: %s is %r, catalog says %r" % (id_, key, meta.get(key), e[key]))
print("\n".join(bad))
sys.exit(1 if bad else 0)
PY
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
}

@test "every command a page shows parses against the tools' registries" {
    lbt_unless_repacked tools/lamboot-inspect
    run python3 -I - "$REPO_ROOT" <<'PY'
import importlib.util, json, os, re, sys
root = sys.argv[1]
spec = importlib.util.spec_from_file_location("gen_findings_index", os.path.join(root, "scripts/gen-findings-index.py"))
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
regs = mod.dump_registries(root, None, None)
bad, shown = [], 0
for fn in sorted(os.listdir(os.path.join(root, "docs/findings"))):
    if not fn.endswith(".md") or fn in ("INDEX.md", "README.md"):
        continue
    text = open(os.path.join(root, "docs/findings", fn), encoding="utf-8").read()
    for block in re.findall(r"```console\n(.*?)```", text, re.S):
        for line in block.splitlines():
            if not line.startswith("$ "):
                continue
            shown += 1
            for problem in mod.validate_command(line[2:], regs):
                bad.append("%s: %s: %s" % (fn, line, problem))
print("\n".join(bad))
print("commands checked: %d" % shown, file=sys.stderr)
sys.exit(1 if bad or shown < 100 else 0)
PY
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
}

@test "finding_doc_url for every id gives the address of a page in this repository" {
    local id url rel
    export LAMBOOT_LIB_DIR="$REPO_ROOT/lib"
    # shellcheck disable=SC1091
    source "$LBT_REPO/lib/lamboot-toolkit-lib.sh"
    while IFS= read -r id; do
        url=$(finding_doc_url "$id")
        [[ "$url" == "$LAMBOOT_DOC_BASE/"*/ ]] || { echo "$id: $url isn't base/page-id/" >&2; return 1; }
        rel="${url#"$LAMBOOT_DOC_BASE"/}"
        rel="${rel%/}"
        [ -f "$PAGES/$rel.md" ] || { echo "$id: $url has no page ($rel.md)" >&2; return 1; }
        [ "$rel" = "$id" ] || { echo "$id: the page is $rel" >&2; return 1; }
    done < <({ all_ids; alias_ids; })
}

@test "the base URL is the product's findings address on the site, with no .md and no repository path" {
    source "$LBT_REPO/lib/lamboot-toolkit-lib.sh"
    [ "$LAMBOOT_DOC_BASE" = "https://lamco.ai/products/lamboot-tools/findings" ]
}

@test "the retired domain is in no page and no handoff file" {
    local old="lamboot""."dev
    run grep -rIil -F -- "$old" "$PAGES" $(ls -d "$REPO_ROOT/docs/handoff" 2>/dev/null)
    [ "$status" -eq 1 ]
}

@test "every link in a page leads to a file that exists, and every repository path it names exists" {
    run python3 -I - "$REPO_ROOT" <<'PY'
import os, re, sys
root = sys.argv[1]
pages = os.path.join(root, "docs/findings")
bad = []
for fn in sorted(os.listdir(pages)):
    if not fn.endswith(".md"):
        continue
    text = open(os.path.join(pages, fn), encoding="utf-8").read()
    body = re.sub(r"```.*?```", "", text, flags=re.S)
    for target in re.findall(r"\]\(([^)\s]+)\)", body):
        if re.match(r"[a-z][a-z0-9+.-]*:", target):
            continue
        path = os.path.normpath(os.path.join(pages, target.split("#")[0]))
        if not os.path.exists(path):
            bad.append("%s: link to %s" % (fn, target))
    for path in re.findall(r"`((?:docs|tools|lib|scripts|man|pve|packaging)/[A-Za-z0-9_./-]+)`", body):
        if path.startswith("tools/lamboot_inspect/"):
            continue
        if not os.path.exists(os.path.join(root, path)):
            bad.append("%s: names %s, which isn't in the repository" % (fn, path))
    for target in re.findall(r"\]\((https?://[^)\s]+)\)", body):
        bad.append("%s: external link %s" % (fn, target))
print("\n".join(bad))
sys.exit(1 if bad else 0)
PY
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
}

@test "no page claims the tool does what a no-op does: each has the sections the contract promises" {
    local f
    while IFS= read -r f; do
        for h in "## Facts" "## What the tool reports" "## How the tool decides" "## What to do" "## What the tool won't do for you"; do
            grep -qxF -- "$h" "$f" || { echo "${f##*/}: no section '$h'" >&2; return 1; }
        done
    done < <(finding_page_files)
}

@test "a retired or renamed id's page says what changed and what to do" {
    local id f
    while IFS= read -r id; do
        f="$PAGES/$id.md"
        for h in "## Facts" "## What changed" "## What to do"; do
            grep -qxF -- "$h" "$f" || { echo "$id.md: no section '$h'" >&2; return 1; }
        done
        grep -qE '^This finding id is (retired|renamed|replaced by a family of ids):' "$f" || { echo "$id.md: doesn't say it is retired or renamed" >&2; return 1; }
    done < <(alias_ids)
}

@test "every page marked Needs review says what the open point is" {
    local f n=0
    while IFS= read -r f; do
        if grep -q '^Needs review: ' "$f"; then
            n=$((n + 1))
            [ "$(grep -c '^Needs review: ' "$f")" -ge 1 ]
            grep -q '"needs_review": true' "$f" || { echo "${f##*/}: marked in the text but not in the metadata" >&2; return 1; }
        else
            ! grep -q '"needs_review": true' "$f" || { echo "${f##*/}: marked in the metadata but not in the text" >&2; return 1; }
        fi
    done < <(page_files)
    echo "pages needing review: $n" >&2
}

@test "the index lists every id and family once, under its tool" {
    local id
    while IFS= read -r id; do
        [ "$(grep -cF -- "| \`$id\`" "$PAGES/INDEX.md")" -eq 1 ] || [ "$(grep -cF -- "| \`$id\` (family)" "$PAGES/INDEX.md")" -eq 1 ] \
            || { echo "$id isn't listed once in INDEX.md" >&2; return 1; }
    done < <(jq -r '.ids[].id, .families[].id' "$CATALOG")
}

@test "prose rules hold: no em or en dash outside the tool's quoted text" {
    run python3 -I - "$REPO_ROOT" <<'PY'
import os, re, sys
root = sys.argv[1]
d = os.path.join(root, "docs/findings")
bad = []
for fn in sorted(os.listdir(d)):
    if not fn.endswith(".md"):
        continue
    text = open(os.path.join(d, fn), encoding="utf-8").read()
    text = re.sub(r"<!-- finding-meta.*?-->", "", text, flags=re.S)
    text = re.sub(r"```.*?```", "", text, flags=re.S)
    text = re.sub(r"`[^`]*`", "", text)
    if "\u2014" in text or "\u2013" in text:
        bad.append(fn)
print("\n".join(bad))
sys.exit(1 if bad else 0)
PY
    [ "$status" -eq 0 ] || { echo "dashes in: $output" >&2; return 1; }
}
