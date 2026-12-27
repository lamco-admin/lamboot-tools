# esp.inventory.files

<!-- finding-meta
{"id": "esp.inventory.files", "kind": "finding", "title": "<n> file(s), <bytes> bytes", "tool": "lamboot-esp", "tools": ["lamboot-esp"], "category": "esp_inventory", "severities": ["info"], "statuses": ["pass"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/esp.inventory.files/", "needs_review": false}
-->

The list of every file on the ESP that `lamboot-esp list --files` printed, as a finding for scripts: the count, the total bytes and each path with its size.

## Facts

- Tool: `lamboot-esp`
- Category: `esp_inventory`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-esp`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `<n> file(s), <bytes> bytes` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool lists the regular files under the ESP mount point, sorted by path. The finding is always info and exists only with --json; the human form is the bare list, one file per line with its size in bytes.

## What to do

```console
$ lamboot-esp list --files
```

Nothing needs fixing. Print the list:

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`esp.inventory.totals`](esp.inventory.totals.md)
- [`esp.inventory.bootloaders`](esp.inventory.bootloaders.md)
