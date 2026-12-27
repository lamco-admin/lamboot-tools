# boot.log_problem

<!-- finding-meta
{"id": "boot.log_problem", "kind": "finding", "title": "<value>: boot-log entry", "tool": "lamboot-inspect", "tools": ["lamboot-inspect"], "category": "boot", "severities": ["error", "warning"], "statuses": ["fail", "warn"], "remediation": "manual", "risks": [], "since": null, "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/boot.log_problem/", "needs_review": false}
-->

The boot log has an error or warning entry.

## Facts

- Tool: `lamboot-inspect`
- Category: `boot`
- Severities it can have: error, warning
- Statuses it can have: fail, warn
- Emitted from: `tools/lamboot_inspect/cli.py`

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error/warning | fail/warn | `<value>: boot-log entry` | `<value>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`lamboot-inspect boot-log` and `diagnose` read the human-readable boot log. An ERROR line gives an error finding and a WARN line a warning.

## What to do

```console
$ lamboot-inspect boot-log --errors-only
```

## What the tool won't do for you

lamboot-inspect only reads the boot artefacts. It never changes the system.

## Related findings

- [`boot.event_failed`](boot.event_failed.md)
