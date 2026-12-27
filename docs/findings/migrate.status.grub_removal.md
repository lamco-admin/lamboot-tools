# migrate.status.grub_removal

<!-- finding-meta
{"id": "migrate.status.grub_removal", "kind": "finding", "title": "GRUB removal state", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "remove-grub", "severities": ["info"], "statuses": ["pass", "skip"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.status.grub_removal/", "needs_review": false}
-->

The state of the GRUB removal, shown by `lamboot-migrate status` on a UEFI system.

## Facts

- Tool: `lamboot-migrate`
- Category: `remove-grub`
- Severities it can have: info
- Statuses it can have: pass, skip
- Emitted from: `tools/lamboot-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass/skip | `GRUB removal state` | `The state the GRUB-removal engine has on record.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

As root, `status` asks the GRUB-removal engine for its state and puts it in the context: `not_armed`, `armed`, `disarmed` (with the failed proof), `removed`, `rolled_back`, `interrupted` or `damaged`. A user who isn't root gets a skip, because the state directory is root-only.

## What to do

The tool's suggestion: `Run lamboot-migrate status as root.`

```console
$ sudo lamboot-migrate remove-grub status
```

## What the tool won't do for you

`status` only reads. It changes nothing on the system.

## Related findings

- [`migrate.remove_grub.status`](migrate.remove_grub.status.md)
- [`migrate.remove_grub.armed`](migrate.remove_grub.armed.md)
