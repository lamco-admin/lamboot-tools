#!/usr/bin/env bats
# An id that 0.9.2 printed and 0.10.0 doesn't is in docs/findings/aliases.json,
# keeps a page, and points at what replaced it. The list is checked against the
# release history, which comes from scanning the 0.9.2 tag.

load support/helpers
load support/dev-only

ALIASES="$BATS_TEST_DIRNAME/../docs/findings/aliases.json"
CATALOG="$BATS_TEST_DIRNAME/../docs/findings/catalog.json"
HISTORY="$BATS_TEST_DIRNAME/../docs/findings/_source/data/finding-history.json"
PAGES="$BATS_TEST_DIRNAME/../docs/findings"

setup() {
    lbt_require_jq
}

# Every id a current tool can print or has a page for.
current_ids() {
    jq -r '.ids[].id, .families[].id, (.families[].instances[]?)' "$CATALOG" | sort -u
}

@test "each alias has an old id, a new id or null, a known status and the version it applies from" {
    run jq -e 'type == "array" and length >= 1 and all(.[];
        (keys | sort) == ["new","old","since","status"]
        and (.old | type == "string" and length > 0)
        and (.new == null or (.new | type == "string" and length > 0))
        and (.status | IN("renamed","retired","became_family"))
        and .since == "0.10.0")' "$ALIASES"
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
}

@test "every alias's new id exists in the catalog" {
    local new
    current_ids > "$BATS_TEST_TMPDIR/current"
    while IFS= read -r new; do
        grep -qxF -- "$new" "$BATS_TEST_TMPDIR/current" || { echo "alias target $new isn't in the catalog" >&2; return 1; }
    done < <(jq -r '.[] | select(.new != null) | .new' "$ALIASES")
}

@test "no alias's old id is an id the tools print now" {
    local old
    current_ids > "$BATS_TEST_TMPDIR/current"
    while IFS= read -r old; do
        ! grep -qxF -- "$old" "$BATS_TEST_TMPDIR/current" || { echo "$old is a current id and an alias" >&2; return 1; }
    done < <(jq -r '.[].old' "$ALIASES")
}

@test "the list is complete: every id 0.9.2 or a later release printed is a current id or an alias" {
    lbt_dev_only docs/findings/_source
    local id
    current_ids > "$BATS_TEST_TMPDIR/current"
    jq -r '.[].old' "$ALIASES" | sort > "$BATS_TEST_TMPDIR/aliased"
    jq -e '.scanned | index("0.9.2")' "$HISTORY" > /dev/null
    while IFS= read -r id; do
        grep -qxF -- "$id" "$BATS_TEST_TMPDIR/current" && continue
        grep -qxF -- "$id" "$BATS_TEST_TMPDIR/aliased" || { echo "$id was printed by a release and is neither current nor an alias" >&2; return 1; }
    done < <(jq -r '.scanned[(.scanned | index("0.9.2")):] as $new | .ids | to_entries[] | select(.value[1] as $last | $new | index($last)) | .key' "$HISTORY")
}

@test "every alias was printed by 0.9.2, so the list holds no invented ids" {
    lbt_dev_only docs/findings/_source
    local old
    while IFS= read -r old; do
        [ "$(jq -r --arg o "$old" '.ids[$o][1] // ""' "$HISTORY")" = "0.9.2" ] || { echo "$old wasn't printed by 0.9.2" >&2; return 1; }
    done < <(jq -r '.[].old' "$ALIASES")
}

@test "every alias keeps a page that names its old id and its address on the site" {
    local old
    while IFS= read -r old; do
        [ "$(head -n 1 "$PAGES/$old.md")" = "# $old" ] || { echo "$old.md: wrong first line" >&2; return 1; }
        grep -qF -- "\"url\": \"https://lamco.ai/products/lamboot-tools/findings/$old/\"" "$PAGES/$old.md" || { echo "$old.md: no site address in its metadata" >&2; return 1; }
    done < <(jq -r '.[].old' "$ALIASES")
}

@test "a page for a retired or renamed id links to its replacement's page" {
    local old new
    while IFS=$'\t' read -r old new; do
        [ "$new" != null ] || continue
        grep -qF -- "($new.md)" "$PAGES/$old.md" || { echo "$old.md doesn't link to $new.md" >&2; return 1; }
        [ -f "$PAGES/$new.md" ]
    done < <(jq -r '.[] | [.old, (.new // "null")] | join("\t")' "$ALIASES")
}

@test "the history file covers the releases it says it scanned, and every id has a first and a last" {
    lbt_dev_only docs/findings/_source
    run jq -e '(.scanned | length) >= 2 and (.ids | length) > 200 and all(.ids[]; length == 2 and (.[0] | type == "string") and (.[1] | type == "string"))' "$HISTORY"
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
}

@test "every page's since version is the history's first release, or this release for an id the history doesn't have" {
    lbt_dev_only docs/findings/_source
    run python3 -I - "$BATS_TEST_DIRNAME/.." <<'PY'
import json, os, re, sys
root = sys.argv[1]
hist = json.load(open(os.path.join(root, "docs/findings/_source/data/finding-history.json")))
cat = json.load(open(os.path.join(root, "docs/findings/catalog.json")))
entries = {e["id"]: (e["id"], e["tool"]) for e in cat["ids"] + cat["families"]}
for f in cat["families"]:
    for i in f.get("instances", []):
        entries[i] = (f["id"], f["tool"])
bad = []
for page_id, (key, tool) in sorted(entries.items()):
    text = open(os.path.join(root, "docs/findings", page_id + ".md"), encoding="utf-8").read()
    meta = json.loads(re.search(r"<!-- finding-meta\n(.*?)\n-->", text, re.S).group(1))
    if tool == "lamboot-inspect":
        want = None
    elif key in hist["ids"]:
        want = hist["ids"][key][0]
    else:
        want = re.search(r'^version = "([^"]+)"', open(os.path.join(root, "packaging/release.toml")).read(), re.M).group(1)
    if meta.get("since") != want:
        bad.append("%s: since is %r, the history says %r" % (page_id, meta.get("since"), want))
    floor = want is not None and want == hist["scanned"][0]
    if bool(meta.get("since_is_floor")) != floor:
        bad.append("%s: since_is_floor is %r" % (page_id, meta.get("since_is_floor")))
    line = [l for l in text.splitlines() if l.startswith("- Since: ")]
    if want is None:
        if line:
            bad.append("%s: shows a since line without a version" % page_id)
    elif line != ["- Since: %s" % (want + " or earlier" if floor else want)]:
        bad.append("%s: since line is %r" % (page_id, line))
print("\n".join(bad[:20]))
sys.exit(1 if bad else 0)
PY
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
}
