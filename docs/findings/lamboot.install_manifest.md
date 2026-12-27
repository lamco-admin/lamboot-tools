# lamboot.install_manifest

<!-- finding-meta
{"id": "lamboot.install_manifest", "kind": "finding", "title": "LamBoot checks skipped", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "lamboot", "severities": ["info"], "statuses": ["pass", "skip"], "remediation": "none", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/lamboot.install_manifest/", "needs_review": false}
-->

Says whether LamBoot's install manifest is on the ESP. The manifest records the files LamBoot installed so that updates and removal know what is theirs.

## Facts

- Tool: `lamboot-diagnose`
- Category: `lamboot`
- Severities it can have: info
- Statuses it can have: pass, skip
- Emitted from: `tools/lamboot-diagnose`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | skip | `LamBoot checks skipped` | `can't read the ESP at <DIAG_ESP_MOUNT>, so LamBoot's files can't be found` |
| info | pass | `LamBoot install manifest present` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The scan looks for the file EFI/LamBoot/.install-manifest on the ESP. A hit is info. With an unreadable ESP the finding is a skip.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Related findings

- [`lamboot.version`](lamboot.version.md)
- [`esp.deploy.complete`](esp.deploy.complete.md)
