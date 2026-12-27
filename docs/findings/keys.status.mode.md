# keys.status.mode

<!-- finding-meta
{"id": "keys.status.mode", "kind": "finding", "title": "Tool mode: <value>", "tool": "lamboot-signing-keys", "tools": ["lamboot-signing-keys"], "category": "signing_keys", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/keys.status.mode/", "needs_review": false}
-->

The tool's own mode for this run, user or release-eng, titled "Tool mode". It decides which subcommands are allowed and where `generate` writes by default. The firmware's mode is the separate `keys.status.setup_mode` finding.

## Facts

- Tool: `lamboot-signing-keys`
- Category: `signing_keys`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-signing-keys`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `Tool mode: <value>` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`status` reports --mode when given, else the mode its subcommand implies (release-eng for generate-hierarchy, sign-binary, rotate and sbat-bump, user otherwise). Info.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`keys.status.setup_mode`](keys.status.setup_mode.md)
- [`secure_boot.setup_mode`](secure_boot.setup_mode.md)
