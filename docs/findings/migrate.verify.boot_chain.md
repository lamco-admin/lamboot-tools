# migrate.verify.boot_chain

<!-- finding-meta
{"id": "migrate.verify.boot_chain", "kind": "finding", "title": "LamBoot's boot entry goes around shim", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "verify", "severities": ["warning", "info"], "statuses": ["pass", "warn"], "remediation": "command", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.verify.boot_chain/", "needs_review": false}
-->

Which chain LamBoot is installed with.

## Facts

- Tool: `lamboot-migrate`
- Category: `verify`
- Severities it can have: warning, info
- Statuses it can have: pass, warn
- Emitted from: `tools/lamboot-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `LamBoot's boot entry goes around shim` | `<text>.` |
| info/warning | pass/warn | `<text>` | `<text>.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

verify reads EFI/LamBoot on the ESP. Info.

## What to do

The tool's suggestion: `Make the entry that starts shim, and remove the direct one.`

Nothing to do; keep Secure Boot off with an unsigned LamBoot.

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.
