# Which documents each docs test reads. Source this from a docs-*.bats file.
#
# USER_DOCS are the documents a reader follows: the README, the guides and
# references in docs/, and the migrate runbooks. They carry the strictest
# checks. DEV_DOCS are the live design and runbook documents that stay in the
# development tree (the public sync ships no docs/ files); they may name the
# private repositories they describe, and are checked for commands, links,
# the old domain name, internal ids and lab VM numbers. SPECS are the
# per-tool contracts: only their status line and table are maintained here.
# HAND_MAN are the man pages no generator writes.

DOCS_REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"

USER_DOCS=(
    README.md
    docs/QUICK-START.md
    docs/CLI-CONTRACTS.md
    docs/EXIT-CODES.md
    docs/HELP-ARCHITECTURE.md
    docs/JSON-SCHEMA.md
    docs/TOOLKIT-OVERVIEW.md
    docs/DIAGNOSE-WORKFLOW.md
    docs/BIOS-TO-UEFI-MIGRATION.md
    docs/PROXMOX-FLEET-SETUP.md
    docs/lamboot-migrate/TROUBLESHOOTING.md
    docs/lamboot-migrate/UBUNTU-BIOS-TO-UEFI.md
)

DEV_DOCS=(
    docs/README.md
    docs/RELEASE.md
    docs/PACKAGING.md
    docs/PROXMOX-INTEGRATION-ROADMAP.md
    docs/CROSS-REPO-STATUS.md
    docs/ROADMAP-TOOLING-LANGUAGE-EVOLUTION-DRAFT.md
    docs/lamboot-migrate/VM-129-UBUNTU-25.10-BIOS-TO-UEFI-METHOD-B-CASE-STUDY.md
)

SPECS=(
    docs/SPEC-LAMBOOT-DIAGNOSE.md
    docs/SPEC-LAMBOOT-DOCTOR.md
    docs/SPEC-LAMBOOT-ESP.md
    docs/SPEC-LAMBOOT-REPAIR.md
    docs/SPEC-LAMBOOT-SIGNING-KEYS.md
    docs/SPEC-LAMBOOT-UKI-BUILD.md
    docs/SPEC-LAMBOOT-BACKUP.md
    docs/SPEC-LAMBOOT-TOOLKIT-V1.md
    docs/SPEC-LAMBOOT-BOOT-AUDIT-AND-HYGIENE.md
)

HAND_MAN=(man/lamboot-tools.7 man/lamboot-tools-schema.5)

# SHEETS are the correction sheets for the website manager. They quote wrong
# commands on purpose, so only the cleanliness checks read them.
SHEETS=(docs/handoff/website/*.md docs/handoff/website/corrections/*.md docs/handoff/website/pages/*.md)

# Elsewhere than in the development repository (the public repository, the
# release tarball) most of these aren't there, and what is there is checked.
# Here a missing one fails its test.
source "${BASH_SOURCE[0]%/*}/dev-only.bash"
if ! lbt_dev_repo "$DOCS_REPO"; then
    _docs_there() {
        local -n _list="$1"
        local f kept=()
        for f in "${_list[@]}"; do [ ! -e "$DOCS_REPO/$f" ] || kept+=("$f"); done
        _list=("${kept[@]}")
    }
    _docs_there USER_DOCS; _docs_there DEV_DOCS; _docs_there SPECS; _docs_there SHEETS
fi

# docs_lint CHECK FILE... : run one check of tests/support/docs_lint.py from the
# repository root; the problems print as FILE:LINE: message.
docs_lint() {
    local check="$1"
    shift
    ( cd "$DOCS_REPO" && LAMBOOT_LIB_DIR="$DOCS_REPO/lib" python3 -I tests/support/docs_lint.py "$DOCS_REPO" "$check" "$@" )
}
