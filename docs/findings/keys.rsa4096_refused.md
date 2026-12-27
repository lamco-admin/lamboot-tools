# keys.rsa4096_refused

<!-- finding-meta
{"id": "keys.rsa4096_refused", "kind": "finding", "title": "Refusing RSA-4096 for <type> key", "tool": "lamboot-signing-keys", "tools": ["lamboot-signing-keys"], "category": "signing_keys", "severities": ["critical"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/keys.rsa4096_refused/", "needs_review": false}
-->

The tool refused to make an RSA-4096 key. Shim freezes when it verifies RSA-4096 MOK certificates (Debian bug 1013320).

## Facts

- Tool: `lamboot-signing-keys`
- Category: `signing_keys`
- Severities it can have: critical
- Statuses it can have: fail
- Emitted from: `tools/lamboot-signing-keys`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| critical | fail | `Refusing RSA-4096 for <type> key` | `Debian bug #1013320 causes shim to freeze verifying RSA-4096 MOK certs. Use --force-4096 to override (dangerous).` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`generate` checks --size and --force-4096 for a db key. A 4096-bit db key without --force-4096 is critical and nothing is written. PK and KEK keys can be 4096 bits.

## What to do

The tool's suggestion: `Use RSA-2048 (default) instead.`

```console
$ lamboot-signing-keys generate --type <type> --size 2048
```

Also useful:

```console
$ lamboot-signing-keys generate --type db --size 2048
```

Use the default 2048-bit key:

## What the tool won't do for you

lamboot-signing-keys never enrolls a key into firmware by itself; enrollment is a step you confirm at the next boot.

## Related findings

- [`keys.rsa4096_override`](keys.rsa4096_override.md)
- [`keys.mok_enroll.rsa4096_refused`](keys.mok_enroll.rsa4096_refused.md)
