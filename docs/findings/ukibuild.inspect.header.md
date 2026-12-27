# ukibuild.inspect.header

<!-- finding-meta
{"id": "ukibuild.inspect.header", "kind": "finding", "title": "PE header: <arch_name>, <PE_NSEC> sections", "tool": "lamboot-uki-build", "tools": ["lamboot-uki-build"], "category": "uki", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/ukibuild.inspect.header/", "needs_review": false}
-->

The PE header of the file: its architecture and section count.

## Facts

- Tool: `lamboot-uki-build`
- Category: `uki`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-uki-build`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `PE header: <arch_name>, <PE_NSEC> sections` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`inspect` reads the PE header. Info.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`ukibuild.inspect.no_uki_sections`](ukibuild.inspect.no_uki_sections.md)
