# esp.deploy.complete

<!-- finding-meta
{"id": "esp.deploy.complete", "kind": "finding", "title": "Deployed <installed_paths> file(s) to <ESP_MOUNT>/EFI/LamBoot/", "tool": "lamboot-esp", "tools": ["lamboot-esp"], "category": "esp_deploy", "severities": ["info"], "statuses": ["pass"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/esp.deploy.complete/", "needs_review": false}
-->

The deploy finished and reports how many files it put on the ESP.

## Facts

- Tool: `lamboot-esp`
- Category: `esp_deploy`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-esp`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `Deployed <installed_paths> file(s) to <ESP_MOUNT>/EFI/LamBoot/` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

After the copies and the manifest write succeed the finding is info. It suggests creating the NVRAM boot entry as the next step.

## What to do

The tool's suggestion: `Add NVRAM Boot entry pointing at \\EFI\\LamBoot\\<value>.`

```console
$ sudo lamboot-repair --offline DISK --nvram VARS --auto
```

Also useful:

```console
$ lamboot-repair --plan-only
```

The deploy doesn't create the firmware boot entry. Use the repair tool's plan to see the step:

## What the tool won't do for you

`lamboot-esp clean` removes nothing without `--apply`; it then asks for a confirmation that `--yes` answers, and it never removes a boot loader, UKI or BLS entry that something still uses.

## Related findings

- [`esp.deploy.manifest_failed`](esp.deploy.manifest_failed.md)
- [`repair.nvram.lamboot_entry`](repair.nvram.lamboot_entry.md)
