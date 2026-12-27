# pve.hookscript.monitor_missing

<!-- finding-meta
{"id": "pve.hookscript.monitor_missing", "kind": "finding", "title": "The hookscript's monitor isn't installed at /usr/bin/lamboot-pve-monitor", "tool": "lamboot-pve-setup", "tools": ["lamboot-pve-setup"], "category": "pve_hookscript", "severities": ["warning"], "statuses": ["warn"], "remediation": "command", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/pve.hookscript.monitor_missing/", "needs_review": false}
-->

The hookscript records boot health at VM stop by running the monitor, and the monitor isn't installed where the hookscript looks.

## Facts

- Tool: `lamboot-pve-setup`
- Category: `pve_hookscript`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `pve/tools/lamboot-pve-setup`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `The hookscript's monitor isn't installed at /usr/bin/lamboot-pve-monitor` | `At VM stop the hookscript records boot health by running lamboot-pve-monitor from /usr/bin or /usr/local/bin. It is in neither, so that step is skipped (a note in hookscript.log).` |
| warning | warn | `The hookscript's monitor isn't installed at <want>` | `At VM stop the hookscript records boot health by running <want>. It is absent, so that step is skipped (a note in hookscript.log).` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

A hookscript that names `lamboot-pve-monitor` looks in `/usr/bin` and then `/usr/local/bin`. An older one names `/usr/local/bin/lamboot-monitor.py`. The check finds the name in the hookscript and tests for an executable file.

## What to do

The tool's suggestions, by case:

- `Install the toolkit's Proxmox package, which provides lamboot-pve-monitor.`
- `Link the installed monitor to the path the hookscript uses: ln -s <have> <want>.`

```console
$ apt install lamboot-toolkit-pve
```

Install the toolkit's Proxmox package, or link the installed monitor to the path the older hookscript uses:

## What the tool won't do for you

VM start and stop aren't affected: the hookscript logs a note and goes on.

## Related findings

- [`pve.hookscript.ok`](pve.hookscript.ok.md)
