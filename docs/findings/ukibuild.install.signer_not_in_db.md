# ukibuild.install.signer_not_in_db

<!-- finding-meta
{"id": "ukibuild.install.signer_not_in_db", "kind": "finding", "title": "The signer isn't in the firmware's db", "tool": "lamboot-uki-build", "tools": ["lamboot-uki-build"], "category": "uki", "severities": ["warning"], "statuses": ["warn"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/ukibuild.install.signer_not_in_db/", "needs_review": false}
-->

The image is signed, but not by a key in the firmware's db, and no MOK was found for it.

## Facts

- Tool: `lamboot-uki-build`
- Category: `uki`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `tools/lamboot-uki-build`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `The signer isn't in the firmware's db` | `Compared with <UKI_DB_COUNT> certificate(s) in db. If the signing key is enrolled as a MOK, shim accepts the image; otherwise the firmware refuses it at the next boot, and the previous images stay in place.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool compared the signature with each X.509 certificate in db. If the key is enrolled as a MOK, shim accepts it; otherwise the firmware refuses the image at the next boot. The older images stay.

## What to do

The tool's suggestion: `Enroll the signing certificate (lamboot-signing-keys mok-enroll, or the firmware's db), or sign with a key that is enrolled.`

```console
$ lamboot-signing-keys mok-enrollment-wizard --cert db.der
```

Enroll the signing certificate:

## What the tool won't do for you

lamboot-uki-build writes only the file you name and never changes the running system.

## Related findings

- [`ukibuild.install.unsigned_refused`](ukibuild.install.unsigned_refused.md)
