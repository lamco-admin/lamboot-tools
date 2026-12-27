# migrate.rollback.snapshots

<!-- finding-meta
{"id": "migrate.rollback.snapshots", "kind": "finding", "title": "Snapshots from the converted time may not boot", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "rollback", "severities": ["warning"], "statuses": ["warn"], "remediation": "command", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.rollback.snapshots/", "needs_review": false}
-->

Snapshots made while the system was converted name the ESP in their fstab or initrd, and the rollback removed it, so they may not boot from the boot menu.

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
| warning | warn | `Snapshots from the converted time may not boot` | `Their fstab, and any initrd built then, name the ESP the rollback removed, and snapshots are read-only: <what>.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The boot menu starts btrfs snapshots (openSUSE, grub-btrfs), and snapper lists snapshots made since the conversion, or can't be asked. Snapshots are read-only and none is changed. Warning.

## What to do

The tool's suggestion: `Use the system or an earlier snapshot; delete the later ones when you don't need them.`

```console
$ sudo cp -a /.snapshots/NUMBER/snapshot/PATH PATH
$ sudo snapper -c root delete FIRST-LAST
```

Nothing is needed for the system itself or for the snapshots from before the conversion. To get a file back from a later snapshot, copy it from /.snapshots:

Delete the later snapshots when you don't need them, with the command the warning prints:

Don't use `snapper rollback` to one of them: it brings back the fstab line for the removed ESP and the initrds of that time.

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.

## Related findings

- [`migrate.rollback.initrd_not_rebuilt`](migrate.rollback.initrd_not_rebuilt.md)
