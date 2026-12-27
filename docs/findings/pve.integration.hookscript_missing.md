# pve.integration.hookscript_missing

<!-- finding-meta
{"id": "pve.integration.hookscript_missing", "kind": "finding", "title": "Hookscript not attached to VM <OPT_VMID>", "tool": "lamboot-pve-setup", "tools": ["lamboot-pve-setup"], "category": "pve_integration", "severities": ["warning"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/pve.integration.hookscript_missing/", "needs_review": false}
-->

The hookscript isn't attached to the VM.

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
| warning | fail | `Hookscript not attached to VM <OPT_VMID>` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`check` reads the VM's hookscript setting and looks for lamboot-hookscript. Absent is a warning.

## What to do

The tool's suggestion: `Run setup for this VM.`

```console
$ sudo lamboot-pve-setup setup <OPT_VMID>
```

Also useful:

```console
$ lamboot-pve-setup setup 100
```

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`pve.integration.hookscript_attached`](pve.integration.hookscript_attached.md)
- [`pve.integration.fw_cfg_missing`](pve.integration.fw_cfg_missing.md)
