# backup.restore.entry_recreated

<!-- finding-meta
{"id": "backup.restore.entry_recreated", "kind": "finding", "title": "Recreated Boot<m> (<value>)", "tool": "lamboot-backup", "tools": ["lamboot-backup"], "category": "backup", "severities": ["warning", "info"], "statuses": ["pass", "warn"], "remediation": "none", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/backup.restore.entry_recreated/", "needs_review": false}
-->

The restore recreated a boot entry from the snapshot, with its original number and label.

## Facts

- Tool: `lamboot-backup`
- Category: `backup`
- Severities it can have: warning, info
- Statuses it can have: pass, warn
- Emitted from: `tools/lamboot-backup`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `Created Boot<m> (<value>) without options` | `<PL_LOADER> isn't a known boot loader, and a kernel can't boot without its command line, which this snapshot (0.9.2 or earlier) doesn't record. Add it with efibootmgr before you boot this entry.` |
| warning | warn | `Created Boot<m> (<title>) without options` | `<PL_LOADER> isn't a known boot loader, and a kernel can't boot without its command line, which this snapshot (0.9.2 or earlier) doesn't record.` |
| info | pass | `Recreated Boot<m> (<value>)` | `Partition <PL_PART> of <PL_DISK>, loader <PL_LOADER><SN_DATA> / 2 )) bytes)}.` |
| info | pass | `Created Boot<m> (<value>)` | `Partition <PL_PART> of <PL_DISK>, loader <PL_LOADER>. This snapshot (0.9.2 or earlier) records no options: if the entry had any, add them by hand.` |
| info | pass | `Recreated Boot<m> (<title>)` | `Loader <PL_LOADER>. It joins the boot order below.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

For each missing entry the tool ran efibootmgr (online) or added the entry to the variable store file (offline, with its number, label and loader path) from what the snapshot recorded. Info.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

lamboot-backup restore asks for confirmation before it writes, and `--dry-run` writes nothing.

## Related findings

- [`backup.restore.missing_entries`](backup.restore.missing_entries.md)
