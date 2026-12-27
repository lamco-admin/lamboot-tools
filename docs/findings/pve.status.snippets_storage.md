# pve.status.snippets_storage

<!-- finding-meta
{"id": "pve.status.snippets_storage", "kind": "finding", "title": "Snippets storage: <value>", "tool": "lamboot-pve-setup", "tools": ["lamboot-pve-setup"], "category": "pve_status", "severities": ["warning", "info"], "statuses": ["pass", "warn"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/pve.status.snippets_storage/", "needs_review": false}
-->

Whether any storage holds snippets content, where a hookscript has to live.

## Facts

- Tool: `lamboot-pve-setup`
- Category: `pve_status`
- Severities it can have: warning, info
- Statuses it can have: pass, warn
- Emitted from: `pve/tools/lamboot-pve-setup`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `No storage has snippets content` | `A hookscript has to live on one.` |
| info | pass | `Snippets storage: <value>` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`status` asks `pvesm status --content snippets`. None listed is a warning.

## What to do

The tool's suggestion: `Add snippets to a storage's content list, for example with pvesm set local --content vztmpl,iso,snippets,backup.`

Add `snippets` to a storage's content list.

## What the tool won't do for you

lamboot-pve-setup changes a VM only when you run `setup` or `teardown` for that VM.

## Related findings

- [`pve.status.hookscript`](pve.status.hookscript.md)
