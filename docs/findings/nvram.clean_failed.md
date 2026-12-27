# nvram.clean_failed

<!-- finding-meta
{"id": "nvram.clean_failed", "kind": "finding", "title": "<value>", "tool": "lamboot-nvram", "tools": ["lamboot-nvram"], "category": "nvram", "severities": ["error"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/nvram.clean_failed/", "needs_review": false}
-->

`lamboot-nvram clean --apply` couldn't make one of its changes: remove a boot entry, or drop the numbers in BootOrder that belong to no entry. The title names which one.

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
| error | fail | `<value>` |  |
| error | fail | `<value>` | `<value>` |
| error | fail | `<value>` | `no number in it belongs to an entry, and lamboot-nvram doesn't write an empty BootOrder` |
| error | fail | `BootOrder wasn't changed` | `<why>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool runs `efibootmgr` once for each entry and once for BootOrder. When a call fails, the finding carries the error text `efibootmgr` gave. The other changes still go ahead, and the run exits 2.

## What to do

The tool's suggestion: `Read the reason, fix it, and run the command again; the backup taken first is untouched.`

```console
$ sudo lamboot-nvram clean
```

Read the reason in the message and fix it, then list what is left:

Run it again with --apply. The backup taken before the first change is in the directory the run named.

## What the tool won't do for you

lamboot-nvram clean removes nothing without `--apply`, and it takes a backup before it does.

## Related findings

- [`nvram.backup_failed`](nvram.backup_failed.md)
- [`nvram.restore_failed`](nvram.restore_failed.md)
