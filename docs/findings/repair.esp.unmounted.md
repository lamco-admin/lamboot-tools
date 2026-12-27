# repair.esp.unmounted

<!-- finding-meta
{"id": "repair.esp.unmounted", "kind": "finding", "title": "ESP exists at <esp_part> but is not mounted", "tool": "lamboot-repair", "tools": ["lamboot-repair"], "category": "repair_esp", "severities": ["warning"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/repair.esp.unmounted/", "needs_review": false}
-->

The ESP exists but isn't mounted, so the repair can't read or write it.

## Facts

- Tool: `lamboot-repair`
- Category: `repair_esp`
- Severities it can have: warning
- Statuses it can have: fail
- Emitted from: `tools/lamboot-repair`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | fail | `ESP exists at <esp_part> but is not mounted` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool found a partition with the ESP type GUID that isn't a mount point. It's a warning, and the plan includes a step that mounts it at the default ESP mount point.

## What to do

The tool's suggestion: `Mount the ESP.`

```console
$ sudo mount <esp_part> <mp>
```

Also useful:

```console
$ sudo mount /dev/sda1 /boot/efi
```

Mount it by hand if you prefer (replace the partition and mount point):

## What the tool won't do for you

lamboot-repair runs only the steps within `--risk-limit` (moderate by default) and skips a riskier one. A step that carries a confirmation word takes `--yes` or the word typed (`--auto` too for the step that unmounts the ESP), and `--plan-only` changes nothing.

## Related findings

- [`esp.mounted`](esp.mounted.md)
- [`repair.esp.left_unmounted`](repair.esp.left_unmounted.md)
