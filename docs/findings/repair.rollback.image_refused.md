# repair.rollback.image_refused

<!-- finding-meta
{"id": "repair.rollback.image_refused", "kind": "finding", "title": "The ESP image was not restored", "tool": "lamboot-repair", "tools": ["lamboot-repair"], "category": "repair_rollback", "severities": ["error"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/repair.rollback.image_refused/", "needs_review": false}
-->

The ESP image wasn't restored and nothing was changed.

## Facts

- Tool: `lamboot-repair`
- Category: `repair_rollback`
- Severities it can have: error
- Statuses it can have: fail
- Emitted from: `tools/lamboot-repair`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `The ESP image was not restored` | `<1>; nothing was changed.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The run has to hold an image that verifies, the partition has to have the same size and PARTUUID, and it has to be possible to unmount it.

## What to do

```console
$ sudo lamboot-repair rollback --restore-image --dry-run
```

Read the message for the reason, then preview again:

## What the tool won't do for you

lamboot-repair runs only the steps within `--risk-limit` (moderate by default) and skips a riskier one. A step that carries a confirmation word takes `--yes` or the word typed (`--auto` too for the step that unmounts the ESP), and `--plan-only` changes nothing.

## Related findings

- [`repair.esp.fs_issues`](repair.esp.fs_issues.md)
