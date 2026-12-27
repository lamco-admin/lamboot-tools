# secure_boot.db

<!-- finding-meta
{"id": "secure_boot.db", "kind": "finding", "title": "<KL_TITLE>", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "secure_boot", "severities": ["<variable>"], "statuses": ["<variable>"], "remediation": "command", "risks": ["safe"], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/secure_boot.db/", "needs_review": false}
-->

Counts the certificates in db, the list of keys the firmware accepts a signed boot image from. With Secure Boot on and nothing in db, no signed image can load.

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

The scan reads the db EFI variable. One or more certificates is a pass and the subjects are listed. An empty db is an error with Secure Boot on and info with it off. An unreadable or malformed variable is a skip.

## What to do

The tool's suggestion: `Review the Secure Boot state and keys.`

```console
$ sudo lamboot-signing-keys status
```

Enroll the keys through the firmware setup screen, or rebuild a VM's variable file with lamboot-pve-ovmf-vars.

Risk the tool assigns to the fix: safe.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Related findings

- [`secure_boot.kek`](secure_boot.kek.md)
- [`secure_boot.ms_2023`](secure_boot.ms_2023.md)
- [`secure_boot.signature.bootloader`](secure_boot.signature.bootloader.md)
