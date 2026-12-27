# secure_boot.signature.uki

<!-- finding-meta
{"id": "secure_boot.signature.uki", "kind": "finding", "title": "UKI signature check skipped", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "secure_boot", "severities": ["error", "warning", "info"], "statuses": ["fail", "pass", "skip", "warn"], "remediation": "command", "risks": ["safe"], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/secure_boot.signature.uki/", "needs_review": false}
-->

Checks the unified kernel images in EFI/Linux against db. Without Secure Boot's approval, nothing will load an unsigned UKI.

## Facts

- Tool: `lamboot-diagnose`
- Category: `secure_boot`
- Severities it can have: error, warning, info
- Statuses it can have: fail, pass, skip, warn
- Emitted from: `tools/lamboot-diagnose`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `A UKI is unsigned` | `<unsigned> carries no signature, and with Secure Boot on nothing will load it.` |
| warning | warn | `A UKI isn't signed by a key in db` | `<bad> is signed, but no certificate in db verifies it. It may be signed by a key enrolled through shim's MOK list instead; mokutil --list-enrolled shows those.` |
| info | skip | `UKI signature check skipped` | `<1>.` |
| info | pass | `UKIs verify against db` | `<okc> UKI(s) verify against a certificate in db.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

With Secure Boot on and at least one UKI on the ESP, an unsigned image is an error. A signed image is checked with sbverify against the certificates exported from db. When none verifies it, the finding is a warning, because the UKI may be signed by a key enrolled through shim's MOK list, which mokutil --list-enrolled shows. With Secure Boot off or no sbverify the finding is a skip. With no UKI there is no finding.

## What to do

The tool's suggestions, by case:

- `Sign the UKI with lamboot-uki-build sign.`
- `Check the signing key against the enrolled keys.`

```console
$ sudo lamboot-uki-build verify
$ sudo lamboot-signing-keys status
```

Sign the UKI with lamboot-uki-build sign, using a key that db or the MOK list holds.

Risk the tool assigns to the fix: safe.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Related findings

- [`secure_boot.signature.bootloader`](secure_boot.signature.bootloader.md)
- [`secure_boot.mok_enrolled`](secure_boot.mok_enrolled.md)
- [`secure_boot.db`](secure_boot.db.md)
