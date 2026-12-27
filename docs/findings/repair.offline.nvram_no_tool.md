# repair.offline.nvram_no_tool

<!-- finding-meta
{"id": "repair.offline.nvram_no_tool", "kind": "finding", "title": "virt-fw-vars not available", "tool": "lamboot-repair", "tools": ["lamboot-repair"], "category": "repair_nvram", "severities": ["error"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/repair.offline.nvram_no_tool/", "needs_review": false}
-->

virt-fw-vars isn't installed, and the offline NVRAM repair needs it.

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
| error | fail | `virt-fw-vars not available` | `<value>.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool checks that virt-fw-vars is on PATH. If not, the finding is an error.

## What to do

The tool's suggestion: `Install virt-firmware.`

```console
$ sudo apt install python3-virt-firmware
```

Install python3-virt-firmware (Debian and Ubuntu) or run `pip install virt-firmware`:

## What the tool won't do for you

lamboot-repair runs only the steps within `--risk-limit` (moderate by default) and skips a riskier one. A step that carries a confirmation word takes `--yes` or the word typed (`--auto` too for the step that unmounts the ESP), and `--plan-only` changes nothing.

## Related findings

- [`repair.offline.nvram_invalid`](repair.offline.nvram_invalid.md)
