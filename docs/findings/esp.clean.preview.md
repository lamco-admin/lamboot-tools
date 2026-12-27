# esp.clean.preview

<!-- finding-meta
{"id": "esp.clean.preview", "kind": "finding", "title": "<count> stale file(s) would be removed", "tool": "lamboot-esp", "tools": ["lamboot-esp"], "category": "esp_clean", "severities": ["info"], "statuses": ["pass"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/esp.clean.preview/", "needs_review": false}
-->

A dry run of the cleanup: this many stale files would be removed.

## Facts

- Tool: `lamboot-esp`
- Category: `esp_clean`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-esp`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `<count> stale file(s) would be removed` | `Pass --apply to remove them. They are listed in context.files; <STALE_PROTECTED> boot-critical match(es) were left out.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

Without --apply, clean lists the stale files it found and removes nothing. It leaves out any file under a protected path (boot loaders, UKIs, BLS entries and EFI/BOOT) and counts those as boot-critical matches. Always info.

## What to do

The tool's suggestion: `Apply the cleanup.`

```console
$ sudo lamboot-esp clean --apply
```

## What the tool won't do for you

`lamboot-esp clean` removes nothing without `--apply` and a confirmation (`--yes`, or the word `remove` typed). It never removes boot loaders, UKIs, BLS entries or the files under EFI/BOOT.

## Related findings

- [`esp.clean.applied`](esp.clean.applied.md)
- [`esp.clean.dry_run`](esp.clean.dry_run.md)
- [`esp.filesystem.space`](esp.filesystem.space.md)
