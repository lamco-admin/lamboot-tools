# keys.wizard.enrolled

<!-- finding-meta
{"id": "keys.wizard.enrolled", "kind": "finding", "title": "The certificate is enrolled", "tool": "lamboot-signing-keys", "tools": ["lamboot-signing-keys"], "category": "signing_keys", "severities": ["info"], "statuses": ["pass"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/keys.wizard.enrolled/", "needs_review": false}
-->

The wizard found the certificate already enrolled.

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
| info | pass | `The certificate is enrolled` | `mokutil reports <value> in the MOK list. Nothing more to do.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The certificate's fingerprint is in `mokutil --list-enrolled`. Nothing is staged. Info.

## What to do

Nothing to do.

## What the tool won't do for you

lamboot-signing-keys never enrolls a key into firmware by itself; enrollment is a step you confirm at the next boot.

## Related findings

- [`keys.status.cert_enrolled`](keys.status.cert_enrolled.md)
