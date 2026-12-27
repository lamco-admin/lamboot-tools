# secure_boot.dbx

<!-- finding-meta
{"id": "secure_boot.dbx", "kind": "finding", "title": "dbx not readable", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "secure_boot", "severities": ["warning", "info"], "statuses": ["pass", "skip", "warn"], "remediation": "command", "risks": ["safe"], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/secure_boot.dbx/", "needs_review": false}
-->

Counts what the forbidden-signatures list (dbx) revokes. An empty dbx with Secure Boot on means a bootloader with a known hole still loads.

## Facts

- Tool: `lamboot-diagnose`
- Category: `secure_boot`
- Severities it can have: warning, info
- Statuses it can have: pass, skip, warn
- Emitted from: `tools/lamboot-diagnose`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `dbx is empty` | `Secure Boot is on and nothing is revoked: a bootloader with a known hole still loads.` |
| info | skip | `dbx not readable` | `<KL_WHY>` |
| info | pass | `dbx lists <value> revocation<value>` | `The forbidden-signatures list holds <h> hash(es) and <n> certificate(s). Its age isn't recorded in the variable; fwupdmgr get-updates shows whether the vendor has a newer one.` |
| info | skip | `dbx is empty` | `Secure Boot is off, so a revocation list wouldn't be checked.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The scan reads the dbx EFI variable and counts hashes and certificates. A list with entries is a pass. An empty one is a warning with Secure Boot on and a skip with it off. The variable doesn't record when it was written, so the scan can't report its age.

## What to do

The tool's suggestion: `Install the vendor's current dbx (fwupd or the operating system's firmware update).`

```console
$ sudo lamboot-signing-keys status
```

Install the vendor's current dbx with fwupdmgr or the operating system's firmware update.

Risk the tool assigns to the fix: safe.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Related findings

- [`secure_boot.db`](secure_boot.db.md)
- [`secure_boot.enabled`](secure_boot.enabled.md)
