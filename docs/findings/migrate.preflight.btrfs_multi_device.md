# migrate.preflight.btrfs_multi_device

<!-- finding-meta
{"id": "migrate.preflight.btrfs_multi_device", "kind": "finding", "title": "A btrfs filesystem on several devices isn't shrunk", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "preflight", "severities": ["error"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.preflight.btrfs_multi_device/", "needs_review": false}
-->

The btrfs filesystem to be shrunk is spread over several devices, and only a single-device one is shrunk.

## Facts

- Tool: `lamboot-migrate`
- Category: `preflight`
- Severities it can have: error
- Statuses it can have: fail
- Emitted from: `tools/lamboot-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `A btrfs filesystem on several devices isn't shrunk` | `<dev> belongs to a btrfs filesystem of <devices> devices; only a single-device btrfs is shrunk` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The preflight reads the number of devices from the superblock. More than one is an error.

## What to do

The tool's suggestion: `Convert from live media (Method B), or put the ESP on a second disk (Method C).`

```console
$ lamboot-migrate to-uefi --dry-run --method C --esp-disk /dev/sdb
```

Free space at the end of the disk yourself, or put the ESP on a second, empty disk:

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.

## Related findings

- [`migrate.preflight.insufficient_free_space`](migrate.preflight.insufficient_free_space.md)
