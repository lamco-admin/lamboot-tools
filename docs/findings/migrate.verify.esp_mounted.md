# migrate.verify.esp_mounted

<!-- finding-meta
{"id": "migrate.verify.esp_mounted", "kind": "finding", "title": "Check 4: ESP mounted", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "verify", "severities": ["error", "info"], "statuses": ["fail", "pass"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.verify.esp_mounted/", "needs_review": false}
-->

Check 4: the ESP must be mounted as vfat.

## Facts

- Tool: `lamboot-migrate`
- Category: `verify`
- Severities it can have: error, info
- Statuses it can have: fail, pass
- Emitted from: `tools/lamboot-migrate`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `Check 4: ESP not mounted` | `Neither /boot/efi nor /efi is a vfat mountpoint.` |
| info | pass | `Check 4: ESP mounted` | `<VERIFY_ESP> mounted as vfat.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

verify looks for a vfat mount at /boot/efi or /efi. Found is info. Not found is an error.

## What to do

The tool's suggestion: `Mount the ESP.`

```console
$ sudo mount /boot/efi
```

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Example output

```text
  ✓ Check 4: ESP mounted — /boot/efi mounted as vfat.
```

From `lamboot-migrate verify` on a Fedora 45 guest fixture.

## Related findings

- [`esp.mounted`](esp.mounted.md)
- [`esp.not_found`](esp.not_found.md)
