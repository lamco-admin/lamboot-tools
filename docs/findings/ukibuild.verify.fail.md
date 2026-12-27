# ukibuild.verify.fail

<!-- finding-meta
{"id": "ukibuild.verify.fail", "kind": "finding", "title": "Signature verification FAILED", "tool": "lamboot-uki-build", "tools": ["lamboot-uki-build"], "category": "uki", "severities": ["error"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/ukibuild.verify.fail/", "needs_review": false}
-->

The UKI's signature doesn't verify against the certificate. It isn't signed by that certificate, or the signature is corrupt.

## Facts

- Tool: `lamboot-uki-build`
- Category: `uki`
- Severities it can have: error
- Statuses it can have: fail
- Emitted from: `tools/lamboot-uki-build`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `Signature verification FAILED` | `The UKI is not signed by this cert, or signature is corrupt.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`verify` ran sbverify with your certificate and it failed. Error.

## What to do

The tool's suggestion: `Re-sign with the correct key.`

```console
$ sudo lamboot-uki-build sign <file> --key <key> --cert <OPT_CERT>
```

Also useful:

```console
$ lamboot-uki-build sign out.efi --key key.pem --cert cert.pem
```

Sign it again with the matching key:

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`ukibuild.verify.pass`](ukibuild.verify.pass.md)
- [`ukibuild.sign.complete`](ukibuild.sign.complete.md)
