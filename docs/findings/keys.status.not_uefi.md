# keys.status.not_uefi

<!-- finding-meta
{"id": "keys.status.not_uefi", "kind": "finding", "title": "System is in BIOS mode", "tool": "lamboot-signing-keys", "tools": ["lamboot-signing-keys"], "category": "signing_keys", "severities": ["info"], "statuses": ["skip"], "remediation": "none", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/keys.status.not_uefi/", "needs_review": false}
-->

The system is in BIOS mode, so there's no Secure Boot state to read.

## Facts

- Tool: `lamboot-signing-keys`
- Category: `signing_keys`
- Severities it can have: info
- Statuses it can have: skip
- Emitted from: `tools/lamboot-signing-keys`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | skip | `System is in BIOS mode` | `No Secure Boot state available.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`status` found no EFI variable directory. Info skip.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`boot_mode.uefi`](boot_mode.uefi.md)
