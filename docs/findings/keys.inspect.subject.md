# keys.inspect.subject

<!-- finding-meta
{"id": "keys.inspect.subject", "kind": "finding", "title": "Subject: <subject>", "tool": "lamboot-signing-keys", "tools": ["lamboot-signing-keys"], "category": "signing_keys", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/keys.inspect.subject/", "needs_review": false}
-->

The subject name of the certificate.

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
| info | pass | `Subject: <subject>` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`inspect` reads it with openssl x509. Info.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`keys.inspect.issuer`](keys.inspect.issuer.md)
