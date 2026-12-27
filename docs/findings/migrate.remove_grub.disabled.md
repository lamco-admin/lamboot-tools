# migrate.remove_grub.disabled

<!-- finding-meta
{"id": "migrate.remove_grub.disabled", "kind": "finding", "title": "GRUB disabled", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "remove-grub", "severities": ["info"], "statuses": ["pass", "skip"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.remove_grub.disabled/", "needs_review": false}
-->

`lamboot-migrate to-lamboot --remove-grub=now` disabled the running distribution's GRUB: Its boot entries are gone and its files are in the backup, and its packages stay installed.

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
| info | pass/skip | `GRUB disabled` | `The state the GRUB-removal engine has on record.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The package manager's own simulation says whether GRUB's packages can go with shim kept. Where it says they can't, because removing them would remove or install another package, GRUB is disabled instead. The finding is info, and its context is the engine's state: `disabled`, the packages that stay and why, in the package manager's words.

## What to do

The tool's suggestion: `Run lamboot-migrate status as root.`

```console
$ sudo lamboot-migrate remove-grub rollback
```

To put GRUB back from the archive:

## What the tool won't do for you

Disabling changes no package. A later update of those packages can put GRUB's files back, and `status` says so.

## Related findings

- [`migrate.remove_grub.armed`](migrate.remove_grub.armed.md)
- [`migrate.status.grub_returned`](migrate.status.grub_returned.md)
- [`bootloader.grub.returned`](bootloader.grub.returned.md)
