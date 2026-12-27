# efivarfs on some kernels (openSUSE Leap 16.0, 6.12) can't seek: `tail -c +5 FILE`
# fails there with "Illegal seek". A fifo doesn't reproduce it, because tail sees a
# fifo and reads it through. These stand-ins refuse, as that kernel does, every read
# that seeks in a file under an efivars directory, and pass everything else on.
lbt_noseek_efivars() {
    local d="$BATS_TEST_TMPDIR/noseek" t real
    mkdir -p "$d"
    for t in tail od dd; do
        real=$(command -v "$t")
        cat > "$d/$t" <<STUB
#!/bin/bash
t=$t real=$real
STUB
        cat >> "$d/$t" <<'STUB'
var="" seek=""
for a in "$@"; do
    case "$a" in */efivars/*) var="$a" ;; esac
    case "$t:$a" in tail:+[0-9]*|od:-j*|od:--skip-bytes*|dd:skip=*) seek=1 ;; esac
done
[[ "$(readlink /proc/self/fd/0 2>/dev/null)" != */efivars/* ]] || var="standard input"
if [[ -n "$var" && -n "$seek" ]]; then
    echo "$t: $var: cannot seek: Illegal seek" >&2
    exit 1
fi
exec "$real" "$@"
STUB
        chmod +x "$d/$t"
    done
    PATH="$d:$PATH"
}
