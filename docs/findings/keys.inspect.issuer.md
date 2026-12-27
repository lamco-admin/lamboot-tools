# keys.inspect.issuer

<!-- finding-meta
{"id": "keys.inspect.issuer", "kind": "finding", "title": "Issuer: <issuer>", "tool": "lamboot-signing-keys", "tools": ["lamboot-signing-keys"], "category": "signing_keys", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/keys.inspect.issuer/", "needs_review": false}
-->

The issuer of the certificate.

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
| info | pass | `Issuer: <issuer>` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`inspect` reads it with openssl x509. Info.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`keys.inspect.subject`](keys.inspect.subject.md)
