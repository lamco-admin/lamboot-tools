# migrate.rollback.kdump_initrd

<!-- finding-meta
{"id": "migrate.rollback.kdump_initrd", "kind": "finding", "title": "The kdump initrd has to be rebuilt", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "rollback", "severities": ["warning"], "statuses": ["warn"], "remediation": "command", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.rollback.kdump_initrd/", "needs_review": false}
-->

The initrd of the crash kernel waits for a partition the rollback removed, so a crash dump wouldn't be written.

## Facts

- Tool: `lamboot-migrate`
- Category: `rollback`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `tools/lamboot-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `The kdump initrd has to be rebuilt` | `<waiting> waits for a partition the rollback removed.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

A kdump initrd in /boot or /var/lib/kdump names the partition. The boot isn't affected. Warning.

## What to do

The tool's suggestion: `Rebuild the kdump initrd after the next boot.`

```console
$ sudo kdumpctl rebuild
```

After the next boot, rebuild it with the command the warning prints. On Fedora and its relatives:

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.

## Related findings

- [`migrate.rollback.initrd_not_rebuilt`](migrate.rollback.initrd_not_rebuilt.md)
