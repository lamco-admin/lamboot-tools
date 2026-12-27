# shellcheck shell=bash
# assert_documentation_pages UNIT: every man: page a unit's Documentation=
# names is a page this checkout ships.
assert_documentation_pages() {
    local ref name section
    while IFS= read -r ref; do
        name=${ref#man:}; name=${name%(*}
        section=${ref##*(}; section=${section%)}
        [ -f "$BATS_TEST_DIRNAME/../man/$name.$section" ] \
            || { echo "$1 names $ref, and man/$name.$section doesn't exist" >&2; return 1; }
    done < <(grep -o 'man:[A-Za-z0-9_.-]*([0-9])' "$1")
}
