# keys.status.setup_mode

<!-- finding-meta
{"id": "keys.status.setup_mode", "kind": "finding", "title": "No PK is enrolled: the image boots in Setup Mode", "tool": "lamboot-signing-keys", "tools": ["lamboot-signing-keys"], "category": "signing_keys", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/keys.status.setup_mode/", "needs_review": false}
-->

The firmware's mode, titled "Firmware mode": User Mode when a Platform Key is enrolled, Setup Mode when none is.

## Facts

- Tool: `lamboot-signing-keys`
- Category: `signing_keys`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-signing-keys`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `No PK is enrolled: the image boots in Setup Mode` |  |
| info | pass | `<mode_title>` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`status` reads the SetupMode variable, or, for a --vars-file image, looks for a PK line. Info either way: it reports a state.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`secure_boot.setup_mode`](secure_boot.setup_mode.md)
- [`keys.status.mode`](keys.status.mode.md)
