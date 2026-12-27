# pve_migrate.prep.done

<!-- finding-meta
{"id": "pve_migrate.prep.done", "kind": "finding", "title": "VM <OPT_VMID> prepared for Method C migration", "tool": "lamboot-pve-migrate", "tools": ["lamboot-pve-migrate"], "category": "prep", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.9.1", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/pve_migrate.prep.done/", "needs_review": false}
-->

The VM was prepared. Method B: power it on to boot the live ISO, then run the guest-side lamboot-migrate. Method C: the ESP disk was added and the firmware is unchanged; run lamboot-migrate inside the guest with --esp-disk, shut it down, then finalize-uefi.

## Facts

- Tool: `lamboot-pve-migrate`
- Category: `prep`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `pve/tools/lamboot-pve-migrate`
- Since: 0.9.1

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `VM <OPT_VMID> prepared for Method C migration` | `The ESP disk is <slot>.<next>` |
| info | pass | `VM <OPT_VMID> prepared for Method B migration` | `The live ISO is on <iso_slot>. <steps>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`prep-uefi` finished its changes (a snapshot first, unless --no-snapshot). Info.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

lamboot-pve-migrate acts only on the VM you name.

## Related findings

- [`pve_migrate.finalize.done`](pve_migrate.finalize.done.md)
- [`pve_migrate.snapshot.exists`](pve_migrate.snapshot.exists.md)
