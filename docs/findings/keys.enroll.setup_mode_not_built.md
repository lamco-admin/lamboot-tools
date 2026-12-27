# keys.enroll.setup_mode_not_built

<!-- finding-meta
{"id": "keys.enroll.setup_mode_not_built", "kind": "finding", "title": "enroll --setup-mode isn't built yet", "tool": "lamboot-signing-keys", "tools": ["lamboot-signing-keys"], "category": "signing_keys", "severities": ["error"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/keys.enroll.setup_mode_not_built/", "needs_review": false}
-->

Enrollment of PK, KEK and db in Setup Mode isn't built yet.

## Facts

- Tool: `lamboot-signing-keys`
- Category: `signing_keys`
- Severities it can have: error
- Statuses it can have: fail
- Emitted from: `tools/lamboot-signing-keys`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `enroll --setup-mode isn't built yet` | `Enrolling PK, KEK and db in Setup Mode is planned for 0.12.0. Meanwhile 'export' writes the certificates for the firmware's own setup screen, and 'ovmf-vars' builds a VM's variable store with a certificate in db.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`enroll --setup-mode` is planned for 0.12.0. It is refused with exit 6 and changes nothing.

## What to do

The tool's suggestion: `Use export for a firmware setup screen, ovmf-vars for a VM, or mok-enroll for a shim chain.`

```console
$ lamboot-signing-keys export
```

Also useful:

```console
$ lamboot-signing-keys ovmf-vars OVMF_VARS_custom.fd --cert db.crt
```

Write the certificates for the firmware's own setup screen:

Or, for a VM:

## What the tool won't do for you

lamboot-signing-keys never enrolls a key into firmware by itself; enrollment is a step you confirm at the next boot.

## Related findings

- [`keys.export.complete`](keys.export.complete.md)
