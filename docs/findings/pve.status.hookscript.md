# pve.status.hookscript

<!-- finding-meta
{"id": "pve.status.hookscript", "kind": "finding", "title": "Hookscript found at <value>, version unreadable", "tool": "lamboot-pve-setup", "tools": ["lamboot-pve-setup"], "category": "pve_status", "severities": ["warning", "info"], "statuses": ["pass", "warn"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/pve.status.hookscript/", "needs_review": false}
-->

The status of the LamBoot hookscript on this host: found with a good version, too old, unversioned or missing.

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
| warning | warn | `Hookscript found at <value>, version unreadable` |  |
| warning | warn | `Hookscript <version> is older than <HOOKSCRIPT_MIN_VERSION>` | `Versions before <HOOKSCRIPT_MIN_VERSION> can block a VM start.` |
| warning | warn | `Hookscript not found on any snippets storage` | `VMs set up by lamboot-pve-setup need lamboot-hookscript.pl in a storage with snippets content.` |
| info | pass | `Hookscript <version> at <value>` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`status` looks for `lamboot-hookscript.pl` on every storage with snippets content and reads its `# version:` line. It needs 0.8.5 or later.

## What to do

The tool's suggestions, by case:

- `Run: <value>.`
- `Copy lamboot-hookscript.pl to a snippets storage, for example with install -m 0755 lamboot-hookscript.pl /var/lib/vz/snippets/.`

Install the hookscript from the current LamBoot release.

## What the tool won't do for you

lamboot-pve-setup changes a VM only when you run `setup` or `teardown` for that VM.

## Related findings

- [`pve.hookscript.missing`](pve.hookscript.missing.md)
- [`pve.hookscript.outdated`](pve.hookscript.outdated.md)
