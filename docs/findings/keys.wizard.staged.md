# keys.wizard.staged

<!-- finding-meta
{"id": "keys.wizard.staged", "kind": "finding", "title": "MOK enrollment staged for <cert>", "tool": "lamboot-signing-keys", "tools": ["lamboot-signing-keys"], "category": "signing_keys", "severities": ["info"], "statuses": ["pass"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/keys.wizard.staged/", "needs_review": false}
-->

The wizard staged the MOK import.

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
| info | pass | `MOK enrollment staged for <cert>` | `Restart and complete it in MokManager.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`mokutil --import` ran and asked for the one-time password itself; the tool never sees it. Info.

## What to do

```console
$ lamboot-signing-keys mok-enrollment-wizard
```

Restart, press a key at the blue screen, choose Enroll MOK, Continue, Yes, type the password, then Reboot. Afterward:

## What the tool won't do for you

lamboot-signing-keys never enrolls a key into firmware by itself; enrollment is a step you confirm at the next boot.

## Related findings

- [`keys.wizard.enrolled`](keys.wizard.enrolled.md)
