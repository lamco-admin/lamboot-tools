# repair.esp.fs_unchecked

<!-- finding-meta
{"id": "repair.esp.fs_unchecked", "kind": "finding", "title": "ESP filesystem not checked: fsck.fat isn't installed", "tool": "lamboot-repair", "tools": ["lamboot-repair"], "category": "repair_esp", "severities": ["info"], "statuses": ["skip"], "remediation": "none", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/repair.esp.fs_unchecked/", "needs_review": false}
-->

The ESP is mounted read-write, so the tool didn't check its filesystem: fsck.fat can't tell a live dirty flag from damage.

## Facts

- Tool: `lamboot-repair`
- Category: `repair_esp`
- Severities it can have: info
- Statuses it can have: skip
- Emitted from: `tools/lamboot-repair`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | skip | `ESP filesystem not checked: fsck.fat isn't installed` | `<value>` |
| info | skip | `ESP filesystem not checked while mounted read-write` | `fsck.fat can't tell a live filesystem's dirty bit from damage. If the kernel finds an error it remounts the ESP read-only, and a later run checks it.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

When the ESP's mount options don't include ro, the tool skips the check and says why. If the kernel finds an error it remounts the ESP read-only, and a later run checks it then.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

lamboot-repair runs only the steps within `--risk-limit` (moderate by default) and skips a riskier one. A step that carries a confirmation word takes `--yes` or the word typed (`--auto` too for the step that unmounts the ESP), and `--plan-only` changes nothing.

## Related findings

- [`esp.filesystem.integrity`](esp.filesystem.integrity.md)
- [`repair.esp.fs_issues`](repair.esp.fs_issues.md)
