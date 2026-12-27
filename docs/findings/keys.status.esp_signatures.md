# keys.status.esp_signatures

<!-- finding-meta
{"id": "keys.status.esp_signatures", "kind": "finding", "title": "ESP binaries: <n_signed> signed, <n_unsigned> unsigned", "tool": "lamboot-signing-keys", "tools": ["lamboot-signing-keys"], "category": "signing_keys", "severities": ["info"], "statuses": ["pass", "skip"], "remediation": "none", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/keys.status.esp_signatures/", "needs_review": false}
-->

How many binaries on the ESP carry a signature.

## Facts

- Tool: `lamboot-signing-keys`
- Category: `signing_keys`
- Severities it can have: info
- Statuses it can have: pass, skip
- Emitted from: `tools/lamboot-signing-keys`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `ESP binaries: <n_signed> signed, <n_unsigned> unsigned` |  |
| info | skip | `sbverify isn't installed, so the ESP binaries' signatures weren't read` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`status` runs sbverify --list on each EFI binary and counts those that show a signature. Info. Without sbverify it's a skip.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.
