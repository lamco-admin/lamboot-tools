# migrate.rollback.to_uki

<!-- finding-meta
{"id": "migrate.rollback.to_uki", "kind": "finding", "title": "What to-uki set up is removed", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "rollback", "severities": ["info"], "statuses": ["pass"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.rollback.to_uki/", "needs_review": false}
-->

`lamboot-migrate rollback` removed what a to-uki run set up.

## Facts

- Tool: `lamboot-migrate`
- Category: `rollback`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `What to-uki set up is removed` | `Removed <images> image(s) and <value> hook file(s). Kernel updates work as they did before to-uki.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

From the record in the to-uki backup it removes the kernel hook to-uki wrote, restores or removes the settings it saved, and removes the images of this machine that weren't there before. It refuses when nothing else would start the machine. The finding is info.

## What to do

Nothing is needed.

## What the tool won't do for you

It writes no firmware variable and changes no other boot entry.

## Related findings

- [`migrate.to_uki.installed`](migrate.to_uki.installed.md)
