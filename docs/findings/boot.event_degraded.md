# boot.event_degraded

<!-- finding-meta
{"id": "boot.event_degraded", "kind": "finding", "title": "Degraded: <event>", "tool": "lamboot-inspect", "tools": ["lamboot-inspect"], "category": "boot", "severities": ["warning"], "statuses": ["warn"], "remediation": "manual", "risks": [], "since": null, "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/boot.event_degraded/", "needs_review": false}
-->

A degraded event is in the trust log: something worked but with reduced assurance.

## Facts

- Tool: `lamboot-inspect`
- Category: `boot`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `tools/lamboot_inspect/diagnose.py`

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `Degraded: <event>` | `<value>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The rule asks the event vocabulary to judge each event. A verdict of warn is a warning, one per event.

## What to do

```console
$ lamboot-inspect trust-log
```

## What the tool won't do for you

lamboot-inspect only reads the boot artefacts. It never changes the system.

## Related findings

- [`boot.event_failed`](boot.event_failed.md)
- [`trust.sb_off`](trust.sb_off.md)
