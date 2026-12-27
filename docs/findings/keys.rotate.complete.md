# keys.rotate.complete

<!-- finding-meta
{"id": "keys.rotate.complete", "kind": "finding", "title": "Rotated <type> key → <outdir>", "tool": "lamboot-signing-keys", "tools": ["lamboot-signing-keys"], "category": "signing_keys", "severities": ["info"], "statuses": ["pass"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/keys.rotate.complete/", "needs_review": false}
-->

A key was rotated: a new key pair was written, and the old one is untouched.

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
| info | pass | `Rotated <type> key → <outdir>` | `Old: <old_subj> \| New: <new_subj> \| Cross-signed: <value>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`rotate` generated a new pair, cross-signed it with the parent when it could, and wrote it to the output directory. Info. The new certificate still has to be enrolled.

## What to do

The tool's suggestion: `Re-enroll the new cert.`

The fix is manual. The tool names no command for it.

## What the tool won't do for you

A PK rotation is never shipped without physical presence at the firmware. The tool doesn't enroll the new certificate.

## Related findings

- [`keys.rotate.manual_cross_sign_required`](keys.rotate.manual_cross_sign_required.md)
