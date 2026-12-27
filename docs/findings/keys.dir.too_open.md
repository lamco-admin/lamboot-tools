# keys.dir.too_open

<!-- finding-meta
{"id": "keys.dir.too_open", "kind": "finding", "title": "The key directory is open to other users", "tool": "lamboot-signing-keys", "tools": ["lamboot-signing-keys"], "category": "signing_keys", "severities": ["error"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/keys.dir.too_open/", "needs_review": false}
-->

The key directory can be opened by group or other users, so the keys weren't written.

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
| error | fail | `The key directory is open to other users` | `<value> is mode <mode>. Private keys go in a directory only their owner can enter (chmod 0700).` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

A directory that holds private keys must be mode 0700. The directory's mode is read before any key is made. Exit 4.

## What to do

The tool's suggestion: `Make the directory private.`

```console
$ chmod 0700 <key_dir>
```

Make the directory private, then run the command again.

The mode is 0700 for the directory and 0600 for each key.

## What the tool won't do for you

lamboot-signing-keys never enrolls a key into firmware by itself; enrollment is a step you confirm at the next boot.
