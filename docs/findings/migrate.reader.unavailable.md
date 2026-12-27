# migrate.reader.unavailable

<!-- finding-meta
{"id": "migrate.reader.unavailable", "kind": "finding", "title": "lamboot-reader isn't installed, so GRUB drift wasn't checked", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "preflight", "severities": ["info"], "statuses": ["skip"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.reader.unavailable/", "needs_review": false}
-->

lamboot-reader isn't installed, so the check for drift between GRUB's menu and /etc/default/grub was skipped.

## Facts

- Tool: `lamboot-migrate`
- Category: `preflight`
- Severities it can have: info
- Statuses it can have: skip
- Emitted from: `tools/lamboot-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | skip | `lamboot-reader isn't installed, so GRUB drift wasn't checked` | `Install lamboot-reader to compare the generated GRUB menu with /etc/default/grub before the boot entries are written.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The command looks for lamboot-reader on the PATH. Missing is a skip, never an error.

## What to do

Install lamboot-reader to have the check run.

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.
