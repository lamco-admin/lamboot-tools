# keys.exists.refused

<!-- finding-meta
{"id": "keys.exists.refused", "kind": "finding", "title": "Refusing to overwrite existing key files", "tool": "lamboot-signing-keys", "tools": ["lamboot-signing-keys"], "category": "signing_keys", "severities": ["error"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/keys.exists.refused/", "needs_review": false}
-->

The command would overwrite existing key files and refused. A lost PK or KEK can't sign its successors.

## Facts

- Tool: `lamboot-signing-keys`
- Category: `signing_keys`
- Severities it can have: error
- Statuses it can have: fail
- Emitted from: `tools/lamboot-signing-keys`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `Refusing to overwrite existing key files` | `These already exist: <list>. A lost PK or KEK can't sign its successors.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

Before it writes, `generate` checks PREFIX.key, PREFIX.crt and PREFIX.der, and `generate-hierarchy` checks the nine files of PK, KEK and db. Any hit is an error that lists them, and nothing is written. Exit 4.

## What to do

The tool's suggestion: `Choose another --output-dir or --output, or move the old files away; --force renames them aside first.`

```console
$ lamboot-signing-keys generate --type db --output /root/keys/db2
```

Choose another output location or move the old files away:

## What the tool won't do for you

`--force` doesn't overwrite them either: it moves each existing file aside under a timestamped name first, so no key is lost.

## Related findings

- [`keys.generate.complete`](keys.generate.complete.md)
