# backup.verify.failed

<!-- finding-meta
{"id": "backup.verify.failed", "kind": "finding", "title": "<RES_ID> failed verification", "tool": "lamboot-backup", "tools": ["lamboot-backup"], "category": "backup", "severities": ["error"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/backup.verify.failed/", "needs_review": false}
-->

The snapshot failed verification: a file is missing, changed or unreadable.

## Facts

- Tool: `lamboot-backup`
- Category: `backup`
- Severities it can have: error
- Statuses it can have: fail
- Emitted from: `tools/lamboot-backup`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `<RES_ID> failed verification` | `<problem>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`lamboot-backup verify` found a checksum that doesn't match or a recorded file that isn't there. Error, and the message says which.

## What to do

The tool's suggestion: `Don't restore from it; use another backup.`

```console
$ lamboot-backup list
```

Also useful:

```console
$ lamboot-backup verify LABEL
```

Don't restore from it. Pick another snapshot and check it first:

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`backup.verify.ok`](backup.verify.ok.md)
- [`backup.restore.verify_failed`](backup.restore.verify_failed.md)
