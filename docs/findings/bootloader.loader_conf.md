# bootloader.loader_conf

<!-- finding-meta
{"id": "bootloader.loader_conf", "kind": "finding", "title": "loader.conf has <problems> problem<value>", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "bootloader", "severities": ["warning", "info"], "statuses": ["pass", "warn"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/bootloader.loader_conf/", "needs_review": false}
-->

Checks systemd-boot's loader.conf for keys and values it can't use. A bad line is silently ignored by the boot manager, so a mistyped timeout or default does nothing and nothing says so.

## Facts

- Tool: `lamboot-diagnose`
- Category: `bootloader`
- Severities it can have: warning, info
- Statuses it can have: pass, warn
- Emitted from: `tools/lamboot-diagnose`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `loader.conf has <problems> problem<value>` | `<conf>: <msg>.` |
| info | pass | `loader.conf is valid; <unknown> key(s) aren't ones this tool knows` | `<conf> has <keys> key(s). systemd-boot doesn't read <unknown>, or this tool is older than the systemd that does.` |
| info | pass | `loader.conf is valid` | `<conf> has <keys> key(s), each with a value systemd-boot reads.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

When the ESP has loader/loader.conf, the scan reads each key and checks the value against what systemd-boot accepts: timeout, console-mode, the yes or no keys, secure-boot-enroll and random-seed-mode. A default pattern is matched against the BLS entries and UKIs the scan found, and one that matches none is a warning. A key the scan doesn't know is reported but doesn't make the finding a warning, since a newer systemd may read it. No loader.conf, no finding.

## What to do

The tool's suggestion: `Correct the line in loader.conf; man loader.conf lists the keys and values.`

```console
$ lamboot-diagnose bootloader
```

Correct the line in loader.conf. The loader.conf manual page lists every key and its values.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Related findings

- [`bootloader.layout`](bootloader.layout.md)
- [`bootloader.count`](bootloader.count.md)
- [`bls.count`](bls.count.md)
