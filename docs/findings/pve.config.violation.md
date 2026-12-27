# pve.config.violation

<!-- finding-meta
{"id": "pve.config.violation", "kind": "finding", "title": "<value>", "tool": "lamboot-pve-setup", "tools": ["lamboot-pve-setup"], "category": "pve_config", "severities": ["error"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/pve.config.violation/", "needs_review": false}
-->

One rule of the fleet.toml schema is broken. The finding names the rule.

## Facts

- Tool: `lamboot-pve-setup`
- Category: `pve_config`
- Severities it can have: error
- Statuses it can have: fail
- Emitted from: `pve/tools/lamboot-pve-setup`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `<value>` | `Rule: <rule> of the fleet.toml checks.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`--check` lists every violation, not just the first: a missing or wrong `schema_version`, a missing or malformed `[fleet].id`, a `[roles]` key that isn't a VMID, a `[tags]` role name that can't be a Proxmox tag, a webhook that isn't HTTPS, a poll interval under 60, a crash threshold outside 1 to 255, or a `config_dir` that doesn't exist or isn't closed to group and others.

## What to do

```console
$ lamboot-pve-setup --check
```

Fix each rule named, then check again:

## What the tool won't do for you

The tool never edits the file.

## Related findings

- [`pve.config.valid`](pve.config.valid.md)
- [`pve.status.fleet_config`](pve.status.fleet_config.md)
