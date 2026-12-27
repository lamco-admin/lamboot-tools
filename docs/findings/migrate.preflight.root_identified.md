# migrate.preflight.root_identified

<!-- finding-meta
{"id": "migrate.preflight.root_identified", "kind": "finding", "title": "The target's root filesystem", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "preflight", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.preflight.root_identified/", "needs_review": false}
-->

With `--method B`, the tool found the filesystem that holds the installed system on the disk to convert. Check that the device in the message is the one you mean.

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
| info | pass | `The target's root filesystem` | `root filesystem: <found> (<value><MIGRATE_ROOT_SUBVOL>, label <value>).` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool looks into each filesystem of the disk, read only. One counts as the root when it holds an os-release file and an fstab whose line for `/` names that same filesystem. Its position on the disk doesn't matter.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.

## Related findings

- [`migrate.preflight.root_not_identified`](migrate.preflight.root_not_identified.md)
