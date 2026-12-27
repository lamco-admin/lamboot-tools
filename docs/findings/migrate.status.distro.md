# migrate.status.distro

<!-- finding-meta
{"id": "migrate.status.distro", "kind": "finding", "title": "Distribution: <distro> <distro_ver>", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "status", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.status.distro/", "needs_review": false}
-->

The distribution and version the status command read.

## Facts

- Tool: `lamboot-migrate`
- Category: `status`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-migrate`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `Distribution: <distro> <distro_ver>` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

status reads /etc/os-release. Always info.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.
