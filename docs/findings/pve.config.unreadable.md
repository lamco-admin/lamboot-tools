# pve.config.unreadable

<!-- finding-meta
{"id": "pve.config.unreadable", "kind": "finding", "title": "<value> can't be read as TOML", "tool": "lamboot-pve-setup", "tools": ["lamboot-pve-setup"], "category": "pve_config", "severities": ["error"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/pve.config.unreadable/", "needs_review": false}
-->

The fleet.toml can't be read as TOML.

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
| error | fail | `<value> can't be read as TOML` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The parser rejected the file, or it couldn't be opened.

## What to do

Find the syntax error with Python's parser, then run `--check` again.

## What the tool won't do for you

lamboot-pve-setup changes a VM only when you run `setup` or `teardown` for that VM.

## Related findings

- [`pve.config.violation`](pve.config.violation.md)
