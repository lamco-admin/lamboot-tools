# keys.sbat_bump.complete

<!-- finding-meta
{"id": "keys.sbat_bump.complete", "kind": "finding", "title": "Raised <changed> SBAT generation(s) in <file>", "tool": "lamboot-signing-keys", "tools": ["lamboot-signing-keys"], "category": "signing_keys", "severities": ["info"], "statuses": ["pass"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/keys.sbat_bump.complete/", "needs_review": false}
-->

SBAT generations in a project file were raised and shim's revocation text was written.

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
| info | pass | `Raised <changed> SBAT generation(s) in <file>` | `<OPT_REASON>The revocation text for shim's SbatPolicy is <level_out>.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`sbat-bump` incremented the generation of each component (not the `sbat` header row), saved the file first, and wrote `sbat,1,DATE` plus one `COMPONENT,GENERATION` line each. Info.

## What to do

Give the revocation text to the shim configuration that applies it, and rebuild the binaries.

## What the tool won't do for you

lamboot-signing-keys never enrolls a key into firmware by itself; enrollment is a step you confirm at the next boot.

## Related findings

- [`keys.sign_binary.sbat_generation_lower`](keys.sign_binary.sbat_generation_lower.md)
