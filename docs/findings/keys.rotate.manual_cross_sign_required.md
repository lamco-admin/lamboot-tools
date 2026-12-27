# keys.rotate.manual_cross_sign_required

<!-- finding-meta
{"id": "keys.rotate.manual_cross_sign_required", "kind": "finding", "title": "Cross-sign NOT performed; manual step required before distribution", "tool": "lamboot-signing-keys", "tools": ["lamboot-signing-keys"], "category": "signing_keys", "severities": ["warning"], "statuses": ["warn"], "remediation": "manual", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/keys.rotate.manual_cross_sign_required/", "needs_review": false}
-->

The tool couldn't cross-sign the new certificate, so it's self-signed. Cross-sign it with the parent before you distribute it.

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
| warning | warn | `Cross-sign NOT performed; manual step required before distribution` | `The new <type> cert is self-signed. Before distribution, cross-sign it with the parent <value> using: openssl x509 -req -CA <parent.crt> -CAkey <parent.key> -CAcreateserial -in <outdir>/<type>.new.csr -out <outdir>/<type>.new.crt -days...` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`rotate` couldn't use the parent key and certificate for a KEK or db rotation (you didn't give them, or the parent wasn't readable). Warning, with the openssl command to run.

## What to do

```console
$ lamboot-signing-keys rotate --help
```

## What the tool won't do for you

lamboot-signing-keys never enrolls a key into firmware by itself; enrollment is a step you confirm at the next boot.

## Related findings

- [`keys.rotate.complete`](keys.rotate.complete.md)
