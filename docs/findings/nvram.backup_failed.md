# nvram.backup_failed

<!-- finding-meta
{"id": "nvram.backup_failed", "kind": "finding", "title": "No backup was made", "tool": "lamboot-nvram", "tools": ["lamboot-nvram"], "category": "nvram", "severities": ["error"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/nvram.backup_failed/", "needs_review": false}
-->

The backup that must come before any NVRAM change couldn't be made, so the tool changed nothing.

## Facts

- Tool: `lamboot-nvram`
- Category: `nvram`
- Severities it can have: error
- Statuses it can have: fail
- Emitted from: `tools/lamboot_nvram/cli.py`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `No backup was made` | `no backup was made, so nothing was changed: efibootmgr -v failed` |
| error | fail | `No backup was made` | `no backup was made, so nothing was changed: <exc>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

Before it removes or restores an entry, lamboot-nvram saves the variables to a backup directory. If that fails it stops with an error.

## What to do

The tool's suggestions, by case:

- `no backup was made, so nothing was changed: efibootmgr -v failed.`
- `no backup was made, so nothing was changed: <exc>.`

```console
$ sudo lamboot-nvram clean --apply --backup-dir /var/backups/lamboot-nvram-manual
```

Check free space and that the backup directory is writable, or name a new one (absolute, not yet used):

## What the tool won't do for you

lamboot-nvram clean removes nothing without `--apply`, and it takes a backup before it does.

## Related findings

- [`nvram.declined`](nvram.declined.md)
