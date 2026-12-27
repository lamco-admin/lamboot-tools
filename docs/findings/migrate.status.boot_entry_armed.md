# migrate.status.boot_entry_armed

<!-- finding-meta
{"id": "migrate.status.boot_entry_armed", "kind": "finding", "title": "The automatic boot entry is waiting", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "status", "severities": ["warning", "<variable>"], "statuses": ["<variable>", "warn"], "remediation": "command", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.status.boot_entry_armed/", "needs_review": false}
-->

The one-shot that makes a BIOS conversion's UEFI boot entry is waiting, can't run, or failed.

## Facts

- Tool: `lamboot-migrate`
- Category: `status`
- Severities it can have: warning, <variable>
- Statuses it can have: <variable>, warn
- Emitted from: `tools/lamboot-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `The automatic boot entry failed` | `<value>` |
| <variable> | <variable> | `The automatic boot entry is waiting` | `A one-shot makes the UEFI boot entry at the next UEFI boot.<why>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

status reads the one-shot's state. Waiting is info; a missing program or a failed attempt is a warning.

## What to do

The tool's suggestion: `Make the entry.`

```console
$ sudo lamboot-migrate status
```

Waiting: Nothing to do. Failed: Make the entry with the command status prints, or cancel the one-shot with sudo lamboot-migrate boot-entry-armed --disarm.

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.
