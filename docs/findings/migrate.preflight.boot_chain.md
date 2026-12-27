# migrate.preflight.boot_chain

<!-- finding-meta
{"id": "migrate.preflight.boot_chain", "kind": "finding", "title": "LamBoot's boot chain: <MIGRATE_CHAIN>", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "preflight", "severities": ["warning", "info"], "statuses": ["pass", "warn"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.preflight.boot_chain/", "needs_review": false}
-->

How the conversion will install LamBoot: through shim with the signed binary, the signed binary alone, or the unsigned one.

## Facts

- Tool: `lamboot-migrate`
- Category: `preflight`
- Severities it can have: warning, info
- Statuses it can have: pass, warn
- Emitted from: `tools/lamboot-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info/warning | pass/warn | `LamBoot's boot chain: <MIGRATE_CHAIN>` | `<text>.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The signed files are found where lamboot-install looks; shim is the distribution's. Info for the shim chain, a warning when Secure Boot has to stay off after the firmware switch.

## What to do

Leave Secure Boot off unless the finding says shim can start LamBoot and its certificate is enrolled.

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.
