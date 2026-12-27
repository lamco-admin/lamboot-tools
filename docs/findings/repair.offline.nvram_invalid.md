# repair.offline.nvram_invalid

<!-- finding-meta
{"id": "repair.offline.nvram_invalid", "kind": "finding", "title": "NVRAM device can't be read", "tool": "lamboot-repair", "tools": ["lamboot-repair"], "category": "repair_nvram", "severities": ["error"], "statuses": ["fail"], "remediation": "none", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/repair.offline.nvram_invalid/", "needs_review": false}
-->

The file isn't an OVMF variable store that virt-fw-vars can read. A symlink isn't followed.

## Facts

- Tool: `lamboot-repair`
- Category: `repair_nvram`
- Severities it can have: error
- Statuses it can have: fail
- Emitted from: `tools/lamboot-repair`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `NVRAM device can't be read` | `<OPT_NVRAM_FILE> couldn't be copied out (it is empty, over 64 MiB or unreadable).` |
| error | fail | `NVRAM file isn't a variable store` | `virt-fw-vars can't read <OPT_NVRAM_FILE> as an OVMF variable store (a symlink isn't followed either).` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool asks virt-fw-vars to parse the file. A failure is an error.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

lamboot-repair runs only the steps within `--risk-limit` (moderate by default) and skips a riskier one. A step that carries a confirmation word takes `--yes` or the word typed (`--auto` too for the step that unmounts the ESP), and `--plan-only` changes nothing.

## Related findings

- [`repair.offline.nvram_no_tool`](repair.offline.nvram_no_tool.md)
- [`repair.offline.nvram_missing`](repair.offline.nvram_missing.md)
