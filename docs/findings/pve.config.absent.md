# pve.config.absent

<!-- finding-meta
{"id": "pve.config.absent", "kind": "finding", "title": "No fleet.toml at <value>", "tool": "lamboot-pve-setup", "tools": ["lamboot-pve-setup"], "category": "pve_config", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/pve.config.absent/", "needs_review": false}
-->

There is no fleet.toml at the default path, so `--check` has nothing to check.

## Facts

- Tool: `lamboot-pve-setup`
- Category: `pve_config`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `pve/tools/lamboot-pve-setup`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `No fleet.toml at <value>` | `The file is optional; the defaults apply.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The file is optional; the tools use their defaults. `--check` exits 3 when it isn't there. A file named with `--config` that isn't there is an error instead.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

lamboot-pve-setup changes a VM only when you run `setup` or `teardown` for that VM.

## Related findings

- [`pve.config.valid`](pve.config.valid.md)
