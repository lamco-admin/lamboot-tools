# esp.deploy.missing_src

<!-- finding-meta
{"id": "esp.deploy.missing_src", "kind": "finding", "title": "--src DIR is required", "tool": "lamboot-esp", "tools": ["lamboot-esp"], "category": "esp_deploy", "severities": ["critical"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/esp.deploy.missing_src/", "needs_review": false}
-->

`lamboot-esp deploy` needs --src, the LamBoot build directory to install from, and you didn't give it.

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
| critical | fail | `--src DIR is required` | `Pass --src pointing at a LamBoot dist/ tree (containing EFI/LamBoot/lambootx64{,-signed}.efi etc.).` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool checks that --src was passed. Without it, the finding is critical and nothing is written.

## What to do

The tool's suggestion: `Provide --src pointing at a dist/ tree.`

```console
$ lamboot-esp deploy --src dist --signed
```

## What the tool won't do for you

`lamboot-esp clean` removes nothing without `--apply`; it then asks for a confirmation that `--yes` answers, and it never removes a boot loader, UKI or BLS entry that something still uses.

## Related findings

- [`esp.deploy.bad_src`](esp.deploy.bad_src.md)
- [`esp.deploy.no_binary`](esp.deploy.no_binary.md)
