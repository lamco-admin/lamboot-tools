# keys.status.var_NAME

<!-- finding-meta
{"id": "keys.status.var_NAME", "kind": "family", "title": "<name> is present in the variable store", "tool": "lamboot-signing-keys", "tools": ["lamboot-signing-keys"], "category": "signing_keys", "severities": ["info"], "statuses": ["pass", "skip"], "remediation": "none", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/keys.status.var_NAME/", "needs_review": false, "pattern": "keys.status.var_<name>", "placeholder": "NAME", "instances": 4}
-->

This page covers a family of ids. In `keys.status.var_NAME`, `NAME` is the UEFI variable name: PK, KEK, db or dbx.

Values the code knows today: `PK`, `KEK`, `db`, `dbx`.

Whether one Secure Boot database (PK, KEK, db or dbx) is set, and what it holds: certificates with their subject and end date, and a count of hashes.

## Facts

- Tool: `lamboot-signing-keys`
- Category: `signing_keys`
- Severities it can have: info
- Statuses it can have: pass, skip
- Emitted from: `tools/lamboot-signing-keys`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `<name> is present in the variable store` |  |
| info | pass | `<name> is absent from the variable store` |  |
| info | pass | `<name> isn't set in the firmware` |  |
| info | skip | `<name> couldn't be read` | `<value> isn't readable by this user; run as root.` |
| info | pass | `<name> holds <n> certificate(s) and <hashes> hash(es)` | `<value>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

Online, `status` reads the variable's file under /sys/firmware/efi/efivars and walks its signature lists. With `--offline --vars-file` it looks for a line that names the variable in the image. Present or absent are both info.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`keys.status.no_vars_file`](keys.status.no_vars_file.md)
