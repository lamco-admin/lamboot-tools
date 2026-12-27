# keys.mok_enroll.nothing_staged

<!-- finding-meta
{"id": "keys.mok_enroll.nothing_staged", "kind": "finding", "title": "Nothing was staged for <1>", "tool": "lamboot-signing-keys", "tools": ["lamboot-signing-keys"], "category": "signing_keys", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/keys.mok_enroll.nothing_staged/", "needs_review": false}
-->

mokutil had nothing to stage: the certificate is enrolled already, or it is trusted through the firmware's db. MokManager won't ask anything.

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
| info | pass | `Nothing was staged for <1>` | `mokutil left it alone: <value>. There is nothing to confirm in MokManager.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`mok-enroll` and the wizard look in mokutil's lists after the import, because mokutil skips such a certificate and still exits 0. Info, exit 3.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

lamboot-signing-keys never enrolls a key into firmware by itself; enrollment is a step you confirm at the next boot.

## Related findings

- [`keys.mok_enroll.staged`](keys.mok_enroll.staged.md)
