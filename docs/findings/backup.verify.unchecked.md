# backup.verify.unchecked

<!-- finding-meta
{"id": "backup.verify.unchecked", "kind": "finding", "title": "<RES_ID> has no checksum", "tool": "lamboot-backup", "tools": ["lamboot-backup"], "category": "backup", "severities": ["warning"], "statuses": ["warn"], "remediation": "none", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/backup.verify.unchecked/", "needs_review": false}
-->

The snapshot has no checksum, so its bytes can't be checked. It was written by lamboot-backup 0.9.2 or earlier, which didn't write one. Its structure is valid.

## Facts

- Tool: `lamboot-backup`
- Category: `backup`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `tools/lamboot-backup`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `<RES_ID> has no checksum` | `It was written by lamboot-backup 0.9.2 or earlier, which didn't write one. Its structure is valid; its bytes can't be checked.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`lamboot-backup verify` found a valid snapshot without a checksum list. Warning.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`backup.verify.ok`](backup.verify.ok.md)
