# secure_boot.pk

<!-- finding-meta
{"id": "secure_boot.pk", "kind": "finding", "title": "<KL_TITLE>", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "secure_boot", "severities": ["<variable>"], "statuses": ["<variable>"], "remediation": "command", "risks": ["safe"], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/secure_boot.pk/", "needs_review": false}
-->

Counts the certificates in the Platform Key list. Exactly one Platform Key is expected once the firmware is out of setup mode.

## Facts

- Tool: `lamboot-diagnose`
- Category: `secure_boot`
- Severities it can have: <variable>
- Statuses it can have: <variable>
- Emitted from: `tools/lamboot-diagnose`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| <variable> | <variable> | `<KL_TITLE>` | `<KL_MSG>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The scan reads the PK EFI variable and parses it as a list of EFI signature lists. One certificate is a pass, more than one is a warning, and none is info in setup mode and a warning when the firmware says it is in user mode. A variable that can't be read or isn't a well-formed list is a skip.

## What to do

The tool's suggestion: `Review the Secure Boot state and keys.`

```console
$ sudo lamboot-signing-keys status
```

Risk the tool assigns to the fix: safe.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Related findings

- [`secure_boot.setup_mode`](secure_boot.setup_mode.md)
- [`secure_boot.kek`](secure_boot.kek.md)
- [`secure_boot.db`](secure_boot.db.md)
