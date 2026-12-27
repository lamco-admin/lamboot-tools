# keys.inspect.rsa4096_leaf_warn

<!-- finding-meta
{"id": "keys.inspect.rsa4096_leaf_warn", "kind": "finding", "title": "RSA-4096 leaf cert — hazardous for MOK", "tool": "lamboot-signing-keys", "tools": ["lamboot-signing-keys"], "category": "signing_keys", "severities": ["warning"], "statuses": ["warn"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/keys.inspect.rsa4096_leaf_warn/", "needs_review": false}
-->

An RSA-4096 leaf certificate. If it's enrolled in MOK, shim may freeze when it verifies binaries signed by it.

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
| warning | warn | `RSA-4096 leaf cert — hazardous for MOK` | `If enrolled in MOK, shim may freeze when verifying binaries signed by this cert (Debian #1013320).` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`inspect` reads the key size of a certificate that isn't a CA. 4096 is a warning.

## What to do

The tool's suggestion: `Regenerate at RSA-2048.`

```console
$ lamboot-signing-keys generate --type db --size 2048
```

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`keys.inspect.private_key_size_warn`](keys.inspect.private_key_size_warn.md)
- [`keys.mok_enroll.rsa4096_refused`](keys.mok_enroll.rsa4096_refused.md)
