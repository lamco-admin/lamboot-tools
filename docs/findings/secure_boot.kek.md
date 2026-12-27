# secure_boot.kek

<!-- finding-meta
{"id": "secure_boot.kek", "kind": "finding", "title": "<KL_TITLE>", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "secure_boot", "severities": ["<variable>"], "statuses": ["<variable>"], "remediation": "command", "risks": ["safe"], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/secure_boot.kek/", "needs_review": false}
-->

Counts the certificates in the Key Exchange Key list. A KEK is what lets someone other than the Platform Key's owner update db and dbx, as Microsoft does.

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

The scan reads the KEK EFI variable. One or more certificates is a pass, none is info with Secure Boot off and a warning with it on, and an unreadable or malformed variable is a skip.

## What to do

The tool's suggestion: `Review the Secure Boot state and keys.`

```console
$ sudo lamboot-signing-keys status
```

Risk the tool assigns to the fix: safe.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Related findings

- [`secure_boot.pk`](secure_boot.pk.md)
- [`secure_boot.db`](secure_boot.db.md)
- [`secure_boot.ms_2023`](secure_boot.ms_2023.md)
