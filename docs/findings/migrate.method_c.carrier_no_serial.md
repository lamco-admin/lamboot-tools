# migrate.method_c.carrier_no_serial

<!-- finding-meta
{"id": "migrate.method_c.carrier_no_serial", "kind": "finding", "title": "The carrier disk has no serial number or WWN", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "preflight", "severities": ["info"], "statuses": ["pass"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.method_c.carrier_no_serial/", "needs_review": false}
-->

The carrier disk has no serial number or WWN.

## Facts

- Tool: `lamboot-migrate`
- Category: `preflight`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `The carrier disk has no serial number or WWN` | `<OPT_DISK> can only be recognized later by its size and by the GPT identifier written when the ESP is created.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

Without either, the disk is recognized later by its size and the GPT identifier written when the ESP is created. Info.

## What to do

Nothing to do.

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.
