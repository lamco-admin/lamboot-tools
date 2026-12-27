# keys.status.no_vars_file

<!-- finding-meta
{"id": "keys.status.no_vars_file", "kind": "finding", "title": "No --vars-file given", "tool": "lamboot-signing-keys", "tools": ["lamboot-signing-keys"], "category": "signing_keys", "severities": ["info"], "statuses": ["skip"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/keys.status.no_vars_file/", "needs_review": false}
-->

`status --offline` has no variable-store image, so it can't read PK, KEK, db, dbx or Setup Mode.

## Facts

- Tool: `lamboot-signing-keys`
- Category: `signing_keys`
- Severities it can have: info
- Statuses it can have: skip
- Emitted from: `tools/lamboot-signing-keys`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | skip | `No --vars-file given` | `Variable-store facts (PK, KEK, db, dbx, Setup Mode) need the guest's OVMF_VARS image.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The facts of an offline guest live in its OVMF_VARS image. Without --vars-file, `status` skips them. Info skip.

## What to do

```console
$ lamboot-signing-keys status --offline /dev/DISK --vars-file VARS.fd
```

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`keys.status.var_NAME`](keys.status.var_NAME.md)
