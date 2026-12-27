# esp.deploy.binary_failed

<!-- finding-meta
{"id": "esp.deploy.binary_failed", "kind": "finding", "title": "Binary deploy failed", "tool": "lamboot-esp", "tools": ["lamboot-esp"], "category": "esp_deploy", "severities": ["critical"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/esp.deploy.binary_failed/", "needs_review": false}
-->

Copying LamBoot's main binary to the ESP failed.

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
| critical | fail | `Binary deploy failed` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool copies the binary through a temporary file and renames it into place. A failure at any step is critical.

## What to do

```console
$ lamboot-esp check
```

Check free space and the ESP's mount state, then run the deploy again.

## What the tool won't do for you

`lamboot-esp clean` removes nothing without `--apply`; it then asks for a confirmation that `--yes` answers, and it never removes a boot loader, UKI or BLS entry that something still uses.

## Related findings

- [`esp.filesystem.space`](esp.filesystem.space.md)
- [`esp.filesystem.mount_rw`](esp.filesystem.mount_rw.md)
