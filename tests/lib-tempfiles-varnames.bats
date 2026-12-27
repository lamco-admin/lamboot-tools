#!/usr/bin/env bats
# make_temp_file and make_temp_dir store the path in a variable the caller
# names. printf -v writes to the innermost variable of that name, so a local of
# the same name inside the library would take the value and leave the caller's
# variable unset. lamboot-uki-build called `make_temp_dir dir dbcerts` and died
# under `set -u` for that reason.

load support/helpers

setup() {
    lbt_isolate_env
    lbt_load_lib
}

@test "make_temp_dir fills a caller's variable whatever ordinary name it has" {
    caller() {
        local dir made label kind where file path tmp out
        local name
        for name in dir made label kind where file path tmp out; do
            make_temp_dir "$name" probe
            [ -d "${!name}" ] || { echo "make_temp_dir left $name unset or wrong: '${!name-unset}'"; return 1; }
        done
    }
    caller
}

@test "make_temp_file fills a caller's variable whatever ordinary name it has" {
    caller() {
        local dir made label kind where file path tmp out
        local name
        for name in dir made label kind where file path tmp out; do
            make_temp_file "$name" probe
            [ -f "${!name}" ] || { echo "make_temp_file left $name unset or wrong: '${!name-unset}'"; return 1; }
        done
    }
    caller
}

@test "no tool passes a variable name that the temp-object function itself declares" {
    locals=$(awk '/^_lamboot_temp_object\(\) \{/{f=1} f && /^[[:space:]]*local /{print} f && /^\}/{exit}' "$LBT_LIB" \
        | tr ' ' '\n' | sed 's/=.*//' | grep -vx -e local -e '' | sort -u)
    [ -n "$locals" ]
    hits=""
    while read -r name; do
        [ "$name" = "__var" ] && continue
        found=$(grep -rnE "make_temp_(dir|file) $name( |\$)" "$LBT_REPO/tools" "$LBT_REPO/pve/tools" "$LBT_REPO/lib" || true)
        [ -z "$found" ] || hits+="$found"$'\n'
    done <<< "$locals"
    [ -z "$hits" ] || { echo "$hits"; false; }
}
