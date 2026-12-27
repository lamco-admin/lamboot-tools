# migrate.preflight.partuuid

<!-- finding-meta
{"id": "migrate.preflight.partuuid", "kind": "finding", "title": "PARTUUID names will be rewritten", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "preflight", "severities": ["info"], "statuses": ["pass"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.preflight.partuuid/", "needs_review": false}
-->

Files of the system name a partition by its MBR PARTUUID, which the GPT replaces, and the conversion will rewrite them.

## Facts

- Tool: `lamboot-migrate`
- Category: `preflight`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `PARTUUID names will be rewritten` | `The partitions of <OPT_DISK> get new PARTUUIDs. These files are rewritten, after a copy of each is saved: <why>.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The partitions' PARTUUIDs are searched for in `/etc`, `/boot` and `/usr/lib/kernel/cmdline`. `fstab` and `crypttab` get `UUID=` where the filesystem has one; every other place gets the new PARTUUID.

## What to do

Nothing to fix. A copy of each file is kept in the backup, and `rollback` puts the old names back.

## What the tool won't do for you

It leaves copies such as `*.bak` alone.

## Related findings

- [`migrate.preflight.partuuid_blocked`](migrate.preflight.partuuid_blocked.md)
