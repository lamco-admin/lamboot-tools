# migrate.preflight.insufficient_free_space

<!-- finding-meta
{"id": "migrate.preflight.insufficient_free_space", "kind": "finding", "title": "Insufficient free space at end of disk", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "preflight", "severities": ["error"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.preflight.insufficient_free_space/", "needs_review": false}
-->

The disk lacks the room for an ESP, and on an MBR disk for GPT's backup table, even after shrinking the last partition.

## Facts

- Tool: `lamboot-migrate`
- Category: `preflight`
- Severities it can have: error
- Statuses it can have: fail
- Emitted from: `tools/lamboot-migrate`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `Insufficient free space at end of disk` | `<disk> has <value>: <free_mb> MB unallocated, <shrinkable_mb> MB shrinkable from the last partition (<last_part_dev>, <last_part_fstype>).<why>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The preflight adds free space and what the last partition can shrink and compares it with --esp-size. Too little is an error.

## What to do

The tool's suggestion: `Use a smaller --esp-size, or: <ways>.`

```console
$ lamboot-migrate to-uefi --dry-run --esp-size 128
$ lamboot-migrate to-uefi --dry-run --method C --esp-disk /dev/sdb
```

Use a smaller ESP size, free space on the disk, or put the ESP on a second, empty disk:

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.

## Related findings

- [`migrate.preflight.shrink_required`](migrate.preflight.shrink_required.md)
