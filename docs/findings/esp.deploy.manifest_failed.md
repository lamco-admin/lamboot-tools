# esp.deploy.manifest_failed

<!-- finding-meta
{"id": "esp.deploy.manifest_failed", "kind": "finding", "title": "Failed to write install manifest", "tool": "lamboot-esp", "tools": ["lamboot-esp"], "category": "esp_deploy", "severities": ["warning"], "statuses": ["warn"], "remediation": "none", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/esp.deploy.manifest_failed/", "needs_review": false}
-->

The files were deployed but the install manifest wasn't written. A later removal then has no record of what to remove.

## Facts

- Tool: `lamboot-esp`
- Category: `esp_deploy`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `tools/lamboot-esp`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `Failed to write install manifest` | `Files were deployed but no .install-manifest was written; --remove won't have a clean record.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

After a successful copy the tool writes EFI/LamBoot/.install-manifest. If that write fails the finding is a warning.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

`lamboot-esp clean` removes nothing without `--apply`; it then asks for a confirmation that `--yes` answers, and it never removes a boot loader, UKI or BLS entry that something still uses.

## Related findings

- [`esp.deploy.complete`](esp.deploy.complete.md)
- [`lamboot.install_manifest`](lamboot.install_manifest.md)
