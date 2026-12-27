# keys.status.secure_boot

<!-- finding-meta
{"id": "keys.status.secure_boot", "kind": "finding", "title": "Secure Boot: <state>", "tool": "lamboot-signing-keys", "tools": ["lamboot-signing-keys"], "category": "signing_keys", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/keys.status.secure_boot/", "needs_review": false}
-->

Whether Secure Boot is enabled.

## Facts

- Tool: `lamboot-signing-keys`
- Category: `signing_keys`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-signing-keys`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `Secure Boot: <state>` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`status` reads the SecureBoot variable. Info.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`secure_boot.enabled`](secure_boot.enabled.md)
