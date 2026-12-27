# keys.status.cert_not_enrolled

<!-- finding-meta
{"id": "keys.status.cert_not_enrolled", "kind": "finding", "title": "The certificate is not enrolled in MOK", "tool": "lamboot-signing-keys", "tools": ["lamboot-signing-keys"], "category": "signing_keys", "severities": ["warning"], "statuses": ["warn"], "remediation": "command", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/keys.status.cert_not_enrolled/", "needs_review": false}
-->

The certificate is neither in the MOK list nor staged for the next boot.

## Facts

- Tool: `lamboot-signing-keys`
- Category: `signing_keys`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `tools/lamboot-signing-keys`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `The certificate is not enrolled in MOK` | `<value> isn't in the MOK list (yet): stage it with mok-enroll and finish in MokManager.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`status --cert` read `mokutil --list-enrolled` and `--list-new` and found neither fingerprint. Warning.

## What to do

The tool's suggestion: `Stage the enrollment.`

```console
$ sudo lamboot-signing-keys mok-enrollment-wizard --cert <OPT_CERT>
```

Also useful:

```console
$ lamboot-signing-keys mok-enrollment-wizard --cert db.der
```

Stage the enrollment and finish it in MokManager:

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`keys.wizard.staged`](keys.wizard.staged.md)
