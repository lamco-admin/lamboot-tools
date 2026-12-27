# fstab.esp_entry

<!-- finding-meta
{"id": "fstab.esp_entry", "kind": "finding", "title": "fstab check skipped (no root filesystem)", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "fstab", "severities": ["warning", "info"], "statuses": ["fail", "pass", "skip"], "remediation": "command", "risks": ["moderate"], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/fstab.esp_entry/", "needs_review": false}
-->

Checks that /etc/fstab mounts the ESP. Without an entry, the ESP isn't mounted after a reboot and bootloader and kernel updates can't write to it.

## Facts

- Tool: `lamboot-diagnose`
- Category: `fstab`
- Severities it can have: warning, info
- Statuses it can have: fail, pass, skip
- Emitted from: `tools/lamboot-diagnose`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | skip | `fstab not found at <fstab>` |  |
| warning | fail | `ESP not in fstab` | `<esp_mp> will not mount automatically on boot.` |
| info | skip | `fstab check skipped (no root filesystem)` | `<LAMBOOT_OFFLINE_NO_ROOT>, so /etc/fstab can't be read; the host's isn't used` |
| info | pass | `ESP in fstab with UUID` |  |
| info | pass | `ESP in fstab by a stable name` | `<esp_spec> names the partition, which doesn't change when disks are reordered.` |
| info | pass | `ESP in fstab` | `The ESP is mounted from <esp_spec>.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The scan reads /etc/fstab of the scanned system (never the host's when you scan an offline disk) and looks for the ESP's mount point. No entry is a warning. An entry that uses a UUID, PARTUUID or LABEL is info; a missing fstab is a warning skip.

## What to do

The tool's suggestion: `Add ESP entry to fstab.`

```console
$ sudo lamboot-repair --fix-fstab
```

The repair adds an ESP line that uses the partition's UUID.

Risk the tool assigns to the fix: moderate.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Related findings

- [`fstab.esp_uuid_form`](fstab.esp_uuid_form.md)
- [`repair.fstab.missing_esp`](repair.fstab.missing_esp.md)
- [`esp.fstab.present`](esp.fstab.present.md)
