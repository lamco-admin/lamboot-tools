# esp.mount.dry_run

<!-- finding-meta
{"id": "esp.mount.dry_run", "kind": "finding", "title": "Dry run: would mount <dev> at <mp>", "tool": "lamboot-esp", "tools": ["lamboot-esp"], "category": "esp_mount", "severities": ["info"], "statuses": ["pass"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/esp.mount.dry_run/", "needs_review": false}
-->

A dry run of `lamboot-esp mount`: it found the partition and printed the mount command it would run.

## Facts

- Tool: `lamboot-esp`
- Category: `esp_mount`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-esp`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `Dry run: would mount <dev> at <mp>` | `Nothing was mounted.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

With --dry-run the tool does every check and stops before the mount. The finding is info and nothing was mounted.

## What to do

```console
$ sudo lamboot-esp mount
```

Run it for real:

## What the tool won't do for you

`lamboot-esp clean` removes nothing without `--apply`; it then asks for a confirmation that `--yes` answers, and it never removes a boot loader, UKI or BLS entry that something still uses.

## Related findings

- [`esp.mount.done`](esp.mount.done.md)
