# migrate.preflight.shrink_required

<!-- finding-meta
{"id": "migrate.preflight.shrink_required", "kind": "finding", "title": "Will shrink last partition to make room for ESP", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "preflight", "severities": ["warning"], "statuses": ["warn"], "remediation": "manual", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.preflight.shrink_required/", "needs_review": false}
-->

There's no free space at the end of the disk, so the conversion will shrink the last partition to make room for the ESP.

## Facts

- Tool: `lamboot-migrate`
- Category: `preflight`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `tools/lamboot-migrate`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `Will shrink last partition to make room for ESP` | `No unallocated space at end of <disk>; Phase 3b will shrink <LAMBOOT_SHRINK_DESC> from <part_size_mb> MB to <new_part_mb> MB to free <need_mb> MB for the ESP.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The preflight compares the free space with the ESP size. When there isn't enough and the last partition holds an ext4 or single-device btrfs filesystem that can give it up, it warns, and the shrink runs before any other change. For btrfs the smallest size is the one btrfs reports, plus 1 GiB.

## What to do

The tool's suggestion: `Phase 3b shrinks the filesystem, then the partition, before anything else.`

```console
$ lamboot-migrate to-uefi --dry-run --esp-size 256
```

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.

## Related findings

- [`migrate.preflight.insufficient_free_space`](migrate.preflight.insufficient_free_space.md)
- [`migrate.phase3b.cannot_shrink_mounted`](migrate.phase3b.cannot_shrink_mounted.md)
