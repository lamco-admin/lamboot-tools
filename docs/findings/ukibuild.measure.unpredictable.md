# ukibuild.measure.unpredictable

<!-- finding-meta
{"id": "ukibuild.measure.unpredictable", "kind": "finding", "title": "PCR 11 can't be predicted for this image", "tool": "lamboot-uki-build", "tools": ["lamboot-uki-build"], "category": "uki", "severities": ["warning"], "statuses": ["warn"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/ukibuild.measure.unpredictable/", "needs_review": false}
-->

No PCR 11 value is given for this image, because which of its sections the stub measures can't be told.

## Facts

- Tool: `lamboot-uki-build`
- Category: `uki`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `tools/lamboot-uki-build`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `PCR 11 can't be predicted for this image` | `No value is given, because <STUB_WHY>. Read PCR 11 from the TPM of the booted system instead.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The version comes from the stub's .sdmagic section and the list of sections from the strings in its data. A missing version, a stub older than 252 or newer than 263, a list that doesn't fit the version, or an image with .dtbauto or .efifw sections ends the prediction. `measure` then exits 2, and `build --measure` still builds but stores no .pcr11 file.

## What to do

Boot the image and read PCR 11 from the TPM:

tpm2_pcrread sha256:11

Or build the image with the stub of a systemd release from 252 on.

## What the tool won't do for you

lamboot-uki-build writes only the file you name and never changes the running system.

## Related findings

- [`ukibuild.measure.predicted`](ukibuild.measure.predicted.md)
