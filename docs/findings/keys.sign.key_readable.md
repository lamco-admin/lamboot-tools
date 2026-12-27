# keys.sign.key_readable

<!-- finding-meta
{"id": "keys.sign.key_readable", "kind": "finding", "title": "The unencrypted signing key can be read by other users", "tool": "lamboot-signing-keys", "tools": ["lamboot-signing-keys"], "category": "signing_keys", "severities": ["error"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/keys.sign.key_readable/", "needs_review": false}
-->

An unencrypted signing key can be read by other users, so nothing was signed.

## Facts

- Tool: `lamboot-signing-keys`
- Category: `signing_keys`
- Severities it can have: error
- Statuses it can have: fail
- Emitted from: `tools/lamboot-signing-keys`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `The unencrypted signing key can be read by other users` | `<value> is mode <mode>. An unencrypted key must be mode 0600 or 0400, in a directory only its owner can enter; anyone who can read it can sign as you.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

A key without a passphrase is protected only by its file mode. Anything but 0600 or 0400 is refused with exit 4.

## What to do

The tool's suggestion: `Restrict the key.`

```console
$ chmod 0600 <key>
```

Restrict the key, then run the command again.

The key file is mode 0600 or 0400.

## What the tool won't do for you

lamboot-signing-keys never enrolls a key into firmware by itself; enrollment is a step you confirm at the next boot.
