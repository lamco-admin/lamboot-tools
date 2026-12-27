# esp.deploy.bad_src

<!-- finding-meta
{"id": "esp.deploy.bad_src", "kind": "finding", "title": "--src DIR not found: <OPT_DEPLOY_SRC>", "tool": "lamboot-esp", "tools": ["lamboot-esp"], "category": "esp_deploy", "severities": ["critical"], "statuses": ["fail"], "remediation": "none", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/esp.deploy.bad_src/", "needs_review": false}
-->

The directory you gave with --src doesn't exist.

## Facts

- Tool: `lamboot-esp`
- Category: `esp_deploy`
- Severities it can have: critical
- Statuses it can have: fail
- Emitted from: `tools/lamboot-esp`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| critical | fail | `--src DIR not found: <OPT_DEPLOY_SRC>` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool tests that --src is a directory. If not, the finding is critical and nothing is written.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

`lamboot-esp clean` removes nothing without `--apply`; it then asks for a confirmation that `--yes` answers, and it never removes a boot loader, UKI or BLS entry that something still uses.

## Related findings

- [`esp.deploy.missing_src`](esp.deploy.missing_src.md)
- [`esp.deploy.no_binary`](esp.deploy.no_binary.md)
