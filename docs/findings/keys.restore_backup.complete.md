# keys.restore_backup.complete

<!-- finding-meta
{"id": "keys.restore_backup.complete", "kind": "finding", "title": "Keys restored into <dir>", "tool": "lamboot-signing-keys", "tools": ["lamboot-signing-keys"], "category": "signing_keys", "severities": ["info"], "statuses": ["pass"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/keys.restore_backup.complete/", "needs_review": false}
-->

An encrypted key archive was restored.

## Facts

- Tool: `lamboot-signing-keys`
- Category: `signing_keys`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-signing-keys`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `Keys restored into <dir>` | `Existing files were never overwritten without --force.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`restore-backup` decrypted the archive, refused any entry that leaves the directory, and extracted it without overwriting an existing file. Info.

## What to do

```console
$ lamboot-signing-keys inspect /etc/lamboot/keys/db.crt
```

Check the keys:

## What the tool won't do for you

lamboot-signing-keys never enrolls a key into firmware by itself; enrollment is a step you confirm at the next boot.

## Related findings

- [`keys.backup.complete`](keys.backup.complete.md)
