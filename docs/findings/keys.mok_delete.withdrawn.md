# keys.mok_delete.withdrawn

<!-- finding-meta
{"id": "keys.mok_delete.withdrawn", "kind": "finding", "title": "The pending enrollment of <OPT_INPUT> was withdrawn", "tool": "lamboot-signing-keys", "tools": ["lamboot-signing-keys"], "category": "signing_keys", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/keys.mok_delete.withdrawn/", "needs_review": false}
-->

The certificate had only a pending enrollment, and that request is gone.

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
| info | pass | `The pending enrollment of <OPT_INPUT> was withdrawn` | `It wasn't enrolled yet, so there is nothing to confirm in MokManager.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`mokutil --delete` removes a certificate from the pending imports. Info.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

lamboot-signing-keys never enrolls a key into firmware by itself; enrollment is a step you confirm at the next boot.

## Related findings

- [`keys.mok_enroll.staged`](keys.mok_enroll.staged.md)
