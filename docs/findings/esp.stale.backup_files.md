# esp.stale.backup_files

<!-- finding-meta
{"id": "esp.stale.backup_files", "kind": "finding", "title": "<bak> LamBoot backup file(s) on ESP", "tool": "lamboot-esp", "tools": ["lamboot-esp"], "category": "esp_stale", "severities": ["warning"], "statuses": ["warn"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/esp.stale.backup_files/", "needs_review": false}
-->

Files ending in .lamboot-backup on the ESP. LamBoot's installer leaves one when it replaces a file, and nothing removes it later.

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
| warning | warn | `<bak> LamBoot backup file(s) on ESP` | `Consume space without boot relevance.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool searches the ESP (without crossing into other filesystems or following symlinks) for names ending in .lamboot-backup. Any hit is a warning with the count.

## What to do

The tool's suggestion: `Preview removal.`

```console
$ sudo lamboot-esp clean
```

Also useful:

```console
$ lamboot-esp clean --apply
```

Read the list, then apply it:

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`esp.stale.interrupted_tmp`](esp.stale.interrupted_tmp.md)
- [`esp.clean.preview`](esp.clean.preview.md)
- [`esp.filesystem.space`](esp.filesystem.space.md)
