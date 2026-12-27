# ukibuild.measure.predicted

<!-- finding-meta
{"id": "ukibuild.measure.predicted", "kind": "finding", "title": "Predicted PCR 11 (sha256): <stub_end>", "tool": "lamboot-uki-build", "tools": ["lamboot-uki-build"], "category": "uki", "severities": ["info"], "statuses": ["pass"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/ukibuild.measure.predicted/", "needs_review": false}
-->

The PCR 11 value the stub is predicted to extend for this image, and the value after each boot phase of both chains: with a systemd initrd (enter-initrd, leave-initrd, sysinit, ready) and without one (sysinit, ready).

## Facts

- Tool: `lamboot-uki-build`
- Category: `uki`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-uki-build`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `Predicted PCR 11 (sha256): <stub_end>` | `The value after the stub has measured the image's sections and before systemd extends a boot phase; source: <source>. The phases after it depend on the initrd: <verdict>.<note>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The stub measures, in a fixed order, those of the image's sections that its systemd release knows; the list is read from the stub and checked against its version. Each is measured as the SHA-256 of its name with a NUL and then of its bytes, into a register that starts at zero. systemd-measure gives the value when installed; otherwise the tool computes it. Info. Which phases a boot adds depends on the initrd. systemd measures enter-initrd and leave-initrd only when it runs in the initrd (it needs /etc/initrd-release), so a Debian initramfs-tools initrd gives stub-end, sysinit, ready. The tool reads the initrd's cpio to tell the two apart and shows both chains when it can't.

## What to do

Compare it with a TPM reading taken early in the initrd, and with the reading after boot against the chain this image's initrd selects:

The command is tpm2_pcrread sha256:11.

If it still reads the value after the stub once booted, the system extended no phases: see whether systemd-pcrphase.service failed, for instance for lack of the libtss2 libraries.

## What the tool won't do for you

It predicts for the stub inside the image. It can't see what the firmware or a later boot stage adds, and a distribution's change to the stub that leaves its list of sections alone goes unnoticed.

## Related findings

- [`ukibuild.measure.disagree`](ukibuild.measure.disagree.md)
