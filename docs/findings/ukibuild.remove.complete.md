# ukibuild.remove.complete

<!-- finding-meta
{"id": "ukibuild.remove.complete", "kind": "finding", "title": "Removed <name>", "tool": "lamboot-uki-build", "tools": ["lamboot-uki-build"], "category": "uki", "severities": ["info"], "statuses": ["pass"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/ukibuild.remove.complete/", "needs_review": false}
-->

A kernel's image was removed from the ESP.

## Facts

- Tool: `lamboot-uki-build`
- Category: `uki`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-uki-build`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `Removed <name>` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`remove --kernel VERSION` saved the file and deleted it. Info.

## What to do

Nothing to do.

## What the tool won't do for you

lamboot-uki-build writes only the file you name and never changes the running system.
