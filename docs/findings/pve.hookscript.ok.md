# pve.hookscript.ok

<!-- finding-meta
{"id": "pve.hookscript.ok", "kind": "finding", "title": "Hookscript present and version OK", "tool": "lamboot-pve-setup", "tools": ["lamboot-pve-setup"], "category": "pve_hookscript", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/pve.hookscript.ok/", "needs_review": false}
-->

The hookscript is installed and at least the minimum version.

## Facts

- Tool: `lamboot-pve-setup`
- Category: `pve_hookscript`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `pve/tools/lamboot-pve-setup`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `Hookscript present and version OK` | `Path: <path>. Version: <version> (>= <HOOKSCRIPT_MIN_VERSION>).` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`check` read the version and compared it. Info.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`pve.hookscript.outdated`](pve.hookscript.outdated.md)
