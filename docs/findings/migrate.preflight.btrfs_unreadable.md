# migrate.preflight.btrfs_unreadable

<!-- finding-meta
{"id": "migrate.preflight.btrfs_unreadable", "kind": "finding", "title": "The btrfs superblock can't be read", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "preflight", "severities": ["error"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.preflight.btrfs_unreadable/", "needs_review": false}
-->

btrfs couldn't say what the filesystem is or how small it can be made.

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
| error | fail | `The btrfs superblock can't be read` | `the btrfs superblock of <dev> can't be read, so the filesystem isn't shrunk` |
| error | fail | `The smallest size of the filesystem can't be read` | `btrfs didn't say how small the filesystem on <dev> can be made (mounted read-only to ask)` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The preflight reads the superblock and asks for the smallest size on a read-only mount. A failure of either is an error.

## What to do

The tool's suggestion: `Convert from live media (Method B), or put the ESP on a second disk (Method C).`

```console
$ sudo btrfs check --readonly /dev/sda2
```

Check the filesystem while it is unmounted, then run the preflight again:

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.

## Related findings

- [`migrate.preflight.insufficient_free_space`](migrate.preflight.insufficient_free_space.md)
