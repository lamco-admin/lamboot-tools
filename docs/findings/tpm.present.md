# tpm.present

<!-- finding-meta
{"id": "tpm.present", "kind": "finding", "title": "TPM check skipped (offline)", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "tpm", "severities": ["warning", "info"], "statuses": ["pass", "skip", "warn"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/tpm.present/", "needs_review": false}
-->

Reports whether the machine has a TPM, its version and the PCR banks the kernel lists. LamBoot measures the boot into PCR 4 and 12 with the SHA-256 bank, so a TPM without that bank or a TPM 1.2 records nothing.

## Facts

- Tool: `lamboot-diagnose`
- Category: `tpm`
- Severities it can have: warning, info
- Statuses it can have: pass, skip, warn
- Emitted from: `tools/lamboot-diagnose`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `The TPM is version 1.2` | `LamBoot measures the boot with TPM 2.0 (the SHA-256 bank), and a 1.2 TPM has no such bank, so the measurements aren't recorded.` |
| warning | warn | `The TPM has no SHA-256 bank` | `The kernel lists the banks <banks> and not sha256, which is the bank LamBoot extends, so its measurements aren't recorded.` |
| info | skip | `TPM check skipped (offline)` | `the TPM belongs to the machine the disk is attached to, not to the disk` |
| info | skip | `No TPM found` | `The kernel lists no TPM, so LamBoot can't measure the boot into PCR 4 and 12 and nothing can be sealed to the boot state.` |
| info | pass | `TPM <vtxt> present` | `<banks> PCR bank(s) listed<banks>)}. The kernel doesn't list banks on every version, so no bank list isn't a fault.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The scan reads /sys/class/tpm/tpm0 (the version in tpm_version_major and the pcr-<algorithm> directories) and needs no root. No TPM is info and a skip, a TPM 1.2 is a warning, a TPM that lists banks but not sha256 is a warning, and anything else is a pass. Some kernels list no banks at all, and that isn't a fault. With --offline the finding is a skip, because the TPM belongs to the machine the disk is attached to.

## What to do

The tool's suggestions, by case:

- `Use a machine or VM with a TPM 2.0, or turn measured_boot off in policy.toml.`
- `Enable the SHA-256 PCR bank in the firmware's TPM settings.`

```console
$ lamboot-diagnose tpm
```

Use a machine or VM with a TPM 2.0 and enable its SHA-256 PCR bank in the firmware settings, or turn measured_boot off in policy.toml.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Related findings

- [`lamboot.policy`](lamboot.policy.md)
- [`vm.boot_mode`](vm.boot_mode.md)
- [`secure_boot.enabled`](secure_boot.enabled.md)
