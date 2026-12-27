# keys.hierarchy.complete

<!-- finding-meta
{"id": "keys.hierarchy.complete", "kind": "finding", "title": "Generated full PK/KEK/db hierarchy in <outdir>", "tool": "lamboot-signing-keys", "tools": ["lamboot-signing-keys"], "category": "signing_keys", "severities": ["info"], "statuses": ["pass"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/keys.hierarchy.complete/", "needs_review": false}
-->

A full PK, KEK and db hierarchy was generated.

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
| info | pass | `Generated full PK/KEK/db hierarchy in <outdir>` | `Store PK.key and KEK.key offline (USB + safe). Keep db.key on signing host (0600).` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`generate-hierarchy` wrote the three key pairs in the output directory. Info. Keep PK.key and KEK.key offline; keep db.key on the signing host.

## What to do

The tool's suggestion: `Make an encrypted copy of the key directory for offline storage.`

```console
$ lamboot-signing-keys backup --keys-dir <outdir> --output keys.tar.gpg
```

Also useful:

```console
$ lamboot-signing-keys backup --keys-dir ./keys-gen --output keys.tar.gpg
```

Make an encrypted copy of the key directory for offline storage:

## What the tool won't do for you

lamboot-signing-keys never enrolls a key into firmware by itself; enrollment is a step you confirm at the next boot.

## Related findings

- [`keys.generate.complete`](keys.generate.complete.md)
- [`keys.rotate.complete`](keys.rotate.complete.md)
