# keys.inspect.private_key

<!-- finding-meta
{"id": "keys.inspect.private_key", "kind": "finding", "title": "Private RSA key, <keysize> bit", "tool": "lamboot-signing-keys", "tools": ["lamboot-signing-keys"], "category": "signing_keys", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/keys.inspect.private_key/", "needs_review": false}
-->

A private RSA key and its size.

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
| info | pass | `Private RSA key, <keysize> bit` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`inspect` read a key file and reported its size. Info.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`keys.inspect.private_key_size_warn`](keys.inspect.private_key_size_warn.md)
- [`keys.inspect.encrypted_private_key`](keys.inspect.encrypted_private_key.md)
