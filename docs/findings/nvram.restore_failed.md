# nvram.restore_failed

<!-- finding-meta
{"id": "nvram.restore_failed", "kind": "finding", "title": "<value>", "tool": "lamboot-nvram", "tools": ["lamboot-nvram"], "category": "nvram", "severities": ["error", "warning"], "statuses": ["fail", "warn"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/nvram.restore_failed/", "needs_review": false}
-->

`lamboot-nvram restore --apply` couldn't make one of its changes: create a boot entry again, or set BootOrder. The title names which one.

## Facts

- Tool: `lamboot-nvram`
- Category: `nvram`
- Severities it can have: error, warning
- Statuses it can have: fail, warn
- Emitted from: `tools/lamboot_nvram/cli.py`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `<value>` | `<value>` |
| error | fail | `BootOrder wasn't changed` | `<why>` |
| warning | warn | `Boot<num> <label> was created without options` | `<loader_path> isn't a known boot loader, and a kernel can't boot without its command line, which this backup doesn't record exactly. Add it with efibootmgr before you boot this entry.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

An entry fails when the partition it names isn't present on this system, or when `efibootmgr` refuses to create it. BootOrder is set once, after the entries. The finding carries the reason, the other entries are still restored, and the run exits 2.

## What to do

The tool's suggestions, by case:

- `Read the reason, fix it, and run the command again; the backup taken first is untouched.`
- `Add the entry's command line with efibootmgr.`

```console
$ sudo lamboot-nvram restore --apply --backup-dir DIR
```

If the message says a partition isn't present, attach the disk that holds it. Otherwise fix the reason `efibootmgr` gave. Then run the restore again with the same backup directory:

The run saves the state it found before it changes anything, in a directory of its own.

## What the tool won't do for you

lamboot-nvram clean removes nothing without `--apply`, and it takes a backup before it does.

## Related findings

- [`nvram.clean_failed`](nvram.clean_failed.md)
- [`nvram.restore`](nvram.restore.md)
