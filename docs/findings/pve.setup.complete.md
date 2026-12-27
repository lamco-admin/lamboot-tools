# pve.setup.complete

<!-- finding-meta
{"id": "pve.setup.complete", "kind": "finding", "title": "VM <OPT_VMID> set up with LamBoot integration", "tool": "lamboot-pve-setup", "tools": ["lamboot-pve-setup"], "category": "pve_setup", "severities": ["info"], "statuses": ["pass"], "remediation": "manual", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/pve.setup.complete/", "needs_review": false}
-->

`setup` finished: the VM now has the LamBoot integration, which takes effect on its next start.

## Facts

- Tool: `lamboot-pve-setup`
- Category: `pve_setup`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `pve/tools/lamboot-pve-setup`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `VM <OPT_VMID> set up with LamBoot integration` | `Fleet: <fleet_id>, role: <role>. Will activate on next VM start.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

After changing the VM's args and hookscript and writing the JSON file, the tool reports the fleet id and role. Info.

## What to do

```console
$ lamboot-pve-setup check
```

## What the tool won't do for you

lamboot-pve-setup changes a VM only when you run `setup` or `teardown` for that VM.

## Related findings

- [`pve.teardown.complete`](pve.teardown.complete.md)
- [`pve.setup.already_done`](pve.setup.already_done.md)
