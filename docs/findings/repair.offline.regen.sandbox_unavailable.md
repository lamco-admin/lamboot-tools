# repair.offline.regen.sandbox_unavailable

<!-- finding-meta
{"id": "repair.offline.regen.sandbox_unavailable", "kind": "finding", "title": "The sandbox isn't available", "tool": "lamboot-repair", "tools": ["lamboot-repair"], "category": "repair_entries", "severities": ["info"], "statuses": ["skip"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/repair.offline.regen.sandbox_unavailable/", "needs_review": false}
-->

The sandbox can't be used here, so the host writer runs instead.

## Facts

- Tool: `lamboot-repair`
- Category: `repair_entries`
- Severities it can have: info
- Statuses it can have: skip
- Emitted from: `lib/lamboot-offline-sandbox.sh`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | skip | `The sandbox isn't available` | `<OFFLINE_REGEN_REASON>; the host writer runs instead` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The sandbox needs bubblewrap 0.8.0 or newer and user namespaces.

## What to do

```console
$ sudo lamboot-repair --offline DISK --regen sandbox --plan-only
```

To use the sandbox, install bubblewrap and preview:

## What the tool won't do for you

lamboot-repair runs only the steps within `--risk-limit` (moderate by default) and skips a riskier one. A step that carries a confirmation word takes `--yes` or the word typed (`--auto` too for the step that unmounts the ESP), and `--plan-only` changes nothing.

## Related findings

- [`repair.offline.no_boot_entries`](repair.offline.no_boot_entries.md)
