# keys.inspect.encrypted_private_key

<!-- finding-meta
{"id": "keys.inspect.encrypted_private_key", "kind": "finding", "title": "Encrypted private key", "tool": "lamboot-signing-keys", "tools": ["lamboot-signing-keys"], "category": "signing_keys", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/keys.inspect.encrypted_private_key/", "needs_review": false}
-->

The private key is encrypted, so its size and type can't be read without the passphrase.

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
| info | pass | `Encrypted private key` | `The key's size and type can't be read without its passphrase. Run again with --passphrase file:PATH, fd:N or env:VAR to read them.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`inspect` found an encrypted key. Info. Give the passphrase with --passphrase file:PATH, fd:N or env:VAR to read more.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`keys.inspect.private_key`](keys.inspect.private_key.md)
