# pve_migrate.preflight.agent

<!-- finding-meta
{"id": "pve_migrate.preflight.agent", "kind": "finding", "title": "The guest agent isn't enabled on VM <vmid>", "tool": "lamboot-pve-migrate", "tools": ["lamboot-pve-migrate"], "category": "preflight", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/pve_migrate.preflight.agent/", "needs_review": false}
-->

Whether the guest agent can be used for the conversion.

## Facts

- Tool: `lamboot-pve-migrate`
- Category: `preflight`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `pve/tools/lamboot-pve-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `The guest agent isn't enabled on VM <vmid>` | `run would stop at the guest conversion and print the command to run by hand.` |
| info | pass | `VM <vmid> is stopped, so its guest agent can't answer` |  |
| info | pass | `The guest agent of VM <vmid> doesn't answer` |  |
| info | pass | `The guest agent of VM <vmid> answers` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The agent has to be enabled in the configuration and answer a ping, which needs the VM running. Without it `run` stops at the guest conversion and prints the command to run by hand.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

lamboot-pve-migrate acts only on the VM you name.

## Related findings

- [`pve_migrate.preflight.guest`](pve_migrate.preflight.guest.md)
