# nvram.CATEGORY

<!-- finding-meta
{"id": "nvram.CATEGORY", "kind": "family", "title": "<value>", "tool": "lamboot-nvram", "tools": ["lamboot-nvram"], "category": "nvram", "severities": ["warning", "info"], "statuses": ["warn"], "remediation": "command", "risks": [], "since": "0.9.1", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/nvram.CATEGORY/", "needs_review": false, "pattern": "nvram.<category>", "placeholder": "CATEGORY", "instances": 4}
-->

This page covers a family of ids. In `nvram.CATEGORY`, `CATEGORY` is the entry category.

Values the code knows today: `duplicate`, `orphan-bootorder`, `dangling`, `dead-os`.

A boot entry that lamboot-nvram classifies as stale. Categories: duplicate (another entry has the same loader and disk), orphan-bootorder (BootOrder names an entry that doesn't exist), dangling (the entry's partition isn't present) and dead-os (the operating system it started is gone).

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

The tool classifies each Boot#### entry against the present partitions, the ESPs it can read and the other entries. A removable stale entry is a warning with a clean command. A stale entry that must stay (the vendor directory moved to another ESP) is info. dangling and dead-os depend on knowing the partitions and ESPs; when that's unavailable the tool reports nvram.category_skipped instead of guessing.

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

- [`nvram.category_skipped`](nvram.category_skipped.md)
- [`nvram.restore`](nvram.restore.md)
