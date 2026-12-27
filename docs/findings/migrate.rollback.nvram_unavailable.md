# migrate.rollback.nvram_unavailable

<!-- finding-meta
{"id": "migrate.rollback.nvram_unavailable", "kind": "finding", "title": "The firmware's boot entries are left as they are", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "rollback", "severities": ["warning"], "statuses": ["warn"], "remediation": "command", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.rollback.nvram_unavailable/", "needs_review": false}
-->

The firmware's boot entries couldn't be read or changed, so the rollback left them as they are and did everything else.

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
| warning | warn | `The firmware's boot entries are left as they are` | `They can't be read or changed: <reason>. The rest of the rollback runs.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The system was booted under BIOS, efivarfs isn't mounted, efibootmgr isn't installed, or `efibootmgr -v` failed. The message says which.

## What to do

The tool's suggestion: `Remove the entries to-uefi made from a UEFI boot, if they matter.`

```console
$ efibootmgr
```

Nothing is needed for a BIOS boot: the entries do nothing there.

To remove them, boot under UEFI and run `efibootmgr --bootnum NNNN --delete-bootnum` for each entry the conversion made: `LamBoot` on the converted disk's ESP, or `LamBoot-migrated` from an earlier version.

## What the tool won't do for you

`rollback` doesn't write NVRAM it can't first save.

## Related findings

- [`migrate.rollback.refused`](migrate.rollback.refused.md)
