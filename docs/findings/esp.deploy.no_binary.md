# esp.deploy.no_binary

<!-- finding-meta
{"id": "esp.deploy.no_binary", "kind": "finding", "title": "Source binary not found in dist tree", "tool": "lamboot-esp", "tools": ["lamboot-esp"], "category": "esp_deploy", "severities": ["critical"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/esp.deploy.no_binary/", "needs_review": false}
-->

The build directory doesn't hold the LamBoot binary the deploy needs. With --signed it expects the signed file.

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
| critical | fail | `Source binary not found in dist tree` | `Expected <OPT_DEPLOY_SRC>/EFI/LamBoot/<src_bin_name>. Build with --signed first if --signed was requested.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool looks for EFI/LamBoot/lambootx64.efi or its -signed variant under --src. Missing is critical, and nothing is written.

## What to do

Build LamBoot (and sign it, for --signed) before you deploy.

## What the tool won't do for you

`lamboot-esp clean` removes nothing without `--apply`; it then asks for a confirmation that `--yes` answers, and it never removes a boot loader, UKI or BLS entry that something still uses.

## Related findings

- [`esp.deploy.missing_src`](esp.deploy.missing_src.md)
- [`esp.deploy.bad_src`](esp.deploy.bad_src.md)
