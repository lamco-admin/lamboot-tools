# pve_migrate.confirmation.declined

<!-- finding-meta
{"id": "pve_migrate.confirmation.declined", "kind": "finding", "title": "VM <2>: <3> wasn't confirmed", "tool": "lamboot-pve-migrate", "tools": ["lamboot-pve-migrate"], "category": "<argument>", "severities": ["warning"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/pve_migrate.confirmation.declined/", "needs_review": false}
-->

`rollback` or `run` asked for a confirmation and didn't get it, so it didn't make that change.

## Facts

- Tool: `lamboot-pve-migrate`
- Category: `<argument>`
- Severities it can have: warning
- Statuses it can have: fail
- Emitted from: `pve/tools/lamboot-pve-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | fail | `VM <2>: <3> wasn't confirmed` | `<4>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The typed word wasn't given and no flag that answers this question was passed. `--yes` answers the rollback and the conversion. Nothing answers the power change of --manage-power but the typed word.

## What to do

```console
$ lamboot-pve-migrate rollback 100 --yes
```

Run the command again and type the word it asks for, or pass `--yes` where it answers:

## What the tool won't do for you

A refused confirmation is never taken as consent, and `--auto` and `--force` don't answer it.

## Related findings

- [`pve_migrate.run.stopped`](pve_migrate.run.stopped.md)
