# pve_migrate.rollback.snapshot

<!-- finding-meta
{"id": "pve_migrate.rollback.snapshot", "kind": "finding", "title": "VM <OPT_VMID> goes back to the snapshot <SNAP_NAME>, taken <taken>", "tool": "lamboot-pve-migrate", "tools": ["lamboot-pve-migrate"], "category": "rollback", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/pve_migrate.rollback.snapshot/", "needs_review": false}
-->

The snapshot `rollback` is about to go back to, and when it was taken. Everything written after that time is lost.

## Facts

- Tool: `lamboot-pve-migrate`
- Category: `rollback`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `pve/tools/lamboot-pve-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `VM <OPT_VMID> goes back to the snapshot <SNAP_NAME>, taken <taken>` | `Everything written after <taken> is lost.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

Named before the confirmation, and in a dry run. It's the snapshot recorded for the conversion, or the one `--name` says. With no record and more than one snapshot of a conversion, `rollback` stops and asks for `--name`.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

lamboot-pve-migrate acts only on the VM you name.

## Related findings

- [`pve_migrate.snapshot.exists`](pve_migrate.snapshot.exists.md)
