# keys.mok_enroll.rsa4096_refused

<!-- finding-meta
{"id": "keys.mok_enroll.rsa4096_refused", "kind": "finding", "title": "Refusing to enroll a <MOK_ALGO>-<MOK_BITS> cert in MOK", "tool": "lamboot-signing-keys", "tools": ["lamboot-signing-keys"], "category": "signing_keys", "severities": ["critical"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/keys.mok_enroll.rsa4096_refused/", "needs_review": false}
-->

The tool refused to stage an RSA-4096 certificate for MOK enrollment, because it freezes shim.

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
| critical | fail | `Refusing to enroll a <MOK_ALGO>-<MOK_BITS> cert in MOK` | `Shim's MOK database takes RSA-2048 (RSA-4096 freezes shim, Debian bug #1013320). Use --force-4096 if you're sure.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`mok-enroll` reads the certificate's algorithm and size. A non-RSA-2048 certificate is critical unless --force-4096 was given.

## What to do

The tool's suggestion: `Generate an RSA-2048 cert instead.`

```console
$ lamboot-signing-keys generate --type db --size 2048
```

Generate an RSA-2048 certificate instead:

## What the tool won't do for you

lamboot-signing-keys never enrolls a key into firmware by itself; enrollment is a step you confirm at the next boot.

## Related findings

- [`keys.rsa4096_refused`](keys.rsa4096_refused.md)
