# migrate.method_c.carrier_refused

<!-- finding-meta
{"id": "migrate.method_c.carrier_refused", "kind": "finding", "title": "The carrier disk can't be used", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "preflight", "severities": ["critical"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.method_c.carrier_refused/", "needs_review": false}
-->

The disk named for Method C's new ESP can't be used.

## Facts

- Tool: `lamboot-migrate`
- Category: `preflight`
- Severities it can have: critical
- Statuses it can have: fail
- Emitted from: `tools/lamboot-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| critical | fail | `The carrier disk can't be used` | `<CARRIER_PROBLEM>.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The disk is the root disk, holds a mounted filesystem, belongs to LVM, RAID or LUKS, is removable, is too small, or can't be read or identified. Critical, and nothing is changed.

## What to do

The tool's suggestion: `Name an empty disk that isn't the root disk with --esp-disk.`

Name an empty disk that isn't the root disk with --esp-disk.

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.
