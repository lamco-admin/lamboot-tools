# lamboot-tools Packaging — Conventions (decoupled model)

**Status:** authoritative for all lamboot-tools downstream packaging. Lives in
the dev tree (`lamboot-tools-dev/packaging/`); the lamco-admin pipeline
(`pipelines/lamboot-tools/`) is the *orchestration* that consumes this — it
never holds a second copy of any metadata.

This mirrors the lamboot packaging model (LamBoot's `packaging/PACKAGING.md`):
packaging metadata iterates independently of source releases, the upstream
version lives in one place, and channel checksums are computed at publish rather
than hand-propagated. lamboot-tools diverges from lamboot where the product
forces it: It is a shell suite that bundles prebuilt binaries, where lamboot
is a Secure Boot-signed bootloader. The differences are spelled out below.

---

## 1. One upstream artifact (immutable per version)

lamboot ships two artifacts (a `-bin` convenience tarball and a clean source
tree) because its `.efi` must be cross-built + signed. lamboot-tools is
different: there is **one** release tarball, and it already carries the prebuilt
component binaries.

| Artifact | Built by | Contents | Feeds |
|---|---|---|---|
| **release tarball** | `publish/build-tarball.sh` (development repository; the same tree from any checkout: `scripts/stage-release-tree DIR`) | the shell suite (`tools/`, `lib/`, `pve/`), man pages, docs, tests, **and** the vendored static-musl component binaries under `vendor/bin/<arch>/` (`lamboot-capcheck`, `lamboot-reader`) plus their `THIRD_PARTY_NOTICES` | GitHub Releases, apt.lamco.ai deb, AUR `lamboot-tools-bin`, Copr/OBS rpm |

Because the binaries are bundled in the tarball, the prebuilt channels do not
download a separate `-bin` artifact: they unpack this tarball and install the
arch-matching binaries from `vendor/bin/<arch>/`. The `vendor/` binaries are
built by `publish/vendor-binaries.sh` from the sibling repos
(`lamco-admin/lamboot-capcheck`, `lamco-admin/lamboot-reader`) at a pinned tag.

## 2. Why this is NOT eligible for Debian main / Fedora official

**The release tarball bundles prebuilt binaries.** `lamboot-capcheck` and
`lamboot-reader` are compiled Rust components that travel into the release as
stripped static-musl binaries. Their sources have been public and on crates.io
since 2026-12-03 (`lamboot-capcheck` 0.1.3, `lamboot-reader` 0.1.1), but the
packages described here still install the prebuilt copies. `packaging/debian-main/`
is the from-source Debian package: It repacks the tarball without them. Both
Debian and Fedora forbid prebuilt binaries in their reviewed archives:

Debian packages the two components by themselves (`lamboot-capcheck` and
`lamboot-reader`, through the Rust team), and they install the same two
programs and manual pages this package bundles. So this package declares
`Provides`, `Conflicts` and `Replaces` on both names: A machine has either
this package's bundled copies or Debian's packages, never both. Debian's
packages carry `Breaks` and `Replaces` against `lamboot-tools (<< 0.9.2+ds~)`,
which covers the 0.9.2-1 package published before this was declared.

- **Debian main** requires building from source and forbids vendored prebuilt
  binaries in the binary package. (Debian Policy: the source must build the
  binaries; no "convenience" precompiled blobs.)
- **Fedora official** requires building all binaries from source in Koji and
  forbids bundled prebuilt executables.

So the eligible channels for lamboot-tools today are the **self-hosted /
user-repo** ones only:

- **apt.lamco.ai** (our own apt repo — `packaging/deb/`)
- **AUR `lamboot-tools-bin`** (AUR explicitly allows `-bin` packages that
  repackage upstream binaries — `packaging/aur/lamboot-tools-bin/`)
- **Fedora Copr** and **openSUSE OBS** (user repos, no review gate that forbids
  bundled binaries — `packaging/rpm/lamboot-tools.spec`)

The path to Debian main / Fedora official is: open-source `lamboot-capcheck`
and `lamboot-reader`, publish them to crates.io, and package them as their own
source packages; then lamboot-tools can `Depends`/`Requires` them instead of
bundling. Until then, the reviewed archives are out of scope. This is the same
boundary noted in LamBoot's `packaging/PACKAGING.md` §7.

## 3. Canonical install-path contract (shared across ALL channels)

Every channel installs to the same layout so behavior is identical everywhere.
This is the runtime contract the shell suite assumes — deviating from it breaks
library sourcing or the capcheck bridge.

| Path | Content | Why this exact path |
|---|---|---|
| `/usr/bin/lamboot-{diagnose,esp,backup,repair,doctor,toolkit,uki-build,signing-keys,migrate}` | the shell tools, on PATH | user-facing CLIs |
| `/usr/lib/lamboot-tools/` every file the ship rule names (§10) | shared shell libraries + python helper | the tools source `${LAMBOOT_LIB_DIR:-/usr/lib/lamboot-tools}/...` — this literal default is hardcoded, arch-independent. **Do not** use `%{_libdir}`/`$(get_libdir)` — that resolves to `/usr/lib64` on x86_64 and the tools do not look there. |
| `/usr/lib/lamboot-tools/lamboot-inspect` + `/usr/lib/lamboot-tools/lamboot_inspect/` | the python `lamboot-inspect` shim **and** its sibling package | the shim's `_bootstrap()` adds `dirname(realpath(__file__))` to `sys.path`, so the script and the `lamboot_inspect/` package must share a directory |
| `/usr/bin/lamboot-inspect` → `../lib/lamboot-tools/lamboot-inspect` | relative symlink onto PATH | realpath resolves through the symlink so the sibling package is still found |
| `/usr/bin/lamboot-capcheck`, `/usr/bin/lamboot-reader` | the vendored static-musl binaries (arch-matching) | `lib/lamboot-capcheck-bridge.sh` finds capcheck via `command -v lamboot-capcheck` (PATH); `lamboot-reader` is a standalone user CLI. **They go on PATH, not in a libexec dir** — a private libexec path would break the bridge's PATH lookup and hide the reader CLI. |
| `/usr/share/man/man1/*.1`, `man5/lamboot-tools-schema.5`, `man7/lamboot-tools.7` | man pages | standard |
| `/usr/share/doc/lamboot-tools/` | README, CHANGELOG, the public design spec, and the vendored `THIRD_PARTY_NOTICES` | standard |
| licenses | `LICENSE-MIT`, `LICENSE-APACHE` | deb: `/usr/share/doc/lamboot-tools/`; rpm/AUR: `/usr/share/licenses/lamboot-tools/` |

Differences from the lamboot contract (do not blind-copy lamboot here):

- lamboot stages a whole tree under `/usr/share/lamboot` because
  `lamboot-install` searches for it at runtime. **lamboot-tools has no such
  staging** — there is no installer that re-deploys a tree. Files go straight to
  their final FHS paths.
- The shared-library dir is `/usr/lib/lamboot-tools` (the suite's hardcoded
  default), the analogue of lamboot's literal `/usr/lib/lamboot`. Both are
  arch-independent literals, **never** `%{_libdir}`.
- There is no ESP, no Secure Boot signature and no kernel hook in this package.
  The one systemd unit is `lamboot-inspect.service` (§11). The only "stripping"
  caveat (below) is about not re-stripping the already-stripped vendored
  binaries: there is no PE signature to protect.

## 4. The vendored binaries: stripping + debuginfo

The `vendor/bin/<arch>/` binaries are already stripped static-musl executables
with no usable debuginfo. Each channel must keep packaging from choking on them:

- **deb:** `debian/rules` overrides `dh_strip`/`dh_dwz` (they are already
  stripped; there are no `.debug` sections to extract) and `dh_shlibdeps` (the
  binaries are static — no shared-library dependencies to scan, and scanning a
  musl static binary produces nothing useful).
- **rpm:** `%global debug_package %{nil}` so rpmbuild does not try to extract
  build-ids and fail; **and** neutralise the strip BRP scripts
  (`%global __strip /bin/true`, `__brp_strip*` set to `%{nil}`) so rpmbuild does
  not re-strip the binaries. `debug_package %{nil}` alone is not enough — the
  BRP strip still runs and rewrites the bytes, which would break the
  BuildID/sha256 recorded in `vendor/BINARY-PROVENANCE.txt`. (Verified: with the
  BRPs neutralised the installed binary's sha256 equals the vendored source's.)
- **AUR:** `options=(!strip)` so makepkg does not re-strip them.

This is a different reason from lamboot's "never strip the signed PE" — there is
no signature here — but the mechanical effect (do not let the channel re-strip)
is the same, so the override shape is familiar.

## 5. Decoupling: version + checksum injected at publish time

- **No committed checksums.** Channel metadata uses `SKIP` (AUR) or a rendered
  placeholder; the lamco-admin `render` step computes the artifact checksum at
  publish and stamps it. This deletes the "propagate SHA256 to N files / re-tag
  on rebuild" failure class.
- **Per-channel revision counter**, independent of the upstream version:
  - deb: `debian/changelog` version `UPSTREAM-REVISION` (`X.Y.Z-1` → `X.Y.Z-2`)
  - rpm: `Release:` (`1%{?dist}` → `2%{?dist}`)
  - AUR: `pkgrel` (`1` → `2`)
  A packaging-only fix bumps the revision, re-renders, and re-publishes **that
  one channel** — no source re-tag, no cross-channel fan-out.

## 6. Layout

```
packaging/
  PACKAGING.md            # this file
  release.toml            # the upstream version and the apt version rule
  lib-files.txt           # the library ship rule (§10)
  dependencies.tsv        # the dependency table (§12)
  deb/                    # apt.lamco.ai: lamboot-tools, lamboot-migrate, lamboot-toolkit-pve
  debian-main/            # the Debian main source package (+ds repack, no prebuilt binaries)
  rpm/                    # lamboot-tools.spec (source), lamboot-tools-bin.spec (prebuilt),
                          # lamboot-migrate-standalone.spec
  aur/lamboot-tools-bin/  # PKGBUILD, .SRCINFO (made by publish/release-version.py), .install
  copr/                   # project files, create-projects.sh, make-srpms.sh (Copr is on standby)
  ppa/                    # the staged Ubuntu source package script
  homebrew/               # the staged formula
.copr/Makefile            # for the tag-triggered Copr rebuild that follows the first build
```

Every channel installs with the tarball's own `make install`, so what the
Makefile ships is what every package ships.

## 7. Two rpm specs (intentional)

`lamboot-tools.spec` is the **build-from-source** spec for Copr. Its Source0 is
the signed release tarball (not GitHub's generated archive), it runs
`make build` and `make man`, installs with `%make_install`, and installs the
arch binaries from `vendor/`. The first Copr builds are source RPM uploads
(`copr/make-srpms.sh`); the tag-triggered rebuild follows.

`lamboot-tools-bin.spec` is the **prebuilt-repackage** spec for OBS. Its
`%build`, `%install`, `%files` and scriptlets are the same text as the source
spec's, which `tests/packaging-rpm.bats` requires, so both give the same four
packages (`lamboot-tools`, `lamboot-tools-firmware`, `lamboot-migrate`,
`lamboot-toolkit-pve`). It differs in keeping the vendored binaries out of the
strip scripts, so their bytes match `vendor/BINARY-PROVENANCE.txt`, and in
having no `%check`.

`lamboot-migrate` is a standalone package carrying the single-file form of the
tool, which needs no other toolkit file; `lamboot-tools` recommends it.
`lamboot-migrate-standalone.spec` builds the same tool from the standalone
tarball.

## 8. dev vs lamco-admin

- **dev (`lamboot-tools-dev/packaging/`):** the metadata — single source of truth.
- **lamco-admin (`pipelines/lamboot-tools/`):** orchestration only — per-channel
  build+publish scripts that consume `packaging/<channel>/`, render
  version/checksum, push to the channel; plus the live channel tracker. No
  metadata is duplicated there.
- Public channels (apt repo, AUR git, Copr, OBS) receive contents **only** via
  those scripts. No hand-edits to any public channel. Every publish is
  per-action approval-gated.

## 9. lamboot and lamboot-tools

Two independent packages, **never combined**, versioned on their own cadence
(lamboot `0.15.2`, lamboot-tools `0.8.0`). They co-reside on self-hosted
channels (apt.lamco.ai pool, OBS project, AUR) but are distinct packages. They
diverge most on archive eligibility: lamboot's source can (eventually) build in
Debian/Fedora, while lamboot-tools cannot enter those archives until its bundled
components are open-sourced + packaged separately (§2).

## 10. The library ship rule

Every file in `lib/` is named in `packaging/lib-files.txt` as `ship` (installed
in the library directory) or `noship` (with a reason). The Makefile, the RPM
`%files` (one entry for the library directory), the deb installs and
`scripts/install-pve` read it or install the whole directory, and
`tests/packaging-ship-rule.bats` fails for a file in neither list. A new
library file costs one line. `scripts/inline-tool` reads each tool's
`source_lib_file NAME` calls, so a single-file tool carries what it loads.

## 11. Units, examples and the inspect alternative

- `systemd/*.service`, `.timer` and `.path` install to the unit directory.
  `lamboot-inspect.service` is enabled by every package (Debian
  `dh_installsystemd`, RPM and Arch preset or script, and `make install` when it
  runs as root on a running systemd). It does nothing on a host with no LamBoot
  trust log, and it is skipped, not failed, where `/usr/bin/lamboot-inspect`
  is absent (Debian main leaves the tool out).
- `contrib/` installs to `/usr/share/doc/lamboot-tools/examples/` and is never
  enabled by an install. `contrib/kernel-hooks/` is the exception: its scripts
  are program data that `lamboot-uki-build install-hook` copies into the
  system, so they install to `/usr/share/lamboot-tools/kernel-hooks/` (`HOOKDIR`)
  with their execute bits, and the installed tool's default `--hook-dir` is set
  to that path at install time, as the library path is.
- `policy-default.toml` (the table `lamboot-doctor` won't act without) and the
  findings pages `docs/findings/*.md` (what `explain` prints) install to
  `/usr/share/lamboot-tools/`, under any prefix, and the installed tools' paths
  are set to it at install time. The release tarball carries both.
  `tests/packaging-staged-run.bats` runs a staged install with the checkout out
  of sight, so a file the tools read and no install writes fails there.
- `lamboot-inspect` is installed under the library directory and registered
  through `update-alternatives` (`INSPECT_MODE=alternatives`), because LamBoot's
  own package ships the same tool.

## 12. The dependency table

`packaging/dependencies.tsv` is the one table. `tests/packaging-deps.bats`
holds the apt, Debian, RPM and Arch declarations to it. The tools fail with an
install hint when a program is missing, so everything but python3, awk,
efibootmgr and dosfstools is a Recommends (an optdepends on Arch). The tools use
nothing only gawk has (`tests/suite-awk-portability.bats` holds them to it), so
any awk serves: the deb packages declare none (mawk is priority required on
Debian and Ubuntu), the RPMs require the file `/usr/bin/awk`, and Arch depends
on `awk`. LamBoot is
suggested at the range the tools were tested against, 0.16.0 and later, and
never required. On Debian 13, `virt-fw-vars` is 24.11 from
`python3-virt-firmware`; a tool that needs a newer one says so and names
`pip install virt-firmware` in a virtual environment.

## 13. The Proxmox companion

- **Documented route:** the `lamboot-toolkit-pve` package from apt.lamco.ai
  (`apt install lamboot-toolkit-pve`). It depends on `lamboot-tools` and
  what a Proxmox VE 9 node already has (Perl, Python 3.13 with `tomllib`), and
  recommends `python3-virt-firmware` and `bubblewrap` (the offline repair
  sandbox, which a stock node lacks).
- **A host with the tarball and no `make`:** a stock Proxmox node has no `make`
  or compiler. `scripts/install-pve` needs only `sh`, `sed`, `awk` and
  `install`. Unpack the release tarball and run `sudo scripts/install-pve`
  (`PREFIX=/usr` for the packages' layout). It installs the five tools, the
  library they source, their man pages, the monitor units, the hookscript, a
  tmpfiles.d snippet and the samples, and `scripts/install-pve uninstall`
  removes exactly that. A host with neither `make` nor the apt source needs only
  the tarball and its signature, checked with `gpg --verify` on any machine.
  Nothing else is downloaded.
- **The monitor's directories:** the monitor unit sends its output to
  `/var/log/lamboot/fleet.jsonl` and failed with 209/STDOUT when the directory
  didn't exist. The packages install `lamboot-toolkit-pve.conf` for
  `systemd-tmpfiles` (it makes `/var/log/lamboot` and `/var/lib/lamboot`) and
  run it in their scripts. The unit should also set `LogsDirectory=lamboot` and
  `StateDirectory=lamboot-monitor`, which makes it correct without the package,
  and the source already has that change on its monitor branch. Both hold at
  once.
- The hookscript is installed at `/usr/share/lamboot-toolkit-pve/` and must be
  copied to a snippets storage (Proxmox accepts only a volume id such as
  `local:snippets/lamboot-hookscript.pl`).

## 14. Channels

| Channel | Source | Packages |
|---|---|---|
| GitHub release | `publish/build-tarball.sh`, `publish/build-standalone-migrate.sh` | the signed tarballs (byte-identical for the same tree) |
| apt.lamco.ai | `deb/`, from the tarball | `lamboot-tools` (amd64, arm64), `lamboot-migrate`, `lamboot-toolkit-pve`, version `X.Y.Z+lamco1-1` |
| Debian main | `debian-main/`, the `+ds` repack | `lamboot-tools` (`all`); no capcheck, reader, inspect or Proxmox tools |
| OBS | `rpm/lamboot-tools-bin.spec`, the standalone spec | the four RPMs |
| Copr (standby) | `rpm/lamboot-tools.spec`, the standalone spec; `copr/` | the same, as `@lamco/lamboot-tools` and `@lamco/lamboot-migrate` |
| AUR | `aur/lamboot-tools-bin` | one package, x86_64 and aarch64 |
| PPA, Homebrew | `ppa/`, `homebrew/` | staged; a public step each |

The apt version carries `+lamco1` because Debian's `X.Y.Z+ds-N` sorts above a
plain `X.Y.Z-1`, and a host with both sources would install Debian's package,
which has no capcheck, reader or inspect.
`publish/release-version.py` writes and checks every version site.
