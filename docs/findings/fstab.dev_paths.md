# fstab.dev_paths

<!-- finding-meta
{"id": "fstab.dev_paths", "kind": "finding", "title": "<dev_count> fstab entries use /dev/ paths", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "fstab", "severities": ["warning"], "statuses": ["warn"], "remediation": "command", "risks": ["moderate"], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/fstab.dev_paths/", "needs_review": false}
-->

Counts fstab entries that use raw /dev/ device names. They can point at a different disk after a hardware change.

## Facts

- Tool: `lamboot-diagnose`
- Category: `fstab`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `tools/lamboot-diagnose`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `<dev_count> fstab entries use /dev/ paths` | `Convert to UUID= for stability across partition changes.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The scan counts the lines of /etc/fstab whose first field starts with /dev/. Any count above zero is a warning.

## What to do

The tool's suggestion: `Rewrite /dev/ references to UUID= form.`

```console
$ sudo lamboot-repair --fix-fstab
```

Risk the tool assigns to the fix: moderate.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Related findings

- [`fstab.root_uuid_form`](fstab.root_uuid_form.md)
- [`fstab.esp_uuid_form`](fstab.esp_uuid_form.md)
