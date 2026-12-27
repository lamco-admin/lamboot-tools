# keys.inspect.private_key_size_warn

<!-- finding-meta
{"id": "keys.inspect.private_key_size_warn", "kind": "finding", "title": "RSA-4096 key — not safe for MOK-enrolled use", "tool": "lamboot-signing-keys", "tools": ["lamboot-signing-keys"], "category": "signing_keys", "severities": ["warning"], "statuses": ["warn"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/keys.inspect.private_key_size_warn/", "needs_review": false}
-->

An RSA-4096 private key. If it signs binaries loaded through shim, shim freezes (Debian bug 1013320).

## Facts

- Tool: `lamboot-signing-keys`
- Category: `signing_keys`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `tools/lamboot-signing-keys`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `RSA-4096 key — not safe for MOK-enrolled use` | `If this key signs binaries loaded via shim, shim will freeze (Debian #1013320).` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`inspect` reads the key size. 4096 is a warning.

## What to do

The tool's suggestion: `Use RSA-2048 for MOK-bound keys.`

```console
$ lamboot-signing-keys generate --type db --size 2048
```

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`keys.inspect.rsa4096_leaf_warn`](keys.inspect.rsa4096_leaf_warn.md)
- [`keys.rsa4096_refused`](keys.rsa4096_refused.md)
