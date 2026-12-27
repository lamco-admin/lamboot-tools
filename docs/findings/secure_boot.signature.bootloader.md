# secure_boot.signature.bootloader

<!-- finding-meta
{"id": "secure_boot.signature.bootloader", "kind": "finding", "title": "Loader signature check skipped", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "secure_boot", "severities": ["error", "info"], "statuses": ["fail", "pass", "skip"], "remediation": "command", "risks": ["moderate", "safe"], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/secure_boot.signature.bootloader/", "needs_review": false}
-->

Checks that the first binary the firmware runs is signed by a key in db. With Secure Boot on, the firmware refuses anything else.

## Facts

- Tool: `lamboot-diagnose`
- Category: `secure_boot`
- Severities it can have: error, info
- Statuses it can have: fail, pass, skip
- Emitted from: `tools/lamboot-diagnose`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `A first-stage loader is unsigned` | `<unsigned> carries no signature, and with Secure Boot on the firmware won't run it.` |
| error | fail | `A first-stage loader isn't signed by any key in db` | `<bad> is signed, but no certificate in db verifies it, so the firmware won't run it.` |
| info | skip | `Loader signature check skipped` | `<1>.` |
| info | skip | `Loader signature check skipped` | `No ESP is mounted, so there is no loader to check.` |
| info | skip | `Loader signature check skipped` | `can't read the ESP` |
| info | pass | `The first-stage loader verifies against db` | `<okc> binary(ies) the firmware runs first verify against a certificate in db.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

With Secure Boot on, the scan takes the shim on the ESP, or the boot loaders when there is no shim. A binary with no certificate table is an error. A signed one is checked with sbverify against each certificate exported from db, and one that no certificate verifies is an error. With Secure Boot off, with no sbverify installed, or with an unreadable db, the finding is a skip that says why. What shim loads next is checked by shim against its own certificates and the MOK list, not by this check.

## What to do

The tool's suggestions, by case:

- `Reinstall the signed shim and bootloader packages.`
- `Reinstall the signed shim package, or enroll the signing certificate.`

```console
$ sudo lamboot-repair
$ sudo lamboot-signing-keys status
```

Also useful:

```console
$ sudo lamboot-repair --plan-only
```

Reinstall the signed shim and bootloader packages for your distribution, or enroll the signing certificate.

Risk the tool assigns to the fix: moderate, safe.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Related findings

- [`secure_boot.db`](secure_boot.db.md)
- [`secure_boot.shim`](secure_boot.shim.md)
- [`secure_boot.signature.uki`](secure_boot.signature.uki.md)
