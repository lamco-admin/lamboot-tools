# keys.status.ms_2023

<!-- finding-meta
{"id": "keys.status.ms_2023", "kind": "finding", "title": "Microsoft 2023 certificates: db <value>, KEK <value>", "tool": "lamboot-signing-keys", "tools": ["lamboot-signing-keys"], "category": "signing_keys", "severities": ["info"], "statuses": ["pass"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/keys.status.ms_2023/", "needs_review": false}
-->

Which Microsoft 2023 certificates the firmware holds now: the Microsoft UEFI CA 2023 and the Windows UEFI CA 2023 in db, and the Microsoft Corporation KEK 2K CA 2023 in KEK, beside the 2011 ones.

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
| info | pass | `Microsoft 2023 certificates: db <value>, KEK <value>` | `The Microsoft UEFI CA 2023 in db, the Windows UEFI CA 2023 in db and the KEK 2K CA 2023 in KEK, as the firmware holds them now.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`status` reads db and KEK from the firmware's variables and matches the subject names. Info: it reports a state, and the same facts feed lamboot-diagnose's secure_boot.ms_2023 check, which judges them.

## What to do

```console
$ lamboot-diagnose scan
```

To judge whether the 2023 set is complete for this system:

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`keys.status.var_NAME`](keys.status.var_NAME.md)
