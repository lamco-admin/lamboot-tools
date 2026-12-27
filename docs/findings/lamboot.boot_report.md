# lamboot.boot_report

<!-- finding-meta
{"id": "lamboot.boot_report", "kind": "finding", "title": "Boot report is not valid JSON", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "lamboot", "severities": ["warning", "info"], "statuses": ["pass", "warn"], "remediation": "manual", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/lamboot.boot_report/", "needs_review": false}
-->

Checks LamBoot's boot report (boot.json on the ESP), which lamboot-inspect and other tools read.

## Facts

- Tool: `lamboot-diagnose`
- Category: `lamboot`
- Severities it can have: warning, info
- Statuses it can have: pass, warn
- Emitted from: `tools/lamboot-diagnose`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `Boot report is not valid JSON` | `<report> doesn't parse (<err>). A tool that reads it strictly, such as lamboot-inspect, can't use it.` |
| warning | warn | `Boot report schema is newer than this tool knows` | `<report> is schema_version <schema>; this toolkit reads up to <BOOT_REPORT_KNOWN_SCHEMA>, so fields may be missed.` |
| info | pass | `Boot report present` | `Latest report at <report>. It has no schema_version, which is how a LamBoot before 0.17.0 writes it.` |
| info | pass | `Boot report present` | `Latest report at <report>.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The scan finds the latest report and parses it. A file that isn't valid JSON is a warning. A schema_version newer than the toolkit's known one is a warning, because fields may be missed. A report without a schema_version is info and means a LamBoot older than 0.17.0 wrote it.

## What to do

The tool's suggestions, by case:

- `Report it against LamBoot and read the file by hand.`
- `Update lamboot-tools.`

The fix is manual. The tool names no command for it.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Related findings

- [`inspect.report_recovered`](inspect.report_recovered.md)
- [`inspect.report_newer_schema`](inspect.report_newer_schema.md)
