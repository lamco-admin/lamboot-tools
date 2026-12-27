# migrate.status.boot_entry

<!-- finding-meta
{"id": "migrate.status.boot_entry", "kind": "finding", "title": "UEFI boot entry missing", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "status", "severities": ["warning"], "statuses": ["warn"], "remediation": "command", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.status.boot_entry/", "needs_review": false}
-->

The UEFI boot entry a conversion run under BIOS couldn't make is still missing.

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
| warning | warn | `UEFI boot entry missing` | `The entry for <value> isn't in the firmware. <value>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

A BIOS-booted `to-uefi` can't write the firmware's boot entries, and records that in its backup directory. On a UEFI-booted system with a GPT disk, `status` reads that note and `efibootmgr -v`. When no entry starts the installed loader or LamBoot it warns, with the command that makes the entry. Otherwise there is no finding.

## What to do

The tool's suggestion: `Make the boot entry.`

```console
$ sudo lamboot-migrate to-uefi --stage nvram --backup-dir /var/backups/lamboot-migrate-2026-12-24T10-00-00-ab12cd
```

Run the command in the finding. For Method A and C it has this form, with your backup directory:

## What the tool won't do for you

`status` only reads. It changes nothing on the system.

## Related findings

- [`migrate.verify.efibootmgr`](migrate.verify.efibootmgr.md)
- [`migrate.status.boot_mode`](migrate.status.boot_mode.md)
