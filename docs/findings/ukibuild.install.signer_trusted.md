# ukibuild.install.signer_trusted

<!-- finding-meta
{"id": "ukibuild.install.signer_trusted", "kind": "finding", "title": "The signature is from <trusted>", "tool": "lamboot-uki-build", "tools": ["lamboot-uki-build"], "category": "uki", "severities": ["info"], "statuses": ["pass"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/ukibuild.install.signer_trusted/", "needs_review": false}
-->

The image's signature is from a key the firmware or shim trusts.

## Facts

- Tool: `lamboot-uki-build`
- Category: `uki`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-uki-build`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `The signature is from <trusted>` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

With Secure Boot enforcing, the signature verified against a certificate in the firmware's db, or the signing certificate's fingerprint is in `mokutil --list-enrolled`. Info.

## What to do

Nothing to do.

## What the tool won't do for you

lamboot-uki-build writes only the file you name and never changes the running system.
