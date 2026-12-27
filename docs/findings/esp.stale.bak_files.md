# esp.stale.bak_files

<!-- finding-meta
{"id": "esp.stale.bak_files", "kind": "finding", "title": "<baks> .bak file(s) on the ESP", "tool": "lamboot-esp", "tools": ["lamboot-esp"], "category": "esp_stale", "severities": ["warning"], "statuses": ["warn"], "remediation": "command", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/esp.stale.bak_files/", "needs_review": false}
-->

Files ending in .bak on the ESP. Package hooks and manual edits leave them. The tool counts them only when you ask, because a .bak file may be one you made on purpose.

## Facts

- Tool: `lamboot-esp`
- Category: `esp_stale`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `tools/lamboot-esp`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `<baks> .bak file(s) on the ESP` | `Counted because --include-bak was given.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

With --include-bak the tool searches the ESP for names ending in .bak. Any hit is a warning with the count.

## What to do

The tool's suggestion: `Preview removal.`

```console
$ sudo lamboot-esp clean --include-bak
```

Also useful:

```console
$ lamboot-esp clean --include-bak --apply
```

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`esp.stale.backup_files`](esp.stale.backup_files.md)
