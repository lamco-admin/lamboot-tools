# keys.inspect.expiring_soon

<!-- finding-meta
{"id": "keys.inspect.expiring_soon", "kind": "finding", "title": "Certificate expires in <days_left> days", "tool": "lamboot-signing-keys", "tools": ["lamboot-signing-keys"], "category": "signing_keys", "severities": ["warning"], "statuses": ["warn"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/keys.inspect.expiring_soon/", "needs_review": false}
-->

The certificate expires in less than 90 days.

## Facts

- Tool: `lamboot-signing-keys`
- Category: `signing_keys`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `tools/lamboot-signing-keys`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `Certificate expires in <days_left> days` | `Rotate before expiry to avoid boot disruption.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`inspect` compares notAfter with today. Under 90 days is a warning. Rotate before it expires to avoid boot disruption.

## What to do

The tool's suggestion: `Plan key rotation.`

```console
$ lamboot-signing-keys generate --type db
```

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`keys.inspect.expired`](keys.inspect.expired.md)
