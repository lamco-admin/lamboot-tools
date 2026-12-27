# repair.esp.image_saved

<!-- finding-meta
{"id": "repair.esp.image_saved", "kind": "finding", "title": "Saved an image of the ESP before repairing its filesystem", "tool": "lamboot-repair", "tools": ["lamboot-repair"], "category": "repair_esp", "severities": ["info"], "statuses": ["pass"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/repair.esp.image_saved/", "needs_review": false}
-->

An image of the whole ESP partition was saved in the run's backup directory before fsck.fat -a ran.

## Facts

- Tool: `lamboot-repair`
- Category: `repair_esp`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-repair`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `Saved an image of the ESP before repairing its filesystem` | `<dir>/esp-image.img.gz holds <dev> as it was. To put it back: lamboot-repair rollback <LAMBOOT_BACKUP_REF> --restore-image` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The image is taken while the partition isn't mounted and is read back before the repair starts.

## What to do

```console
$ sudo lamboot-repair rollback --restore-image
```

To undo the filesystem repair later (this discards everything written to the ESP since):

## What the tool won't do for you

lamboot-repair runs only the steps within `--risk-limit` (moderate by default) and skips a riskier one. A step that carries a confirmation word takes `--yes` or the word typed (`--auto` too for the step that unmounts the ESP), and `--plan-only` changes nothing.

## Related findings

- [`repair.esp.fs_issues`](repair.esp.fs_issues.md)
