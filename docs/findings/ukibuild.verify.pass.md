# ukibuild.verify.pass

<!-- finding-meta
{"id": "ukibuild.verify.pass", "kind": "finding", "title": "Signature verified against cert", "tool": "lamboot-uki-build", "tools": ["lamboot-uki-build"], "category": "uki", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/ukibuild.verify.pass/", "needs_review": false}
-->

The UKI's signature verifies against the certificate.

## Facts

- Tool: `lamboot-uki-build`
- Category: `uki`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-uki-build`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `Signature verified against cert` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`verify` ran sbverify with your certificate. Info.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`ukibuild.verify.fail`](ukibuild.verify.fail.md)
