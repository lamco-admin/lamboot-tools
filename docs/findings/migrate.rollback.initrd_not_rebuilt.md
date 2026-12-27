# migrate.rollback.initrd_not_rebuilt

<!-- finding-meta
{"id": "migrate.rollback.initrd_not_rebuilt", "kind": "finding", "title": "Some kernels won't boot after the rollback", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "rollback", "severities": ["critical"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.rollback.initrd_not_rebuilt/", "needs_review": false}
-->

A rollback removed the ESP, an installed kernel's initrd waits for it, and the initrd couldn't be rebuilt. That kernel stops in dracut's emergency shell.

## Facts

- Tool: `lamboot-migrate`
- Category: `rollback`
- Severities it can have: critical
- Statuses it can have: fail
- Emitted from: `tools/lamboot-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| critical | fail | `Some kernels won't boot after the rollback` | `The initrd of <wont> waits for a partition the rollback removed and couldn't be rebuilt. Kernels that will boot: <will>.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The initrd names a partition the rollback removed, and dracut failed, isn't there, or no installed kernel matches the image. Critical; the rollback finishes and exits 2.

## What to do

The tool's suggestion: `Rebuild the initrd before rebooting.`

```console
$ sudo dracut --force /boot/initrd-VERSION VERSION
```

Before you reboot, run the command the warning prints, in the rolled-back system:

After a reboot, start a kernel the warning says will boot and run it there.

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.

## Related findings

- [`migrate.rollback.boot_menu`](migrate.rollback.boot_menu.md)
