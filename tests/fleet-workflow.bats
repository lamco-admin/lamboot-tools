#!/usr/bin/env bats
# The fleet test runs from a timer on the lab's own machine, not from GitHub. These read the workflow and the
# documents as text, so a job that reaches for a hypervisor or posts to a public repository can't come back unseen.

load support/dev-only

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
    WF="$REPO_ROOT/.github/workflows/fleet-test.yml"
    # Comments explain the history and may name what the workflow no longer does.
    CODE="$(grep -v '^[[:space:]]*#' "$WF" 2>/dev/null)" || true
}

@test "fleet workflow: nothing starts it on a schedule" {
    lbt_dev_only .github/workflows/fleet-test.yml
    ! grep -qE '^[[:space:]]*(schedule:|- cron:)' <<< "$CODE"
}

@test "fleet workflow: no job runs on a hypervisor runner" {
    ! grep -rqE 'runs-on:.*pve' "$REPO_ROOT/.github/workflows"
}

@test "fleet workflow: every job and the posting step are switched off" {
    lbt_dev_only .github/workflows/fleet-test.yml
    jobs=$(awk '/^jobs:/{j=1;next} j && /^  [A-Za-z0-9_-]+:$/' <<< "$CODE" | grep -c .)
    off=$(grep -cE '^    if: \$\{\{ false \}\}' <<< "$CODE")
    [ "$jobs" -ge 1 ]
    [ "$off" -eq "$jobs" ]
    awk '/- name: Publish results/{p=1;getline;print;exit}' <<< "$CODE" | grep -qF 'if: ${{ false }}'
}

@test "fleet workflow: no workflow hands the publish step a token or a target" {
    ! grep -rqE 'FLEET_PUBLISH_(TOKEN|URL)' "$REPO_ROOT/.github/workflows"
}

@test "fleet workflow: the spec doesn't say the nightly run is on" {
    lbt_dev_only docs/SPEC-LAMBOOT-TOOLKIT-V1.md
    spec="$REPO_ROOT/docs/SPEC-LAMBOOT-TOOLKIT-V1.md"
    grep -qF "isn't enabled yet" "$spec"
    ! grep -qE 'Nightly fleet test running|nightly fleet test runs|\(nightly, outside GitHub\): a timer on the lab.s own machine runs' "$spec"
}

@test "fleet workflow: the spec and the changelog don't promise a run from GitHub" {
    lbt_dev_only docs/SPEC-LAMBOOT-TOOLKIT-V1.md
    ! grep -qE 'scheduled nightly, manually triggerable|GitHub Actions triggers it' "$REPO_ROOT/docs/SPEC-LAMBOOT-TOOLKIT-V1.md"
    grep -qF 'never ran a fleet test' "$REPO_ROOT/CHANGELOG.md"
}
