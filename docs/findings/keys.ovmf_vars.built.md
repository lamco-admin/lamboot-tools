# keys.ovmf_vars.built

<!-- finding-meta
{"id": "keys.ovmf_vars.built", "kind": "finding", "title": "OVMF_VARS built with cert pre-enrolled", "tool": "lamboot-signing-keys", "tools": ["lamboot-signing-keys"], "category": "signing_keys", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/keys.ovmf_vars.built/", "needs_review": false}
-->

`ovmf-vars` built an OVMF variable store with your certificate pre-enrolled.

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
| info | pass | `OVMF_VARS built with cert pre-enrolled` | `Output: <OPT_OUTPUT>, cert: <OPT_CERT>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool ran virt-fw-vars, read the output back and reported the file. Info.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

lamboot-signing-keys never enrolls a key into firmware by itself; enrollment is a step you confirm at the next boot.

## Related findings

- [`keys.status.no_vars_file`](keys.status.no_vars_file.md)
