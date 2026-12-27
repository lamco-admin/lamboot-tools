# migrate.remove_grub.prerequisite

<!-- finding-meta
{"id": "migrate.remove_grub.prerequisite", "kind": "finding", "title": "The GRUB removal needs something this system lacks", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "remove-grub", "severities": ["error"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.remove_grub.prerequisite/", "needs_review": false}
-->

The GRUB removal needs something this system lacks: root, or a program the engine runs (`efibootmgr`, `lamboot-inspect`, `findmnt`, `lsblk`, `timeout`, `sha256sum`, or the package tool of the distribution).

## Facts

- Tool: `lamboot-migrate`
- Category: `remove-grub`
- Severities it can have: error
- Statuses it can have: fail
- Emitted from: `tools/lamboot-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `The GRUB removal needs something this system lacks` | `<msg>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The engine returns exit code 7 and names what is missing. LamBoot is installed and GRUB stays.

## What to do

```console
$ sudo lamboot-migrate to-lamboot --remove-grub
```

Install what the message names, and run as root, then arm again:

## What the tool won't do for you

Nothing is armed and nothing is removed.

## Related findings

- [`migrate.remove_grub.refused`](migrate.remove_grub.refused.md)
- [`migrate.remove_grub.unsupported_init`](migrate.remove_grub.unsupported_init.md)
