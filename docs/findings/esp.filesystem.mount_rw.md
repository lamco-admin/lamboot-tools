# esp.filesystem.mount_rw

<!-- finding-meta
{"id": "esp.filesystem.mount_rw", "kind": "finding", "title": "ESP mount RW status not meaningful in offline mode", "tool": "lamboot-esp", "tools": ["lamboot-esp"], "category": "esp_filesystem", "severities": ["warning", "info"], "statuses": ["pass", "skip", "warn"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/esp.filesystem.mount_rw/", "needs_review": false}
-->

Says whether the ESP is mounted read-write. A read-only ESP can't take bootloader updates or new kernels.

## Facts

- Tool: `lamboot-esp`
- Category: `esp_filesystem`
- Severities it can have: warning, info
- Statuses it can have: pass, skip, warn
- Emitted from: `tools/lamboot-esp`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `ESP mounted read-only` | `Cannot update bootloader or install new kernels until remounted rw.` |
| info | skip | `ESP mount RW status not meaningful in offline mode` | `Offline mode mounts read-only by design.` |
| info | pass | `ESP mounted read-write` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool reads the mount options of the ESP and looks for rw. rw is info. Otherwise it's a warning. With --offline it's an info skip, because offline mode mounts read-only by design.

## What to do

The tool's suggestion: `Remount read-write.`

```console
$ sudo mount -o remount,rw <ESP_MOUNT>
```

Also useful:

```console
$ sudo mount -o remount,rw /boot/efi
```

Remount it read-write (replace the mount point if yours differs):

If the kernel remounted it read-only after an error, check the filesystem before you write to it.

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`esp.filesystem.integrity`](esp.filesystem.integrity.md)
