# repair.rollback.nvram_unavailable

<!-- finding-meta
{"id": "repair.rollback.nvram_unavailable", "kind": "finding", "title": "The firmware's boot entries are left as they are", "tool": "lamboot-repair", "tools": ["lamboot-repair"], "category": "repair_rollback", "severities": ["warning"], "statuses": ["warn"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/repair.rollback.nvram_unavailable/", "needs_review": false}
-->

The repair run changed the firmware's boot entries, and the rollback couldn't read or change them, so it left them as they are and did everything else.

## Facts

- Tool: `lamboot-repair`
- Category: `repair_rollback`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `tools/lamboot-repair`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `The firmware's boot entries are left as they are` | `They can't be read or changed: <NV_SKIPPED>. The rest of the rollback runs.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The system was booted under BIOS, efivarfs isn't mounted, efibootmgr isn't installed, or `efibootmgr -v` failed. The message says which.

## What to do

The tool's suggestion: `Run the same rollback from a UEFI boot with efibootmgr installed.`

```console
$ sudo lamboot-repair rollback
```

Run the same rollback from a UEFI boot with efibootmgr installed; it undoes the firmware changes then:

## What the tool won't do for you

`rollback` doesn't write NVRAM it can't read first.

## Related findings

- [`repair.rollback.done`](repair.rollback.done.md)
- [`repair.rollback.nothing`](repair.rollback.nothing.md)
