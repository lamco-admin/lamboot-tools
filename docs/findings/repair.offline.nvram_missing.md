# repair.offline.nvram_missing

<!-- finding-meta
{"id": "repair.offline.nvram_missing", "kind": "finding", "title": "NVRAM path not readable", "tool": "lamboot-repair", "tools": ["lamboot-repair"], "category": "repair_nvram", "severities": ["error"], "statuses": ["fail"], "remediation": "none", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/repair.offline.nvram_missing/", "needs_review": false}
-->

The path you gave with --nvram isn't a regular file.

## Facts

- Tool: `lamboot-repair`
- Category: `repair_nvram`
- Severities it can have: error
- Statuses it can have: fail
- Emitted from: `tools/lamboot-repair`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `NVRAM path not readable` | `<OPT_NVRAM_FILE> is not a regular file.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool tests the path with a regular-file check. A missing file, a directory or a symlink to nothing is an error.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

lamboot-repair runs only the steps within `--risk-limit` (moderate by default) and skips a riskier one. A step that carries a confirmation word takes `--yes` or the word typed (`--auto` too for the step that unmounts the ESP), and `--plan-only` changes nothing.

## Related findings

- [`repair.offline.nvram_invalid`](repair.offline.nvram_invalid.md)
- [`repair.offline.nvram_device`](repair.offline.nvram_device.md)
