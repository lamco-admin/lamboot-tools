# ukibuild.install.dry_run

<!-- finding-meta
{"id": "ukibuild.install.dry_run", "kind": "finding", "title": "DRY-RUN: UKI install planned", "tool": "lamboot-uki-build", "tools": ["lamboot-uki-build"], "category": "uki", "severities": ["info"], "statuses": ["pass"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/ukibuild.install.dry_run/", "needs_review": false}
-->

An install was planned and nothing was written.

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
| info | pass | `DRY-RUN: UKI install planned` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`--dry-run` ran every check that reads and stopped before the staging directory and the ESP.

## What to do

Run it again without --dry-run.

## What the tool won't do for you

lamboot-uki-build writes only the file you name and never changes the running system.
