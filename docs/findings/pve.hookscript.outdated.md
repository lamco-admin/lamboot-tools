# pve.hookscript.outdated

<!-- finding-meta
{"id": "pve.hookscript.outdated", "kind": "finding", "title": "Hookscript version <version> is too old", "tool": "lamboot-pve-setup", "tools": ["lamboot-pve-setup"], "category": "pve_hookscript", "severities": ["critical"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/pve.hookscript.outdated/", "needs_review": false}
-->

The hookscript is older than the minimum this toolkit needs. Versions before 0.8.5 can block a VM start: before 0.8.4 the hookscript calls `qm set` while a VM is starting, and 0.8.4 fails the start when it can't write its state or log.

## Facts

- Tool: `lamboot-pve-setup`
- Category: `pve_hookscript`
- Severities it can have: critical
- Statuses it can have: fail
- Emitted from: `pve/tools/lamboot-pve-setup`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| critical | fail | `Hookscript version <version> is too old` | `Minimum required: <HOOKSCRIPT_MIN_VERSION> (fw_cfg file-reference pattern). An older hookscript can block a VM start: versions before 0.8.4 call 'qm set' during pre-start, and 0.8.4 fails the start when it can't write its state or log....` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`check` compares the script's version with the minimum. Older is critical.

## What to do

The tool's suggestion: `Run: <value>; then check again.`

```console
$ lamboot-pve-setup doctor-hookscript
```

Also useful:

```console
$ lamboot-pve-setup check
```

Install the latest LamBoot release:

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`pve.hookscript.missing`](pve.hookscript.missing.md)
- [`pve.hookscript.ok`](pve.hookscript.ok.md)
