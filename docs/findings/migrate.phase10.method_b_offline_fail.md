# migrate.phase10.method_b_offline_fail

<!-- finding-meta
{"id": "migrate.phase10.method_b_offline_fail", "kind": "finding", "title": "Offline checks failed", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "phase10", "severities": ["error"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": "0.8.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.phase10.method_b_offline_fail/", "needs_review": false}
-->

After a conversion that ran under BIOS, one or more post-conversion checks failed on the converted system. The disk isn't bootable.

## Facts

- Tool: `lamboot-migrate`
- Category: `phase10`
- Severities it can have: error
- Statuses it can have: fail
- Emitted from: `tools/lamboot-migrate`
- Since: 0.8.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `Offline checks failed` | `<b_fail> post-conversion artifact check(s) failed on the mounted target; the disk is not bootable.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool counts failed artifact checks on the converted system. Any failure is an error.

## What to do

The tool's suggestion: `Inspect the warnings above, then roll back.`

```console
$ sudo lamboot-migrate rollback --backup-dir <OPT_BACKUP_DIR>
```

Also useful:

```console
$ sudo lamboot-migrate rollback
```

Read the warnings above the finding, then roll back:

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.

## Related findings

- [`migrate.phase10.method_b_offline_ok`](migrate.phase10.method_b_offline_ok.md)
- [`migrate.rollback.no_backup`](migrate.rollback.no_backup.md)
