# lamboot.inspect_available

<!-- finding-meta
{"id": "lamboot.inspect_available", "kind": "finding", "title": "lamboot-inspect check skipped (offline)", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "lamboot", "severities": ["info"], "statuses": ["pass", "skip"], "remediation": "command", "risks": ["safe"], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/lamboot.inspect_available/", "needs_review": false}
-->

A reminder that lamboot-inspect is installed and can show LamBoot's last boot in detail.

## Facts

- Tool: `lamboot-diagnose`
- Category: `lamboot`
- Severities it can have: info
- Statuses it can have: pass, skip
- Emitted from: `tools/lamboot-diagnose`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | skip | `lamboot-inspect check skipped (offline)` | `it asks whether a tool is installed on the machine running this scan` |
| info | pass | `Run lamboot-inspect for LamBoot-specific deep diagnostic` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The scan checks whether lamboot-inspect is on PATH. Present is an info finding with the command to run. With --offline it's a skip.

## What to do

The tool's suggestion: `LamBoot-specific deep inspection.`

```console
$ sudo lamboot-inspect
```

Risk the tool assigns to the fix: safe.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Related findings

- [`inspect.no_trust_log`](inspect.no_trust_log.md)
