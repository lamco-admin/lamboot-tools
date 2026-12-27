# pve_migrate.preflight.guest

<!-- finding-meta
{"id": "pve_migrate.preflight.guest", "kind": "finding", "title": "VM <vmid>: <out>", "tool": "lamboot-pve-migrate", "tools": ["lamboot-pve-migrate"], "category": "preflight", "severities": ["error", "info"], "statuses": ["fail", "pass"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/pve_migrate.preflight.guest/", "needs_review": false}
-->

The result of the guest's own `lamboot-migrate preflight`, run through the agent.

## Facts

- Tool: `lamboot-pve-migrate`
- Category: `preflight`
- Severities it can have: error, info
- Statuses it can have: fail, pass
- Emitted from: `pve/tools/lamboot-pve-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `VM <vmid>: <out>` |  |
| info | pass | `VM <vmid>: <out>` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

Only for a running guest whose agent answers. The guest needs lamboot-tools 0.10.0 or later: none, or an older one, is a blocker that says so. The guest then runs `lamboot-migrate preflight --method C`, the method `run` converts with. The ESP disk it doesn't have yet isn't a blocker, and every other refusal is.

## What to do

Install or update lamboot-tools in the guest, or run `sudo lamboot-migrate preflight --method C` there and fix what it names.

## What the tool won't do for you

lamboot-pve-migrate acts only on the VM you name.

## Related findings

- [`pve_migrate.preflight.agent`](pve_migrate.preflight.agent.md)
