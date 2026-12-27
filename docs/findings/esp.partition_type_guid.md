# esp.partition_type_guid

<!-- finding-meta
{"id": "esp.partition_type_guid", "kind": "finding", "title": "ESP partition type GUID is correct", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "esp", "severities": ["warning", "info"], "statuses": ["pass", "warn"], "remediation": "command", "risks": ["destructive"], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/esp.partition_type_guid/", "needs_review": false}
-->

Checks that the ESP's partition carries the GUID that firmware looks for, C12A7328-F81F-11D2-BA4B-00A0C93EC93B (type code EF00 in sgdisk).

## Facts

- Tool: `lamboot-diagnose`
- Category: `esp`
- Severities it can have: warning, info
- Statuses it can have: pass, warn
- Emitted from: `tools/lamboot-diagnose`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `ESP partition type GUID is not standard` | `Expected <ESP_PARTTYPE_GUID>; found <parttype>.` |
| info | pass | `ESP partition type GUID is correct` | `Partition type is EF00 (UEFI ESP).` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The scan asks lsblk for the partition type GUID of the ESP's device and compares it, ignoring case, with the standard ESP GUID. A match is a pass; a different value is a warning. Some firmware ignores the type and boots the partition anyway, which is why it's a warning and not an error.

## What to do

The tool's suggestion: `Set partition type to EF00.`

```console
$ sudo sgdisk --typecode=<N>:EF00 <disk>
```

Risk the tool assigns to the fix: destructive.

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`esp.partition.type_guid`](esp.partition.type_guid.md)
- [`esp.filesystem`](esp.filesystem.md)
