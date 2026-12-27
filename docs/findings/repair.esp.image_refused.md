# repair.esp.image_refused

<!-- finding-meta
{"id": "repair.esp.image_refused", "kind": "finding", "title": "The filesystem repair was refused: no image of the ESP could be saved", "tool": "lamboot-repair", "tools": ["lamboot-repair"], "category": "repair_esp", "severities": ["error"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/repair.esp.image_refused/", "needs_review": false}
-->

The filesystem repair didn't run because no image of the ESP could be saved first.

## Facts

- Tool: `lamboot-repair`
- Category: `repair_esp`
- Severities it can have: error
- Statuses it can have: fail
- Emitted from: `tools/lamboot-repair`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `The filesystem repair was refused: no image of the ESP could be saved` | `<1>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The backup store needs free space for the partition's whole size, and the partition has to be readable.

## What to do

The tool's suggestion: `Give the backup store room, or name a larger one with --backup-dir.`

```console
$ sudo lamboot-repair --auto --yes
```

Also useful:

```console
$ sudo lamboot-repair --auto --yes --backup-dir DIR
```

Free space where the backups are kept, or name another directory, then run again:

## What the tool won't do for you

lamboot-repair runs only the steps within `--risk-limit` (moderate by default) and skips a riskier one. A step that carries a confirmation word takes `--yes` or the word typed (`--auto` too for the step that unmounts the ESP), and `--plan-only` changes nothing.

## Related findings

- [`repair.esp.fs_issues`](repair.esp.fs_issues.md)
