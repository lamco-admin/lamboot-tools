# migrate.remove_grub.nothing_to_do

<!-- finding-meta
{"id": "migrate.remove_grub.nothing_to_do", "kind": "finding", "title": "No GRUB removal was armed", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "remove-grub", "severities": ["warning"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.remove_grub.nothing_to_do/", "needs_review": false}
-->

The GRUB removal was not armed because there was nothing to arm: either a removal is already armed, or the ESP has no GRUB directory that belongs to the running distribution.

## Facts

- Tool: `lamboot-migrate`
- Category: `remove-grub`
- Severities it can have: warning
- Statuses it can have: fail
- Emitted from: `tools/lamboot-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | fail | `No GRUB removal was armed` | `<msg>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The engine returns exit code 3 and says which. The command passes the code through, as a warning, and GRUB stays as it was. A second `--remove-grub` on an armed system is refused before anything is installed, with when it was armed. In the other case LamBoot is installed first.

## What to do

```console
$ sudo lamboot-migrate remove-grub status
$ sudo lamboot-migrate remove-grub --disarm
```

If it is already armed, look at it, and cancel it if you don't want it:

## What the tool won't do for you

Nothing is removed or changed by this finding.

## Related findings

- [`migrate.remove_grub.armed`](migrate.remove_grub.armed.md)
- [`migrate.remove_grub.refused`](migrate.remove_grub.refused.md)
