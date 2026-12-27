# esp.partition.size

<!-- finding-meta
{"id": "esp.partition.size", "kind": "finding", "title": "<msg>", "tool": "lamboot-esp", "tools": ["lamboot-esp"], "category": "esp_partition", "severities": ["warning", "info"], "statuses": ["pass", "warn"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/esp.partition.size/", "needs_review": false}
-->

Reports the ESP's size. Under 100 MB is small enough that two kernels or two bootloaders can fill it.

## Facts

- Tool: `lamboot-esp`
- Category: `esp_partition`
- Severities it can have: warning, info
- Statuses it can have: pass, warn
- Emitted from: `tools/lamboot-esp`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `<msg>` |  |
| info/warning | pass/warn | `<msg>` | `Small ESPs run out of space when multiple kernels or distro bootloaders coexist.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool reads the partition size with lsblk. 100 MB or more is info. Less is a warning that recommends 256 MB or more.

## What to do

The tool's suggestion: `Resize ESP (destructive; back up first).`

```console
$ sudo lamboot-migrate to-uefi --esp-size 512
```

Also useful:

```console
$ lamboot-backup save --include-esp
```

Resizing an ESP moves data and is destructive. Back up first:

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`esp.filesystem.space`](esp.filesystem.space.md)
- [`esp.free_space`](esp.free_space.md)
