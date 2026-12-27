# migrate.verify.fstab_uuid

<!-- finding-meta
{"id": "migrate.verify.fstab_uuid", "kind": "finding", "title": "Check 8: fstab unreadable", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "verify", "severities": ["warning", "info"], "statuses": ["fail", "pass", "skip"], "remediation": "manual", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.verify.fstab_uuid/", "needs_review": false}
-->

Check 8: /etc/fstab should name devices by UUID, not by /dev paths that a partition-table change can break.

## Facts

- Tool: `lamboot-migrate`
- Category: `verify`
- Severities it can have: warning, info
- Statuses it can have: fail, pass, skip
- Emitted from: `tools/lamboot-migrate`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | skip | `Check 8: fstab unreadable` | `<fstab> can't be read.` |
| warning | fail | `Check 8: fstab still has /dev/ paths` | `<dev_entries> fstab entries use /dev/ paths.` |
| info | pass | `Check 8: fstab uses UUID= form` | `No /dev/ references in /etc/fstab.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

verify counts fstab lines whose first field starts with /dev/. None is info. Any is a warning. An unreadable fstab is a skip.

## What to do

The tool's suggestions, by case:

- `Run lamboot-migrate verify as root.`
- `Rewrite fstab to UUID form.`

```console
$ lamboot-repair --fix-fstab
```

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Example output

```text
  ✓ Check 8: fstab uses UUID= form — No /dev/ references in /etc/fstab.
```

From `lamboot-migrate verify` on a Fedora 45 guest fixture.

## Related findings

- [`fstab.dev_paths`](fstab.dev_paths.md)
- [`migrate.preflight.fstab_device_paths`](migrate.preflight.fstab_device_paths.md)
