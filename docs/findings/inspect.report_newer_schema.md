# inspect.report_newer_schema

<!-- finding-meta
{"id": "inspect.report_newer_schema", "kind": "finding", "title": "boot.json is a newer schema (newer LamBoot?)", "tool": "lamboot-inspect", "tools": ["lamboot-inspect"], "category": "inspect", "severities": ["info"], "statuses": ["info"], "remediation": "manual", "risks": [], "since": null, "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/inspect.report_newer_schema/", "needs_review": false}
-->

boot.json has a newer schema_version than this lamboot-inspect knows. It shows the known fields and ignores the rest.

## Facts

- Tool: `lamboot-inspect`
- Category: `inspect`
- Severities it can have: info
- Statuses it can have: info
- Emitted from: `tools/lamboot_inspect/artefacts.py`

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | info | `boot.json is a newer schema (newer LamBoot?)` | `schema_version <schema_version>; this lamboot-inspect reads up to <KNOWN_SCHEMA_VERSION>. Known fields are shown, new ones are ignored.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The reader compares schema_version with the highest it knows. Newer is info.

## What to do

Update lamboot-inspect (or the toolkit) to read the newer fields.

## What the tool won't do for you

lamboot-inspect only reads the boot artefacts. It never changes the system.

## Related findings

- [`lamboot.boot_report`](lamboot.boot_report.md)
