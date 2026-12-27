# repair.rollback.image_restored

<!-- finding-meta
{"id": "repair.rollback.image_restored", "kind": "finding", "title": "Restored the ESP partition from the image saved before the filesystem repair", "tool": "lamboot-repair", "tools": ["lamboot-repair"], "category": "repair_rollback", "severities": ["info"], "statuses": ["pass"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/repair.rollback.image_restored/", "needs_review": false}
-->

The ESP partition was overwritten with the image saved before the filesystem repair, and reads back as that image.

## Facts

- Tool: `lamboot-repair`
- Category: `repair_rollback`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-repair`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `Restored the ESP partition from the image saved before the filesystem repair` | `<IMAGE_DEV> reads back as the image. The files the ESP held before this rollback are in <LAMBOOT_BACKUP_REF>.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The partition has to be the one the image was saved from: the same size and PARTUUID.

## What to do

The ESP's files from just before this step are in the rollback's backup directory.

## What the tool won't do for you

lamboot-repair runs only the steps within `--risk-limit` (moderate by default) and skips a riskier one. A step that carries a confirmation word takes `--yes` or the word typed (`--auto` too for the step that unmounts the ESP), and `--plan-only` changes nothing.

## Related findings

- [`repair.esp.fs_issues`](repair.esp.fs_issues.md)
