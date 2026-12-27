# keys.status.cert_staged

<!-- finding-meta
{"id": "keys.status.cert_staged", "kind": "finding", "title": "The certificate is staged for the next boot", "tool": "lamboot-signing-keys", "tools": ["lamboot-signing-keys"], "category": "signing_keys", "severities": ["info"], "statuses": ["pass"], "remediation": "command", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/keys.status.cert_staged/", "needs_review": false}
-->

The certificate is staged for enrollment and waits for the next boot: it is in `mokutil --list-new`, not yet in the enrolled list.

## Facts

- Tool: `lamboot-signing-keys`
- Category: `signing_keys`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-signing-keys`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `The certificate is staged for the next boot` | `<value> is waiting in MokManager: restart and finish the enrollment there.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`status --cert` found the fingerprint in the new list and not in the enrolled one. Info.

## What to do

The tool's suggestion: `Restart to finish the enrollment.`

```console
$ sudo reboot
```

Restart and finish the enrollment in MokManager, then run the check again.

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`keys.status.cert_enrolled`](keys.status.cert_enrolled.md)
- [`keys.wizard.staged`](keys.wizard.staged.md)
