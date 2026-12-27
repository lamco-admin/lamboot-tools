# migrate.preflight.existing_esp

<!-- finding-meta
{"id": "migrate.preflight.existing_esp", "kind": "finding", "title": "Existing ESP detected: Phase 5 will reuse it", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "preflight", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.preflight.existing_esp/", "needs_review": false}
-->

The disk already has an ESP, so the conversion reuses it and doesn't shrink or create one.

## Facts

- Tool: `lamboot-migrate`
- Category: `preflight`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-migrate`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `Existing ESP detected: Phase 5 will reuse it` | `Partition <existing_esp_chk> on <OPT_DISK> is already an ESP. No shrink/create needed.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The preflight found a partition of ESP type on the target disk. Info.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.

## Related findings

- [`migrate.preflight.shrink_required`](migrate.preflight.shrink_required.md)
