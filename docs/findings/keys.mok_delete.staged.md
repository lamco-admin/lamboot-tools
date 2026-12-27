# keys.mok_delete.staged

<!-- finding-meta
{"id": "keys.mok_delete.staged", "kind": "finding", "title": "MOK deletion staged for <OPT_INPUT>", "tool": "lamboot-signing-keys", "tools": ["lamboot-signing-keys"], "category": "signing_keys", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/keys.mok_delete.staged/", "needs_review": false}
-->

A MOK deletion is staged. It completes at the next boot in MokManager.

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
| info | pass | `MOK deletion staged for <OPT_INPUT>` | `Reboot to complete via MokManager UI.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`mok-delete` asked first (--yes answers, or you type the word delete), then ran mokutil --delete. Info. You confirm it on the console during the reboot.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

The tool only stages the deletion. You confirm it at the next boot.

## Related findings

- [`keys.mok_enroll.staged`](keys.mok_enroll.staged.md)
