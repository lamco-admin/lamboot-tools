# nvram.dead-os

<!-- finding-meta
{"id": "nvram.dead-os", "kind": "instance", "title": "<value>", "tool": "lamboot-nvram", "tools": ["lamboot-nvram"], "category": "nvram", "severities": ["warning", "info"], "statuses": ["warn"], "remediation": "command", "risks": [], "since": "0.9.1", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/nvram.dead-os/", "needs_review": false, "family": "nvram.CATEGORY"}
-->

`nvram.dead-os` is one id of the family `nvram.CATEGORY`, where `CATEGORY` is the entry category. Here it's `dead-os`.

A boot entry's loader file is gone from its partition, and the operating system's vendor directory is gone from every ESP the tool read. The system the entry started has been removed.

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

For an entry whose partition is present and is an ESP the tool read, it checks the loader file. If the file is missing and the vendor directory (`\\EFI\\<vendor>\\`) is absent from every ESP, the entry is dead-os and removable. If the vendor directory exists on another ESP (the system moved), the entry is reported as info and left alone. When the partition isn't an ESP it could read, the tool says the category wasn't evaluated and doesn't guess.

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
