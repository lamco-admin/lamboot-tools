# migrate.preflight.btrfs_progs_missing

<!-- finding-meta
{"id": "migrate.preflight.btrfs_progs_missing", "kind": "finding", "title": "btrfs-progs is needed to shrink <dev>", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "preflight", "severities": ["error"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.preflight.btrfs_progs_missing/", "needs_review": false}
-->

Room for the ESP has to come from a btrfs filesystem, and the btrfs program isn't installed.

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
| error | fail | `btrfs-progs is needed to shrink <dev>` | `Room for the ESP has to come from the btrfs filesystem on <dev>, and the btrfs program isn't installed.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

Asked when the last partition holds btrfs and has to be shrunk. It's an error, with exit 7.

## What to do

The tool's suggestion: `Install btrfs-progs and run preflight again.`

```console
$ lamboot-migrate preflight
```

Install btrfs-progs, then run the preflight again:

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.

## Related findings

- [`migrate.preflight.shrink_required`](migrate.preflight.shrink_required.md)
