# pve.hookscript.missing

<!-- finding-meta
{"id": "pve.hookscript.missing", "kind": "finding", "title": "lamboot-hookscript.pl not found on this host", "tool": "lamboot-pve-setup", "tools": ["lamboot-pve-setup"], "category": "pve_hookscript", "severities": ["critical"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/pve.hookscript.missing/", "needs_review": false}
-->

`doctor-hookscript` found no `lamboot-hookscript.pl` on this host.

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
| critical | fail | `lamboot-hookscript.pl not found on this host` | `Put lamboot-hookscript.pl <HOOKSCRIPT_MIN_VERSION> or later on a storage with snippets content.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

It looks in the usual places and on every storage with snippets content (`pvesm path <storage>:snippets/lamboot-hookscript.pl`). None has it.

## What to do

The tool's suggestion: `Run: <value>; then check again.`

```console
$ lamboot-pve-setup doctor-hookscript
```

Install the hookscript from the current LamBoot release into a snippets storage, then check again:

## What the tool won't do for you

The tool doesn't download anything.

## Related findings

- [`pve.hookscript.ok`](pve.hookscript.ok.md)
- [`pve.hookscript.outdated`](pve.hookscript.outdated.md)
- [`pve.status.hookscript`](pve.status.hookscript.md)
