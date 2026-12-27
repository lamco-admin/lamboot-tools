# keys.backup.complete

<!-- finding-meta
{"id": "keys.backup.complete", "kind": "finding", "title": "Key directory backed up to <out>", "tool": "lamboot-signing-keys", "tools": ["lamboot-signing-keys"], "category": "signing_keys", "severities": ["info"], "statuses": ["pass"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/keys.backup.complete/", "needs_review": false}
-->

The key directory was copied into an encrypted archive.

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
| info | pass | `Key directory backed up to <out>` | `Encrypted with AES-256 (gpg, symmetric); mode 0600; the sha256 is next to it. Keep the passphrase apart from the archive.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`backup` made a tar of the directory and encrypted it with gpg (AES-256, symmetric); the passphrase reached gpg only as a file. The archive is mode 0600 with a `.sha256` beside it. Info.

## What to do

```console
$ lamboot-signing-keys restore-backup keys.tar.gpg --keys-dir /tmp/restore-test
```

Keep the passphrase apart from the archive, and test the restore:

## What the tool won't do for you

lamboot-signing-keys never enrolls a key into firmware by itself; enrollment is a step you confirm at the next boot.

## Related findings

- [`keys.restore_backup.complete`](keys.restore_backup.complete.md)
