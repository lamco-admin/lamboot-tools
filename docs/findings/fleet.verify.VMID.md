# fleet.verify.VMID

<!-- finding-meta
{"id": "fleet.verify.VMID", "kind": "family", "title": "VM <vmid>: verify OK", "tool": "lamboot-pve-fleet", "tools": ["lamboot-pve-fleet"], "category": "fleet_verify", "severities": ["error", "info"], "statuses": ["fail", "pass"], "remediation": "manual", "risks": [], "since": "0.9.1", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/fleet.verify.VMID/", "needs_review": false, "pattern": "fleet.verify.<vmid>", "placeholder": "VMID", "instances": 0}
-->

This page covers a family of ids. In `fleet.verify.VMID`, `VMID` is the Proxmox VM id.

The result of verifying one VM: it passed or failed.

## Facts

- Tool: `lamboot-pve-fleet`
- Category: `fleet_verify`
- Severities it can have: error, info
- Statuses it can have: fail, pass
- Emitted from: `pve/tools/lamboot-pve-fleet`
- Since: 0.9.1

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `VM <vmid>: verify FAILED (rc=<rc>)` | `<value>` |
| info | pass | `VM <vmid>: verify OK` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`verify` runs the per-VM check for each VM and reports its exit code. A zero is info; anything else is an error.

## What to do

```console
$ lamboot-pve-fleet verify --all
```

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`fleet.status.integration`](fleet.status.integration.md)
