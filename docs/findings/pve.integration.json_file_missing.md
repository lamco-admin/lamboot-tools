# pve.integration.json_file_missing

<!-- finding-meta
{"id": "pve.integration.json_file_missing", "kind": "finding", "title": "Per-VM JSON file missing: <want_file>", "tool": "lamboot-pve-setup", "tools": ["lamboot-pve-setup"], "category": "pve_integration", "severities": ["warning"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/pve.integration.json_file_missing/", "needs_review": false}
-->

The per-VM JSON file the VM's `-fw_cfg` segment points at doesn't exist, so QEMU won't start the guest.

## Facts

- Tool: `lamboot-pve-setup`
- Category: `pve_integration`
- Severities it can have: warning
- Statuses it can have: fail
- Emitted from: `pve/tools/lamboot-pve-setup`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | fail | `Per-VM JSON file missing: <want_file>` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`check` looks for `<state dir>/<vmid>.json`. The hookscript writes it at the VM's next start, and `setup` writes it at once.

## What to do

```console
$ lamboot-pve-setup setup 100
```

Write it again with `setup`, or start the VM so the hookscript refreshes it:

## What the tool won't do for you

The tool doesn't edit the file by hand.

## Related findings

- [`pve.integration.json_file`](pve.integration.json_file.md)
- [`pve.integration.fw_cfg_foreign`](pve.integration.fw_cfg_foreign.md)
