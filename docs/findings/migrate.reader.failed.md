# migrate.reader.failed

<!-- finding-meta
{"id": "migrate.reader.failed", "kind": "finding", "title": "GRUB drift can't be checked on this system", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "preflight", "severities": ["warning", "info"], "statuses": ["skip"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.reader.failed/", "needs_review": false}
-->

lamboot-reader couldn't compare the command lines.

## Facts

- Tool: `lamboot-migrate`
- Category: `preflight`
- Severities it can have: warning, info
- Statuses it can have: skip
- Emitted from: `tools/lamboot-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | skip | `lamboot-reader couldn't compare the command lines` | `lamboot-reader compare-cmdline exited <rc>: <out>` |
| info | skip | `GRUB drift can't be checked on this system` | `Not readable on this system: grub.cfg loads its boot entries from /boot/loader/entries (blscfg), which lamboot-reader doesn't read.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

lamboot-reader compare-cmdline exited with a code other than 0 and 2. Warning and a skip. Where grub.cfg loads its entries with blscfg (Fedora, RHEL) and the reader can't know the answer, it is an info skip with context.reason blscfg-unread, since nothing is wrong with the system.

## What to do

Run lamboot-reader compare-cmdline yourself to see why.

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.
