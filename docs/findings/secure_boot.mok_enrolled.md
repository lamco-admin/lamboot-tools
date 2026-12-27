# secure_boot.mok_enrolled

<!-- finding-meta
{"id": "secure_boot.mok_enrolled", "kind": "finding", "title": "<mok_count> cert(s) enrolled in MOK", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "secure_boot", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/secure_boot.mok_enrolled/", "needs_review": false}
-->

Counts the certificates enrolled in the Machine Owner Key list that shim uses.

## Facts

- Tool: `lamboot-diagnose`
- Category: `secure_boot`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-diagnose`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `<mok_count> cert(s) enrolled in MOK` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The scan runs mokutil --list-enrolled and counts the keys. An empty list is reported as zero. The finding is always info and appears only when mokutil is installed.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Related findings

- [`keys.mok_list.count`](keys.mok_list.count.md)
- [`keys.status.mok_count`](keys.status.mok_count.md)
