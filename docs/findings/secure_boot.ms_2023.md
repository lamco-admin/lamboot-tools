# secure_boot.ms_2023

<!-- finding-meta
{"id": "secure_boot.ms_2023", "kind": "finding", "title": "Microsoft 2023 certificates not checked", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "secure_boot", "severities": ["error", "warning", "info"], "statuses": ["fail", "pass", "skip", "warn"], "remediation": "command", "risks": ["safe"], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/secure_boot.ms_2023/", "needs_review": false}
-->

Reports where the machine stands on Microsoft's move from its 2011 signing certificates to the 2023 ones. It reads what db and KEK hold and which chain signed the installed shim, and it changes nothing.

## Facts

- Tool: `lamboot-diagnose`
- Category: `secure_boot`
- Severities it can have: error, warning, info
- Statuses it can have: fail, pass, skip, warn
- Emitted from: `tools/lamboot-diagnose`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `The installed shim isn't signed by anything in db` | `db holds no Microsoft 2011 certificate and the shim at <DIAG_SHIM_PATH> is signed by the 2011 chain only, so the firmware can't verify it.` |
| warning | warn | `The Microsoft 2023 certificates aren't all in place` | `<ms_problems>.<expired_note>` |
| info | skip | `Microsoft 2023 certificates not checked` | `db and KEK couldn't both be read as signature lists (db is <SIG_STATE>, KEK is <SIG_STATE>).` |
| info | pass | `Microsoft 2023 certificates are enrolled` | `db holds the Microsoft UEFI CA 2023 and KEK holds the KEK 2K CA 2023<shim_note>.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The scan reads the db and KEK variables and finds the Microsoft UEFI CA 2023, the Windows UEFI CA 2023 and the KEK 2K CA 2023 by subject name, and the 2011 certificates with their end dates. It looks inside the installed shim's signature for the CA names. All of db, KEK and the shim on the 2023 chain is a pass. A missing 2023 certificate, or a shim on the 2011 chain only, is a warning. A shim signed only by the 2011 chain with no 2011 certificate left in db is an error, because the firmware can't verify it. When db or KEK can't be read the finding is a skip.

## What to do

The tool's suggestions, by case:

- `Update the shim package, which Microsoft re-signs with the 2023 chain.`
- `Update the firmware's Secure Boot databases through the vendor (fwupdmgr update, or the operating system's firmware update); for a VM, rebuild its VARS file with lamboot-pve-ovmf-vars.`

```console
$ sudo lamboot-signing-keys status
```

Update the firmware's Secure Boot databases through the vendor (fwupdmgr update, or the operating system's firmware update). For a VM, rebuild its variable file with lamboot-pve-ovmf-vars. No tool in this suite enrolls keys for you.

Risk the tool assigns to the fix: safe.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Related findings

- [`secure_boot.db`](secure_boot.db.md)
- [`secure_boot.kek`](secure_boot.kek.md)
- [`secure_boot.shim`](secure_boot.shim.md)
