# pve.status.fleet_config

<!-- finding-meta
{"id": "pve.status.fleet_config", "kind": "finding", "title": "No fleet.toml at <value>", "tool": "lamboot-pve-setup", "tools": ["lamboot-pve-setup"], "category": "pve_status", "severities": ["warning", "info"], "statuses": ["pass", "warn"], "remediation": "command", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/pve.status.fleet_config/", "needs_review": false}
-->

Whether fleet.toml passes the schema rules.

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
| warning | warn | `fleet.toml at <value> breaks the schema rules` | `<value>` |
| info | pass | `No fleet.toml at <value>` | `The file is optional; the defaults apply.` |
| info | pass | `fleet.toml passes the schema 1 rules` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`status` runs the same rules as `--check`. A missing file is fine, since it's optional; a file that breaks a rule is a warning.

## What to do

The tool's suggestion: `See every violation.`

```console
$ lamboot-pve-setup --check --config <cfg>
```

Also useful:

```console
$ lamboot-pve-setup --check
```

See every violation:

## What the tool won't do for you

lamboot-pve-setup changes a VM only when you run `setup` or `teardown` for that VM.

## Related findings

- [`pve.config.violation`](pve.config.violation.md)
