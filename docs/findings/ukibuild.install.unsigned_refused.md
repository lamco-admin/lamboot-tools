# ukibuild.install.unsigned_refused

<!-- finding-meta
{"id": "ukibuild.install.unsigned_refused", "kind": "finding", "title": "Refusing to install an unsigned UKI while Secure Boot is enforcing", "tool": "lamboot-uki-build", "tools": ["lamboot-uki-build"], "category": "uki", "severities": ["error"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/ukibuild.install.unsigned_refused/", "needs_review": false}
-->

The image isn't signed and Secure Boot is enforcing, so it wasn't installed.

## Facts

- Tool: `lamboot-uki-build`
- Category: `uki`
- Severities it can have: error
- Statuses it can have: fail
- Emitted from: `tools/lamboot-uki-build`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `Refusing to install an unsigned UKI while Secure Boot is enforcing` | `<1>. The firmware would refuse to run it, and a boot entry for it would fail at the next restart.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`install` reads the SecureBoot variable. When it is 1 and the image carries no signature, or no signing key is configured, the run is refused with exit 4 and the ESP is untouched.

## What to do

The tool's suggestion: `Sign the image: pass --key and --cert (or --engine and --key-uri), or name them in /etc/lamboot/uki-build.conf.`

```console
$ lamboot-uki-build install --kernel 6.8.12-amd64 --key db.key --cert db.crt
```

Name a key and certificate, or configure them for the hooks:

## What the tool won't do for you

There is no flag that installs an unsigned image under an enforcing firmware.

## Related findings

- [`ukibuild.install.signer_not_in_db`](ukibuild.install.signer_not_in_db.md)
