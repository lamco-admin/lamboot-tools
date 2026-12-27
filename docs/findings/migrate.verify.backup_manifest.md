# migrate.verify.backup_manifest

<!-- finding-meta
{"id": "migrate.verify.backup_manifest", "kind": "finding", "title": "Check 10: Which backup isn't clear", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "verify", "severities": ["error", "warning", "info"], "statuses": ["fail", "pass", "skip"], "remediation": "manual", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.verify.backup_manifest/", "needs_review": false}
-->

Check 10: the backup the migration made must have a valid MANIFEST.json.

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
| error | fail | `Check 10: --path isn't a directory` | `<OPT_VERIFY_PATH> is not a backup directory.` |
| warning | skip | `Check 10: Which backup isn't clear` | `Several backups apply; name one with --path: <backup_path>` |
| warning | skip | `Check 10: Backups can't be validated` | `Backups under <value> belong to root and can't be validated by this user.` |
| warning | skip | `Check 10: No backup directory to verify` | `No prior to-uefi backup found; check inapplicable.` |
| warning | fail | `Check 10: Backup manifest missing or invalid` | `<backup_path>/MANIFEST.json is absent.` |
| warning | skip | `Check 10: Backup manifest not validated` | `Neither jq nor python3 is installed, so <backup_path>/MANIFEST.json wasn't parsed.` |
| warning | fail | `Check 10: Backup manifest missing or invalid` | `<backup_path>/MANIFEST.json isn't valid JSON.` |
| info | pass | `Check 10: Backup manifest valid JSON` | `<backup_path>/MANIFEST.json parses cleanly.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

verify finds the latest to-uefi backup directory and parses its MANIFEST.json. Valid JSON is info. A missing or unparseable manifest is a warning. No backup directory, backups owned by root that this user can't read, or no jq and no python3 to parse it, are warning skips.

## What to do

The tool's suggestions, by case:

- `Run lamboot-migrate verify as root.`
- `Name the directory a to-uefi run printed as its backup.`

```console
$ sudo lamboot-migrate verify
```

Run verify as root so it can read the backups:

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Example output

```text
  ⚠ Check 10: No backup directory to verify — No prior to-uefi backup found; check inapplicable.
```

From `lamboot-migrate verify` on a Fedora 45 guest fixture.

## Related findings

- [`migrate.verify.rollback_ready`](migrate.verify.rollback_ready.md)
