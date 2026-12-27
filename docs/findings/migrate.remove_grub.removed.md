# migrate.remove_grub.removed

<!-- finding-meta
{"id": "migrate.remove_grub.removed", "kind": "finding", "title": "GRUB removed", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "remove-grub", "severities": ["info"], "statuses": ["pass", "skip"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.remove_grub.removed/", "needs_review": false}
-->

`lamboot-migrate to-lamboot --remove-grub=now` removed the running distribution's GRUB right away, after you typed the word it asks for.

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
| info | pass/skip | `GRUB removed` | `The state the GRUB-removal engine has on record.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The engine archived the GRUB files, the firmware entries and the package list first, removed the GRUB packages, then the entries and the ESP directory, and wrote a record. The finding is info, and its context is the engine's state: `removed`, the directory and the record.

## What to do

The tool's suggestion: `Run lamboot-migrate status as root.`

```console
$ sudo lamboot-migrate remove-grub rollback
```

To put GRUB back from the archive:

## What the tool won't do for you

The immediate form asks for the word `remove-grub` (or `remove-grub-without-boot-test` when this boot didn't go through LamBoot), and no flag answers it.

## Related findings

- [`migrate.remove_grub.armed`](migrate.remove_grub.armed.md)
- [`migrate.remove_grub.status`](migrate.remove_grub.status.md)
- [`migrate.remove_grub.partial`](migrate.remove_grub.partial.md)
