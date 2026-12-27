# nvram.restore

<!-- finding-meta
{"id": "nvram.restore", "kind": "finding", "title": "<value>", "tool": "lamboot-nvram", "tools": ["lamboot-nvram"], "category": "nvram", "severities": ["info"], "statuses": ["warn"], "remediation": "manual", "risks": [], "since": "0.9.1", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/nvram.restore/", "needs_review": false}
-->

`lamboot-nvram restore` put back the entries from a backup, or, with --apply missing, would have.

## Facts

- Tool: `lamboot-nvram`
- Category: `nvram`
- Severities it can have: info
- Statuses it can have: warn
- Emitted from: `tools/lamboot_nvram/cli.py`
- Since: 0.9.1

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | warn | `<value>` | `<loader_path> on partition <part_guid>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The restore plan lists the entries. The finding carries info severity and warn status. With --apply the tool restores them.

## What to do

```console
$ lamboot-nvram restore
$ sudo lamboot-nvram restore --apply
$ sudo lamboot-nvram restore --apply --backup-dir /var/backups/lamboot-nvram-2026-12-25T10-00-00-abc123
```

Preview first, then apply. Without --backup-dir it reads the newest backup that holds an NVRAM listing:

To read one exact backup directory, name it:

## What the tool won't do for you

lamboot-nvram clean removes nothing without `--apply`, and it takes a backup before it does.

## Related findings

- [`nvram.restore_skipped`](nvram.restore_skipped.md)
