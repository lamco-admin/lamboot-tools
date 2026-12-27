# keys.status.mokutil_missing

<!-- finding-meta
{"id": "keys.status.mokutil_missing", "kind": "finding", "title": "mokutil not available", "tool": "lamboot-signing-keys", "tools": ["lamboot-signing-keys"], "category": "signing_keys", "severities": ["info"], "statuses": ["skip"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/keys.status.mokutil_missing/", "needs_review": false}
-->

mokutil isn't installed, so MOK facts weren't read.

## Facts

- Tool: `lamboot-signing-keys`
- Category: `signing_keys`
- Severities it can have: info
- Statuses it can have: skip
- Emitted from: `tools/lamboot-signing-keys`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | skip | `mokutil not available` | `MOK operations require shim-mokutil package.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`status` checks for mokutil on PATH. Info skip.

## What to do

The tool's suggestion: `Install mokutil.`

```console
$ sudo apt install mokutil || sudo dnf install mokutil
```

Also useful:

```console
$ sudo apt install mokutil
```

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`keys.status.mok_count`](keys.status.mok_count.md)
