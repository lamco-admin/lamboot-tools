# keys.inspect.expired

<!-- finding-meta
{"id": "keys.inspect.expired", "kind": "finding", "title": "Certificate has EXPIRED", "tool": "lamboot-signing-keys", "tools": ["lamboot-signing-keys"], "category": "signing_keys", "severities": ["error"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/keys.inspect.expired/", "needs_review": false}
-->

The certificate has expired.

## Facts

- Tool: `lamboot-signing-keys`
- Category: `signing_keys`
- Severities it can have: error
- Statuses it can have: fail
- Emitted from: `tools/lamboot-signing-keys`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `Certificate has EXPIRED` | `Expired <value> days ago.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`inspect` compares notAfter with today. Past is an error that says how many days ago.

## What to do

The tool's suggestion: `Rotate the key.`

```console
$ lamboot-signing-keys generate --type db
```

Also useful:

```console
$ lamboot-signing-keys rotate --help
```

Rotate the key:

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`keys.inspect.expiring_soon`](keys.inspect.expiring_soon.md)
