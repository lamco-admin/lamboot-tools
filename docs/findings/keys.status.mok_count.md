# keys.status.mok_count

<!-- finding-meta
{"id": "keys.status.mok_count", "kind": "finding", "title": "MOK-enrolled certs: <mok_count>", "tool": "lamboot-signing-keys", "tools": ["lamboot-signing-keys"], "category": "signing_keys", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/keys.status.mok_count/", "needs_review": false}
-->

How many certificates are in the MOK list.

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
| info | pass | `MOK-enrolled certs: <mok_count>` | `<value>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`status` asks mokutil. Info. It appears only when mokutil is installed.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`keys.mok_list.count`](keys.mok_list.count.md)
