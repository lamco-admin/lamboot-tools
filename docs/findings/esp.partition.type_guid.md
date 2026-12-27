# esp.partition.type_guid

<!-- finding-meta
{"id": "esp.partition.type_guid", "kind": "finding", "title": "Partition type GUID is correct (EF00)", "tool": "lamboot-esp", "tools": ["lamboot-esp"], "category": "esp_partition", "severities": ["warning", "info"], "statuses": ["pass", "warn"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/esp.partition.type_guid/", "needs_review": false}
-->

The ESP's partition type GUID isn't the standard one (C12A7328-F81F-11D2-BA4B-00A0C93EC93B, sgdisk code EF00). Some firmware ignores a wrong type and some refuses to see the partition.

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
| warning | warn | `Partition type GUID is not standard ESP` | `Expected <ESP_PARTTYPE_GUID>; found <parttype>.` |
| info | pass | `Partition type GUID is correct (EF00)` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool asks lsblk for the partition type GUID of the ESP device and compares it, ignoring case, with the standard value. A match is info; a different value is a warning.

## What to do

The tool's suggestion: `Set partition type to EF00 via sgdisk.`

```console
$ sudo sgdisk --typecode=<partnum>:EF00 <disk>
```

Also useful:

```console
$ sudo sgdisk --typecode=1:EF00 /dev/sda
```

Set the type with sgdisk. Replace the disk and the partition number with yours:

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`esp.partition_type_guid`](esp.partition_type_guid.md)
