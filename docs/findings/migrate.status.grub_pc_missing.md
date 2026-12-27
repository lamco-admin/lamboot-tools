# migrate.status.grub_pc_missing

<!-- finding-meta
{"id": "migrate.status.grub_pc_missing", "kind": "finding", "title": "grub-pc isn't installed", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "status", "severities": ["warning"], "statuses": ["warn"], "remediation": "command", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.status.grub_pc_missing/", "needs_review": false}
-->

A rolled-back Debian system still has no grub-pc.

## Facts

- Tool: `lamboot-migrate`
- Category: `status`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `tools/lamboot-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `grub-pc isn't installed` | `grub-pc isn't installed, <why>.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

A to-uefi backup records that grub-pc was installed (or was rolled back without recording it), and dpkg says it isn't now. Warning.

## What to do

The tool's suggestion: `Install grub-pc.`

```console
$ sudo apt-get install grub-pc
```

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`migrate.rollback.grub_pc_not_restored`](migrate.rollback.grub_pc_not_restored.md)
