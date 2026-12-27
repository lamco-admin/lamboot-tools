# pve.hookscript.unversioned

<!-- finding-meta
{"id": "pve.hookscript.unversioned", "kind": "finding", "title": "Hookscript found but version unreadable", "tool": "lamboot-pve-setup", "tools": ["lamboot-pve-setup"], "category": "pve_hookscript", "severities": ["warning"], "statuses": ["warn"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/pve.hookscript.unversioned/", "needs_review": false}
-->

The hookscript is there, but its header has no '# version: X.Y.Z' line, so its version can't be read.

## Facts

- Tool: `lamboot-pve-setup`
- Category: `pve_hookscript`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `pve/tools/lamboot-pve-setup`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `Hookscript found but version unreadable` | `Path: <path>. Header comment missing '# version: X.Y.Z' line.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`check` reads the version comment from the script's header. Without it the finding is a warning, and `setup` refuses the hookscript.

## What to do

The tool's suggestion: `Run: <value>; then check again.`

```console
$ lamboot-pve-setup doctor-hookscript
```

Install lamboot-hookscript.pl 0.8.5 or later; the finding's suggestion names the command.

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`pve.hookscript.ok`](pve.hookscript.ok.md)
- [`pve.hookscript.outdated`](pve.hookscript.outdated.md)
