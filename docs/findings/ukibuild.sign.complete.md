# ukibuild.sign.complete

<!-- finding-meta
{"id": "ukibuild.sign.complete", "kind": "finding", "title": "UKI signed → <output>", "tool": "lamboot-uki-build", "tools": ["lamboot-uki-build"], "category": "uki", "severities": ["info"], "statuses": ["pass"], "remediation": "manual", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/ukibuild.sign.complete/", "needs_review": false}
-->

The UKI was signed with your key and certificate.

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
| info | pass | `UKI signed → <output>` | `Using key: <OPT_KEY>, cert: <OPT_CERT>.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`sign` ran sbsign. Info.

## What to do

```console
$ lamboot-uki-build verify out.efi --cert cert.pem
```

## What the tool won't do for you

lamboot-uki-build writes only the file you name and never changes the running system.

## Related findings

- [`ukibuild.verify.pass`](ukibuild.verify.pass.md)
- [`keys.sign_binary.complete`](keys.sign_binary.complete.md)
