# nvram.duplicate

<!-- finding-meta
{"id": "nvram.duplicate", "kind": "instance", "title": "<value>", "tool": "lamboot-nvram", "tools": ["lamboot-nvram"], "category": "nvram", "severities": ["warning", "info"], "statuses": ["warn"], "remediation": "command", "risks": [], "since": "0.9.1", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/nvram.duplicate/", "needs_review": false, "family": "nvram.CATEGORY"}
-->

`nvram.duplicate` is one id of the family `nvram.CATEGORY`, where `CATEGORY` is the entry category. Here it's `duplicate`.

Two boot entries load the same file from the same partition with the same options. One of them is redundant.

## Facts

- Tool: `lamboot-nvram`
- Category: `nvram`
- Severities it can have: warning, info
- Statuses it can have: warn
- Emitted from: `tools/lamboot_nvram/cli.py`
- Since: 0.9.1

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning/info | warn | `<value>` | `<value>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool groups entries whose partition, loader and options are all the same. It keeps BootCurrent's, else the one first in BootOrder, and flags the rest, except BootNext's. Entries whose options can't be read aren't compared.

## What to do

The tool's suggestion: `Remove the stale entry (a backup is taken first, and 'lamboot-nvram restore' reverses it).`

```console
$ sudo lamboot-nvram clean --category <category> --apply
```

Also useful:

```console
$ lamboot-nvram inventory
$ lamboot-nvram clean
```

Review the plan; add --apply to remove entries. The tool takes a backup first, and `lamboot-nvram restore` reverses it.

## What the tool won't do for you

lamboot-nvram clean removes nothing without `--apply`, and it takes a backup before it does.

## Related findings

- [`nvram.CATEGORY`](nvram.CATEGORY.md)
- [`nvram.category_skipped`](nvram.category_skipped.md)
- [`nvram.restore`](nvram.restore.md)
