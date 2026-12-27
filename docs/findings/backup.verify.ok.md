# backup.verify.ok

<!-- finding-meta
{"id": "backup.verify.ok", "kind": "finding", "title": "<RES_ID> is intact", "tool": "lamboot-backup", "tools": ["lamboot-backup"], "category": "backup", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/backup.verify.ok/", "needs_review": false}
-->

The snapshot's checksums match its files.

## Facts

- Tool: `lamboot-backup`
- Category: `backup`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-backup`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `<RES_ID> is intact` | `<value>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`lamboot-backup verify` recomputed every checksum the snapshot recorded and compared them. Info.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`backup.verify.failed`](backup.verify.failed.md)
- [`backup.verify.unchecked`](backup.verify.unchecked.md)
