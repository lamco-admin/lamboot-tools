# keys.status.audit_mode

<!-- finding-meta
{"id": "keys.status.audit_mode", "kind": "finding", "title": "Audit Mode: <value>", "tool": "lamboot-signing-keys", "tools": ["lamboot-signing-keys"], "category": "signing_keys", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/keys.status.audit_mode/", "needs_review": false}
-->

Whether the firmware is in Audit Mode.

## Facts

- Tool: `lamboot-signing-keys`
- Category: `signing_keys`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-signing-keys`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `Audit Mode: <value>` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`status` reads the AuditMode variable. Info.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`keys.status.mode`](keys.status.mode.md)
