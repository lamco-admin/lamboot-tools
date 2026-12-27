# esp.stale.interrupted_tmp

<!-- finding-meta
{"id": "esp.stale.interrupted_tmp", "kind": "finding", "title": "<tmp> interrupted-install temp file(s)", "tool": "lamboot-esp", "tools": ["lamboot-esp"], "category": "esp_stale", "severities": ["warning"], "statuses": ["warn"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/esp.stale.interrupted_tmp/", "needs_review": false}
-->

Temporary files from a write that didn't finish: names containing .lamboot-tmp. or .lamboot-esp-deploy.

## Facts

- Tool: `lamboot-esp`
- Category: `esp_stale`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `tools/lamboot-esp`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `<tmp> interrupted-install temp file(s)` | `Remnants of atomic writes that failed mid-operation.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool searches the ESP for those name patterns. Any hit is a warning with the count.

## What to do

The tool's suggestion: `Preview removal.`

```console
$ sudo lamboot-esp clean
```

Also useful:

```console
$ lamboot-esp clean --apply
```

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`esp.stale.backup_files`](esp.stale.backup_files.md)
- [`esp.deploy.complete`](esp.deploy.complete.md)
