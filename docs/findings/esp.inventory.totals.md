# esp.inventory.totals

<!-- finding-meta
{"id": "esp.inventory.totals", "kind": "finding", "title": "ESP contents not readable as current user", "tool": "lamboot-esp", "tools": ["lamboot-esp"], "category": "esp_inventory", "severities": ["warning", "info"], "statuses": ["pass", "skip"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/esp.inventory.totals/", "needs_review": false}
-->

The total number and size of the files on the ESP.

## Facts

- Tool: `lamboot-esp`
- Category: `esp_inventory`
- Severities it can have: warning, info
- Statuses it can have: pass, skip
- Emitted from: `tools/lamboot-esp`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | skip | `ESP contents not readable as current user` | `Re-run with sudo to enumerate files (ESP usually mounts with umask=0077).` |
| info | pass | `<total_files> files, <total_mb> MB total` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool counts the files under the ESP. Info with the totals. If the count is zero for a normal user, it reports a warning skip: ESPs usually mount with umask 0077, so only root can list them.

## What to do

The tool's suggestion: `Re-run inventory as root.`

```console
$ sudo lamboot-esp inventory
```

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`esp.inventory.directory_sizes`](esp.inventory.directory_sizes.md)
