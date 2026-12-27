# nvram.declined

<!-- finding-meta
{"id": "nvram.declined", "kind": "finding", "title": "Declined", "tool": "lamboot-nvram", "tools": ["lamboot-nvram"], "category": "nvram", "severities": ["error"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/nvram.declined/", "needs_review": false}
-->

Someone at a terminal was asked to confirm `clean --apply` or `restore --apply` and didn't, so the tool changed nothing.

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
| error | fail | `Declined` | `declined; nothing was changed` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

A terminal was on standard input, no `--yes` was passed (`--force` doesn't answer the prompt), and the word clean or restore wasn't typed, or input ended. The abort exit code is 5, which tells a script the run needs confirmation, not that it failed. With no terminal on standard input there is no prompt: `--apply` is the confirmation, as it was in 0.9.2, and this finding doesn't appear.

## What to do

The tool's suggestion: `declined; nothing was changed.`

```console
$ sudo lamboot-nvram clean --apply --yes
```

Run the command again and type the word, or answer it from the command line:

## What the tool won't do for you

lamboot-nvram clean removes nothing without `--apply`, and it takes a backup before it does.

## Related findings

- [`nvram.backup_failed`](nvram.backup_failed.md)
