# keys.export.complete

<!-- finding-meta
{"id": "keys.export.complete", "kind": "finding", "title": "Exported <made> to <out>", "tool": "lamboot-signing-keys", "tools": ["lamboot-signing-keys"], "category": "signing_keys", "severities": ["info"], "statuses": ["pass"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/keys.export.complete/", "needs_review": false}
-->

The public side of a key set was written for a firmware setup screen.

## Facts

- Tool: `lamboot-signing-keys`
- Category: `signing_keys`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-signing-keys`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `Exported <made> to <out>` | `Public material only. SHA256SUMS lists every file; certificate fingerprints are in the finding's context.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`export` wrote the certificates in the formats asked for, a `SHA256SUMS` manifest, and checked that no private key text is in the directory. Info.

## What to do

Verify the manifest on the medium:

Run sha256sum -c SHA256SUMS in the directory.

## What the tool won't do for you

It never writes a private key and never writes a firmware variable.

## Related findings

- [`keys.hierarchy.complete`](keys.hierarchy.complete.md)
