# shellcheck shell=bash
# gone PID: no such process, or a dead one nobody has reaped. A CI container
# without an init never reaps an orphan, and kill -0 succeeds on it for good.
gone() {
    local st
    st=$(awk '/^State:/ { print $2 }' "/proc/$1/status" 2>/dev/null) || return 0
    [ -z "$st" ] || [ "$st" = Z ]
}
