# keys.mok_delete.nothing_staged

<!-- finding-meta
{"id": "keys.mok_delete.nothing_staged", "kind": "finding", "title": "Nothing was staged for <OPT_INPUT>", "tool": "lamboot-signing-keys", "tools": ["lamboot-signing-keys"], "category": "signing_keys", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/keys.mok_delete.nothing_staged/", "needs_review": false}
-->

The certificate isn't in the MOK list, so no deletion is waiting.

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
| info | pass | `Nothing was staged for <OPT_INPUT>` | `It is neither in the MOK list nor waiting to be enrolled. There is nothing to confirm in MokManager.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`mok-delete` looks in mokutil's lists first. Info, exit 3.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

lamboot-signing-keys never enrolls a key into firmware by itself; enrollment is a step you confirm at the next boot.

## Related findings

- [`keys.mok_delete.staged`](keys.mok_delete.staged.md)
