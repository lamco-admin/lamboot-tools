# migrate.to_uki.hook

<!-- finding-meta
{"id": "migrate.to_uki.hook", "kind": "finding", "title": "Kernel updates will rebuild and install the image", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "to_uki", "severities": ["info"], "statuses": ["pass"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.to_uki.hook/", "needs_review": false}
-->

Kernel updates will rebuild and install the unified kernel image `lamboot-migrate to-uki` made.

## Facts

- Tool: `lamboot-migrate`
- Category: `to_uki`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `Kernel updates will rebuild and install the image` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

to-uki asks lamboot-uki-build install-hook what it would write. When it can work without a person, it saves the options of the run where the hook reads them and writes the hook, or leaves it when it's there already. The finding is info.

## What to do

Nothing is needed. The hook logs to /var/log/lamboot-uki-hook.log.

## What the tool won't do for you

It never replaces a hook that differs from the packaged one.

## Related findings

- [`migrate.to_uki.no_hook`](migrate.to_uki.no_hook.md)
- [`migrate.to_uki.installed`](migrate.to_uki.installed.md)
