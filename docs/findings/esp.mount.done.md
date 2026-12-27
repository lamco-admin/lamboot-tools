# esp.mount.done

<!-- finding-meta
{"id": "esp.mount.done", "kind": "finding", "title": "Mounted <dev> at <mp>", "tool": "lamboot-esp", "tools": ["lamboot-esp"], "category": "esp_mount", "severities": ["info"], "statuses": ["pass"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/esp.mount.done/", "needs_review": false}
-->

`lamboot-esp mount` mounted the ESP.

## Facts

- Tool: `lamboot-esp`
- Category: `esp_mount`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-esp`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `Mounted <dev> at <mp>` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

After the partition passed fsck.fat -n (or you passed --force), the tool mounted it with the options of its fstab line, or umask=0077 when it has none. The finding is info.

## What to do

```console
$ lamboot-esp status
```

Nothing needs fixing. Check the result:

## What the tool won't do for you

`lamboot-esp clean` removes nothing without `--apply`; it then asks for a confirmation that `--yes` answers, and it never removes a boot loader, UKI or BLS entry that something still uses.

## Related findings

- [`esp.mount.already`](esp.mount.already.md)
- [`esp.mounted`](esp.mounted.md)
