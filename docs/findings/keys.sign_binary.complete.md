# keys.sign_binary.complete

<!-- finding-meta
{"id": "keys.sign_binary.complete", "kind": "finding", "title": "Binary signed → <output> (SBAT: <sbat_action>)", "tool": "lamboot-signing-keys", "tools": ["lamboot-signing-keys"], "category": "signing_keys", "severities": ["info"], "statuses": ["pass"], "remediation": "manual", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/keys.sign_binary.complete/", "needs_review": false}
-->

A binary was signed with your key and certificate.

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
| info | pass | `Binary signed → <output> (SBAT: <sbat_action>)` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`sign-binary` ran sbsign and handled the SBAT section as the finding says. Info.

## What to do

```console
$ lamboot-signing-keys status
```

## What the tool won't do for you

lamboot-signing-keys never enrolls a key into firmware by itself; enrollment is a step you confirm at the next boot.

## Related findings

- [`ukibuild.sign.complete`](ukibuild.sign.complete.md)
