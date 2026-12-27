# keys.mok_list.cert

<!-- finding-meta
{"id": "keys.mok_list.cert", "kind": "finding", "title": "MOK cert: <subj>", "tool": "lamboot-signing-keys", "tools": ["lamboot-signing-keys"], "category": "signing_keys", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/keys.mok_list.cert/", "needs_review": false}
-->

One certificate in the MOK list, by subject.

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
| info | pass | `MOK cert: <subj>` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`mok-list` prints one finding per certificate. Info.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`keys.mok_list.count`](keys.mok_list.count.md)
