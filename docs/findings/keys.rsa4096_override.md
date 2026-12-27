# keys.rsa4096_override

<!-- finding-meta
{"id": "keys.rsa4096_override", "kind": "finding", "title": "RSA-4096 for db key (--force-4096)", "tool": "lamboot-signing-keys", "tools": ["lamboot-signing-keys"], "category": "signing_keys", "severities": ["warning"], "statuses": ["warn"], "remediation": "manual", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/keys.rsa4096_override/", "needs_review": false}
-->

You forced an RSA-4096 key with --force-4096. A shim-verified boot may hang with it.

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
| warning | warn | `RSA-4096 for db key (--force-4096)` | `This may cause shim-verified boot to hang. Test thoroughly before deploying.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`generate --force-4096` skips the refusal and warns. Warning.

## What to do

```console
$ lamboot-signing-keys generate --type db --size 2048
```

Test the key on a throwaway VM before you deploy it, or use 2048 bits:

## What the tool won't do for you

lamboot-signing-keys never enrolls a key into firmware by itself; enrollment is a step you confirm at the next boot.

## Related findings

- [`keys.rsa4096_refused`](keys.rsa4096_refused.md)
