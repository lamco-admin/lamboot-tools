# migrate.to_uki.unverified

<!-- finding-meta
{"id": "migrate.to_uki.unverified", "kind": "finding", "title": "The unified kernel image didn't verify", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "to_uki", "severities": ["error"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.to_uki.unverified/", "needs_review": false}
-->

The unified kernel image is on the ESP, but lamboot-uki-build verify didn't accept it against the certificate you named.

## Facts

- Tool: `lamboot-migrate`
- Category: `to_uki`
- Severities it can have: error
- Statuses it can have: fail
- Emitted from: `tools/lamboot-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `The unified kernel image didn't verify` | `<f> is on the ESP, but lamboot-uki-build verify didn't accept it against <cert>. The boot entries in use are untouched.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

After the image is placed, the tool runs lamboot-uki-build verify with --cert. A refusal is an error and makes the run exit 2. The boot entries in use are untouched.

## What to do

The tool's suggestion: `Check the key and certificate, or take the image away.`

```console
$ sudo lamboot-uki-build remove --kernel <kernel>
```

Also useful:

```console
$ sudo lamboot-uki-build remove --kernel VERSION
```

Check that the key and the certificate belong together and that the certificate is the one the firmware trusts, then place the image again. To take it away:

## What the tool won't do for you

The image stays on the ESP; the tool doesn't remove it for you.

## Related findings

- [`migrate.to_uki.installed`](migrate.to_uki.installed.md)
