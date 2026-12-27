# migrate.remove_grub.status

<!-- finding-meta
{"id": "migrate.remove_grub.status", "kind": "finding", "title": "GRUB removal state", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "remove-grub", "severities": ["info"], "statuses": ["pass", "skip"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.remove_grub.status/", "needs_review": false}
-->

The state of the GRUB removal, printed by `lamboot-migrate remove-grub status --json`.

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

The engine reads its root-only state directory. The context holds `state` (`not_armed`, `armed`, `disarmed`, `removed`, `disabled`, `rolled_back`, `interrupted` or `damaged`), what is armed or was last done, and for a disarmed removal the proof that failed and why. A user who isn't root gets a skip, because the directory is root-only.

## What to do

The tool's suggestion: `Run lamboot-migrate status as root.`

```console
$ sudo lamboot-migrate remove-grub status --json
```

## What the tool won't do for you

This finding only reads. It changes nothing on the system.

## Related findings

- [`migrate.status.grub_removal`](migrate.status.grub_removal.md)
- [`migrate.remove_grub.armed`](migrate.remove_grub.armed.md)
