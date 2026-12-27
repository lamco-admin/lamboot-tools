# migrate.method_c.carrier_not_empty

<!-- finding-meta
{"id": "migrate.method_c.carrier_not_empty", "kind": "finding", "title": "The carrier disk isn't empty", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "preflight", "severities": ["warning"], "statuses": ["warn"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.method_c.carrier_not_empty/", "needs_review": false}
-->

The disk for Method C's new ESP already holds a partition table or data.

## Facts

- Tool: `lamboot-migrate`
- Category: `preflight`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `tools/lamboot-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `The carrier disk isn't empty` | `<OPT_DISK> holds <CARRIER_WHY_NONEMPTY>. to-uefi will ask you to type erase-<OPT_DISK> before it writes anything, and it saves the disk's first MiB first.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The carrier has a table, partitions or a signature. Warning: to-uefi asks you to type erase-<disk> before it writes, and it saves the disk's first MiB first.

## What to do

The tool's suggestion: `Use an empty disk, or type the word when asked.`

Use an empty disk, or type the word when asked.

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.
