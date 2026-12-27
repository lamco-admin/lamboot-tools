# keys.generate.complete

<!-- finding-meta
{"id": "keys.generate.complete", "kind": "finding", "title": "Generated <type> keypair at <prefix>", "tool": "lamboot-signing-keys", "tools": ["lamboot-signing-keys"], "category": "signing_keys", "severities": ["info"], "statuses": ["pass"], "remediation": "manual", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/keys.generate.complete/", "needs_review": false}
-->

A key pair was generated: a private key, a certificate and its DER form.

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
| info | pass | `Generated <type> keypair at <prefix>` | `Subject: <subj>. Files: <prefix>.{key,crt,der}` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`generate` ran openssl and wrote prefix.key, prefix.crt and prefix.der with the subject it names. Info.

## What to do

```console
$ lamboot-signing-keys inspect
```

## What the tool won't do for you

lamboot-signing-keys never enrolls a key into firmware by itself; enrollment is a step you confirm at the next boot.

## Related findings

- [`keys.hierarchy.complete`](keys.hierarchy.complete.md)
- [`keys.rsa4096_refused`](keys.rsa4096_refused.md)
