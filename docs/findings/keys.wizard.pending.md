# keys.wizard.pending

<!-- finding-meta
{"id": "keys.wizard.pending", "kind": "finding", "title": "An import is already waiting for the next restart", "tool": "lamboot-signing-keys", "tools": ["lamboot-signing-keys"], "category": "signing_keys", "severities": ["warning"], "statuses": ["warn"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/keys.wizard.pending/", "needs_review": false}
-->

An import is already waiting for the next restart.

## Facts

- Tool: `lamboot-signing-keys`
- Category: `signing_keys`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `tools/lamboot-signing-keys`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `An import is already waiting for the next restart` | `Restart and complete it in MokManager (steps below), then run this command again.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The certificate's fingerprint is in `mokutil --list-new`, so the wizard stages nothing more (when the lists can't be compared, any waiting import counts). Warning.

## What to do

Restart and complete the steps in MokManager, then run the wizard again.

## What the tool won't do for you

lamboot-signing-keys never enrolls a key into firmware by itself; enrollment is a step you confirm at the next boot.

## Related findings

- [`keys.wizard.staged`](keys.wizard.staged.md)
