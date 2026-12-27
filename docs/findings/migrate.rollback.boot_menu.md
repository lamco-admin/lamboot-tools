# migrate.rollback.boot_menu

<!-- finding-meta
{"id": "migrate.rollback.boot_menu", "kind": "finding", "title": "The boot menu couldn't be made again", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "rollback", "severities": ["critical"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.rollback.boot_menu/", "needs_review": false}
-->

After a rollback the boot menu still names a kernel or initrd that isn't there, or lacks an installed one, and couldn't be made again.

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
| critical | fail | `The boot menu couldn't be made again` | `<why>.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The menu didn't fit the installed kernels, and grub-mkconfig, grub2-mkconfig or kernel-install failed, isn't there, or wrote a menu that doesn't fit either. The old menu stays. Critical; the rollback finishes and exits 2.

## What to do

The tool's suggestion: `Make the menu again before rebooting.`

```console
$ sudo grub-mkconfig -o /boot/grub/grub.cfg
```

Before you reboot, run the command the warning prints, in the rolled-back system. On Debian and Ubuntu:

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.

## Related findings

- [`migrate.rollback.initrd_not_rebuilt`](migrate.rollback.initrd_not_rebuilt.md)
