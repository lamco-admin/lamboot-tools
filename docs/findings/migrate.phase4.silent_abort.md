# migrate.phase4.silent_abort

<!-- finding-meta
{"id": "migrate.phase4.silent_abort", "kind": "finding", "title": "sgdisk --mbrtogpt aborted write", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "phase4", "severities": ["critical"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.phase4.silent_abort/", "needs_review": false}
-->

sgdisk printed 'Aborting write' while converting the MBR to GPT, so the partition table wasn't written. It does that when the last MBR partition reaches the end of the disk and leaves no room for the backup GPT header, and it can still exit 0.

## Facts

- Tool: `lamboot-migrate`
- Category: `phase4`
- Severities it can have: critical
- Statuses it can have: fail
- Emitted from: `tools/lamboot-migrate`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| critical | fail | `sgdisk --mbrtogpt aborted write` | `sgdisk printed 'Aborting write': the last partition leaves no room for the backup GPT header. Phase 3b should have shrunk it, and nothing was written to the partition table.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

After `sgdisk --mbrtogpt` the tool reads sgdisk's output, because the exit code isn't enough. The text Aborting write is critical and stops the run before the next phase.

## What to do

The tool's suggestion: `Check the free space at the end of the disk with preflight, then run the conversion again.`

```console
$ sudo lamboot-migrate preflight
```

Also useful:

```console
$ sudo lamboot-migrate rollback
```

Nothing was written to the partition table. Check the free space at the end of the disk, then run the conversion again; the shrink phase makes room when the last partition is an unmounted ext4 one:

The backup the run made is still there if you want the saved first MiB back:

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.

## Related findings

- [`migrate.rollback.no_backup`](migrate.rollback.no_backup.md)
- [`migrate.phase3b.cannot_shrink_mounted`](migrate.phase3b.cannot_shrink_mounted.md)
