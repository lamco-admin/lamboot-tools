# boot.event_failed

<!-- finding-meta
{"id": "boot.event_failed", "kind": "finding", "title": "Failure event: <event>", "tool": "lamboot-inspect", "tools": ["lamboot-inspect"], "category": "boot", "severities": ["error"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": null, "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/boot.event_failed/", "needs_review": false}
-->

A failure event is in the trust log.

## Facts

- Tool: `lamboot-inspect`
- Category: `boot`
- Severities it can have: error
- Statuses it can have: fail
- Emitted from: `tools/lamboot_inspect/diagnose.py`

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `Failure event: <event>` | `<value>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The rule asks the event vocabulary (a list generated from LamBoot's core) to judge each event's name and note. A verdict of fail is an error, one per event.

## What to do

```console
$ lamboot-inspect trust-log --errors-only
```

## What the tool won't do for you

lamboot-inspect only reads the boot artefacts. It never changes the system.

## Related findings

- [`boot.event_degraded`](boot.event_degraded.md)
- [`trust.shim_rejected`](trust.shim_rejected.md)
