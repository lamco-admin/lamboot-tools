# keys.status.cert_enrolled

<!-- finding-meta
{"id": "keys.status.cert_enrolled", "kind": "finding", "title": "The certificate is enrolled in MOK", "tool": "lamboot-signing-keys", "tools": ["lamboot-signing-keys"], "category": "signing_keys", "severities": ["info"], "statuses": ["pass"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/keys.status.cert_enrolled/", "needs_review": false}
-->

The certificate is in the MOK list: its fingerprint is in what `mokutil --list-enrolled` prints.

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
| info | pass | `The certificate is enrolled in MOK` | `<value> is in the MOK list.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`status --cert` compares the certificate's SHA-1 and SHA-256 fingerprints with the enrolled list. Info. An exit status of `mokutil --test-key` is never used: mokutil 0.7.2 exits 0 whether or not the certificate is enrolled.

## What to do

Nothing to do.

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`keys.wizard.enrolled`](keys.wizard.enrolled.md)
