# keys.mok_list.count

<!-- finding-meta
{"id": "keys.mok_list.count", "kind": "finding", "title": "<count> MOK-enrolled cert(s)", "tool": "lamboot-signing-keys", "tools": ["lamboot-signing-keys"], "category": "signing_keys", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/keys.mok_list.count/", "needs_review": false}
-->

How many certificates are enrolled in the MOK list.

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
| info | pass | `<count> MOK-enrolled cert(s)` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`mok-list` counts what mokutil lists. Info.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`keys.mok_list.cert`](keys.mok_list.cert.md)
- [`secure_boot.mok_enrolled`](secure_boot.mok_enrolled.md)
