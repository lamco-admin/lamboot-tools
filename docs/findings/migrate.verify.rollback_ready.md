# migrate.verify.rollback_ready

<!-- finding-meta
{"id": "migrate.verify.rollback_ready", "kind": "finding", "title": "Check 11: Which backup isn't clear", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "verify", "severities": ["error", "warning", "info"], "statuses": ["fail", "pass", "skip"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.verify.rollback_ready/", "needs_review": false}
-->

Check 11: the backup must hold everything a rollback needs.

## Facts

- Tool: `lamboot-migrate`
- Category: `verify`
- Severities it can have: error, warning, info
- Statuses it can have: fail, pass, skip
- Emitted from: `tools/lamboot-migrate`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `Check 11: --path isn't a directory` | `<OPT_VERIFY_PATH> is not a backup directory, so no rollback can be checked against it.` |
| warning | skip | `Check 11: Which backup isn't clear` | `Several backups apply; name one with --path: <backup_path>` |
| warning | skip | `Check 11: Backups can't be validated` | `Backups under <value> belong to root and can't be validated by this user.` |
| warning | fail | `Check 11: The backup was made by an earlier version and can't be verified to the 0.10.0 standard` | `<backup_path> was made by <value>, before 0.10.0. That version wrote no disk-identity.txt and no SHA256SUMS, so this version can't tie the backup to a disk or check its files against checksums, and rollback refuses it. What is there:...` |
| warning | fail | `Check 11: Rollback backup incomplete` | `<problem>` |
| info | skip | `Check 11: No backup to dry-run rollback against` | `Skipped (no backup dir).` |
| info | pass | `Check 11: Rollback backup complete` | `<backup_path> passes every check a rollback makes first.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

verify runs the same checks rollback makes before it changes anything. A complete backup is info. An incomplete one is a warning that names the problem. A backup made before 0.10.0 has no disk-identity.txt and no SHA256SUMS, so the title says it was made by an earlier version and can't be verified to the 0.10.0 standard; the exit code is 2 for it too, because rollback would refuse it. With no backup directory the check is an info skip.

## What to do

The tool's suggestions, by case:

- `Run lamboot-migrate verify as root.`
- `Make a new verified backup: the next to-uefi run writes one (phase 3 saves the first MiB with the disk's identity and checksums), and on a system that is already converted lamboot-backup save keeps the boot configuration. To use this older backup as it is, restore by hand after checking the disk yourself: mbr-raw.bin is the first MiB of the disk.`

```console
$ sudo lamboot-backup save
```

Also useful:

```console
$ sudo lamboot-migrate verify
```

A backup from an earlier version stays on disk, but this version's rollback refuses it. Make a new verified backup: the next to-uefi run writes one, and on a system that is already converted this keeps the boot configuration:

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Example output

```text
  ✓ Check 11: No backup to dry-run rollback against — Skipped (no backup dir).
```

From `lamboot-migrate verify` on a Fedora 45 guest fixture.

## Related findings

- [`migrate.rollback.no_backup`](migrate.rollback.no_backup.md)
- [`migrate.rollback.refused`](migrate.rollback.refused.md)
