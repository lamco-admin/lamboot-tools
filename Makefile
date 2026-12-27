# lamboot-tools — build and install
#
# Governed by SPEC-LAMBOOT-TOOLKIT-V1.md §6.2 + §7.2.
#
# Two install forms:
#
#   make install           Sourced form: tools source /usr/lib/lamboot-tools/lib.sh
#                          Used by distro packages (Copr, PPA)
#
#   make install-inlined   Inlined form: library concatenated into each tool
#                          Used by tarball, curl-pipe, rescue-media deployment
#
# Every tool has both forms. Inlined is tested identically to sourced in CI.
#
# Every install target has an exact inverse: uninstall removes what install,
# install-inlined and install-firmware added, and uninstall-pve removes what
# install-pve added (uninstall runs it too). tests/packaging-install.bats
# stages an install, uninstalls it and requires an empty tree.

PREFIX      ?= /usr/local
BINDIR      ?= $(PREFIX)/bin
LIBDIR      ?= $(PREFIX)/lib/lamboot-tools
MANDIR      ?= $(PREFIX)/share/man
DOCDIR      ?= $(PREFIX)/share/doc/lamboot-tools
SHAREDIR    ?= $(PREFIX)/share/lamboot-tools
# The kernel-update hook scripts install-hook copies into /etc: program data the
# tool reads at run time, so not under DOCDIR.
HOOKDIR     ?= $(SHAREDIR)/kernel-hooks
# The data files the tools read at run time. The tools name them under
# /usr/share/lamboot-tools; an install for another prefix rewrites the name.
POLICY_FILE  = $(SHAREDIR)/policy-default.toml
FINDINGSDIR  = $(SHAREDIR)/findings
DATA_SUBST   = -e 's|/usr/share/lamboot-tools/policy-default\.toml|$(POLICY_FILE)|g' \
    -e 's|LAMBOOT_FINDINGS_DIR:-/usr/share/lamboot-tools/findings|LAMBOOT_FINDINGS_DIR:-$(FINDINGSDIR)|g'
UNITDIR     ?= $(PREFIX)/lib/systemd/system
PVE_DOCDIR  ?= $(PREFIX)/share/doc/lamboot-toolkit-pve
PVE_DATADIR ?= $(PREFIX)/share/lamboot-toolkit-pve
# /etc for the system prefixes, inside the prefix for any other, so an install
# into a scratch prefix never writes to the real /etc.
SYSCONFDIR  ?= $(if $(filter /usr /usr/local,$(PREFIX)),/etc,$(PREFIX)/etc)
TMPFILESDIR ?= $(PREFIX)/lib/tmpfiles.d
DESTDIR     ?=

BUILD_DIR   ?= build
SOURCED_DIR = $(BUILD_DIR)/sourced
INLINED_DIR = $(BUILD_DIR)/inlined

# The library files that ship are the "ship" lines of packaging/lib-files.txt.
# A file added to lib/ needs one line there and nothing here;
# tests/packaging-ship-rule.bats fails for a file in neither list.
LIB_LIST    = packaging/lib-files.txt
ifeq ($(wildcard $(LIB_LIST)),)
$(error $(LIB_LIST) is missing: the install cannot tell which library files ship)
endif
LIB_SHIP    = $(shell awk '$$1 == "ship" { print $$2 }' $(LIB_LIST))
LIB_FILES   = $(addprefix lib/,$(LIB_SHIP))

# systemd units shipped by the toolkit: every unit in systemd/ (the inspect
# verdict service) goes to UNITDIR, and every one is enabled by `make install`
# when it runs as root on a systemd host with no DESTDIR (packages enable their
# own units through their maintainer scripts). ENABLE_UNITS=0 turns that off.
UNIT_FILES  = $(notdir $(wildcard systemd/*.service systemd/*.timer systemd/*.path))
ENABLE_UNITS ?= 1

# lamboot-inspect and its man page. A distro package installs them as
# "alternatives" because LamBoot's own package ships the same tool and neither
# owns /usr/bin/lamboot-inspect; a tarball install links it directly.
#   direct         BINDIR/lamboot-inspect -> LIBDIR/lamboot-inspect, man page in MANDIR
#   alternatives   neither; lamboot-inspect-alternative and a gzipped page go in LIBDIR
INSPECT_MODE ?= direct

CORE_TOOLS = \
    lamboot-diagnose \
    lamboot-esp \
    lamboot-backup \
    lamboot-repair \
    lamboot-migrate \
    lamboot-doctor \
    lamboot-toolkit \
    lamboot-uki-build \
    lamboot-signing-keys

# lamboot-inspect is mirrored at release-build time from LamBoot's tools/;
# not built from sources in this repo.

# PVE companion tools — live under pve/tools/ in this repo.
# Built from the same source tree; ship as the lamboot-toolkit-pve package
# (see packaging/rpm/lamboot-tools.spec and packaging/deb).
PVE_TOOLS = \
    lamboot-pve-setup \
    lamboot-pve-fleet \
    lamboot-pve-migrate
# lamboot-pve-monitor + lamboot-pve-ovmf-vars are mirrored from LamBoot
# (see publish/mirror-pve-from-lamboot-dev.sh)
PVE_MIRRORED_TOOLS = \
    lamboot-pve-monitor \
    lamboot-pve-ovmf-vars

# Toolkit-native Python tools (live under tools/). Excluded from CORE_TOOLS
# because the inlined-build + shellcheck loops are bash-only; they carry their
# own man rules below. registry-to-man detects the python shebang and extracts
# the registry via --dump-registry instead of
# sourcing. lamboot-inspect is Python too but its source + registry-generated man
# page are mirrored in from LamBoot (its canonical home) at release time, not
# built here — see publish/mirror-from-lamboot-dev.sh.
PYTHON_TOOLS = \
    lamboot-nvram

# Vendored Rust component binaries (federation phase 1 — see ROADMAP.md).
# Source lives in the sibling repos lamco-admin/lamboot-{capcheck,reader};
# their prebuilt static-musl binaries are vendored under vendor/bin/<arch>/
# by publish/vendor-binaries.sh and shipped inside the release. The shell
# suite consumes lamboot-capcheck at runtime via lib/lamboot-capcheck-bridge.sh
# (PATH lookup); lamboot-reader ships as a standalone CLI.
FIRMWARE_BINS    = lamboot-capcheck lamboot-reader
VENDOR_BIN_DIR   = vendor/bin
VENDOR_NOTICES   = vendor/notices
# Host arch → vendor/bin subdirectory. Override for cross-packaging.
VENDOR_ARCH     ?= $(shell uname -m)
# Set INSTALL_FIRMWARE=0 to install the shell suite without the binaries
# (e.g. an RPM that packages them in a separate arch-specific subpackage).
INSTALL_FIRMWARE ?= 1

INSTALL ?= install

# -e: the recipes are loops over files, and without it a loop's status is its
# last command's, so a file that couldn't be written didn't stop the install.
.SHELLFLAGS := -ec

.PHONY: FORCE all build build-sourced build-inlined install install-inlined install-lib \
        install-tools-sourced install-tools-inlined install-common \
        install-firmware install-pve disarm-removal uninstall uninstall-pve vendor clean \
        test test-integration test-pve test-all test-full lint help man \
        mirror-lamboot-dev mirror-pve fleet-test fixtures

all: build

help:
	@echo "lamboot-tools Makefile targets:"
	@echo "  build              Build both sourced and inlined forms (core)"
	@echo "  build-sourced      Build tools that source the library at runtime"
	@echo "  build-inlined      Build tools with the library concatenated"
	@echo "  install            Install sourced form (distro-package target)"
	@echo "  install-inlined    Install inlined form (tarball target)"
	@echo "  install-pve        Install PVE companion tools, library, units and samples (needs no make: scripts/install-pve)"
	@echo "  uninstall          Remove everything install, install-inlined and install-pve added"
	@echo "  uninstall-pve      Remove only what install-pve added"
	@echo "  test               Run the bats-core test suite"
	@echo "  lint               Run shellcheck on every bash file"
	@echo "  clean              Remove build/ artifacts"
	@echo "  mirror-lamboot-dev Run publish/mirror-from-lamboot-dev.sh"
	@echo "  mirror-pve         Run publish/mirror-pve-from-lamboot-dev.sh"
	@echo "  man                Regenerate man pages from help registry"
	@echo "  test               Run core bats CLI tests (fast, no fixtures)"
	@echo "  test-integration   Run integration tests (requires fixtures + root)"
	@echo "  test-pve           Run PVE companion bats tests"
	@echo "  test-all           Run all three test suites"
	@echo "  test-full          Run bats, pve bats, pytest and verify-claims in parallel with timeouts (scripts/run-all-tests.sh; ARGS= passes options)"
	@echo "  fixtures           Download fixture disk images"
	@echo "  fleet-test         Run Tier 1 fleet test (requires Proxmox host)"
	@echo "  vendor             Build + vendor sibling Rust binaries into vendor/"
	@echo "  install-firmware   Install vendored binaries for the host arch"
	@echo ""
	@echo "Install variables: PREFIX BINDIR LIBDIR MANDIR DOCDIR HOOKDIR UNITDIR DESTDIR"
	@echo "  INSPECT_MODE=direct|alternatives  ENABLE_UNITS=1|0  INSTALL_FIRMWARE=1|0"

build: build-sourced build-inlined

build-sourced: $(SOURCED_DIR)/.stamp

# The sourced tools carry LIBDIR and HOOKDIR, so a build for another prefix is
# a different build: .libdir changes only when one of them or SHAREDIR does, and the stamps
# follow it.
$(SOURCED_DIR)/.libdir: FORCE
	@mkdir -p $(SOURCED_DIR)
	@[ "$$(cat $@ 2>/dev/null)" = "$(LIBDIR) $(SHAREDIR) $(HOOKDIR)" ] || echo "$(LIBDIR) $(SHAREDIR) $(HOOKDIR)" > $@

FORCE:

$(SOURCED_DIR)/.stamp: $(SOURCED_DIR)/.libdir $(LIB_FILES) $(foreach t,$(CORE_TOOLS),tools/$(t)) Makefile
	@mkdir -p $(SOURCED_DIR)
	@# Patch the hardcoded `LAMBOOT_LIB_DIR:-/usr/lib/lamboot-tools` default to
	@# the configured $(LIBDIR). When PREFIX=/usr (distro package) this is a
	@# no-op; when PREFIX=/usr/local (local make install) the tools correctly
	@# source the lib we actually installed, instead of silently loading a
	@# stale `/usr/lib/lamboot-tools/` left over from a prior install.
	@for tool in $(CORE_TOOLS); do \
	    if [ -f tools/$$tool ]; then \
	        sed -e 's|LAMBOOT_LIB_DIR:-/usr/lib/lamboot-tools|LAMBOOT_LIB_DIR:-$(LIBDIR)|g' $(DATA_SUBST) \
	            -e 's|^UKI_HOOK_SRC_DEFAULT=/usr/share/lamboot-tools/kernel-hooks$$|UKI_HOOK_SRC_DEFAULT=$(HOOKDIR)|' \
	            tools/$$tool > $(SOURCED_DIR)/$$tool; \
	        chmod +x $(SOURCED_DIR)/$$tool; \
	    fi; \
	done
	@touch $@

build-inlined: $(INLINED_DIR)/.stamp

$(INLINED_DIR)/.stamp: $(SOURCED_DIR)/.libdir $(LIB_FILES) $(foreach t,$(CORE_TOOLS),tools/$(t)) scripts/inline-tool Makefile
	@mkdir -p $(INLINED_DIR)
	@for tool in $(CORE_TOOLS); do \
	    if [ -f tools/$$tool ]; then \
	        ./scripts/inline-tool tools/$$tool > $(INLINED_DIR)/$$tool.raw || exit 1; \
	        sed -e 's|LAMBOOT_LIB_DIR:-/usr/lib/lamboot-tools|LAMBOOT_LIB_DIR:-$(LIBDIR)|g' $(DATA_SUBST) \
	            -e 's|^UKI_HOOK_SRC_DEFAULT=/usr/share/lamboot-tools/kernel-hooks$$|UKI_HOOK_SRC_DEFAULT=$(HOOKDIR)|' \
	            $(INLINED_DIR)/$$tool.raw > $(INLINED_DIR)/$$tool; \
	        rm -f $(INLINED_DIR)/$$tool.raw; \
	        chmod +x $(INLINED_DIR)/$$tool; \
	    fi; \
	done
	@touch $@

install: install-tools-sourced install-common

install-inlined: install-tools-inlined install-common

install-lib:
	$(INSTALL) -d $(DESTDIR)$(LIBDIR)
	@# The library files that source a sibling (source_lib_file) carry the same
	@# default directory the tools do, so they get the same substitution.
	@# They go through a file and not /dev/stdin: uutils install (Ubuntu 26.04)
	@# can't copy /dev/stdin over a file that exists, as in an upgrade.
	@t=$$(mktemp); trap 'rm -f "$$t"' EXIT; \
	for lib in $(LIB_FILES); do \
	    case "$$lib" in *.py) mode=755 ;; *) mode=644 ;; esac; \
	    sed 's|LAMBOOT_LIB_DIR:-/usr/lib/lamboot-tools|LAMBOOT_LIB_DIR:-$(LIBDIR)|g' $$lib > "$$t"; \
	    $(INSTALL) -m $$mode "$$t" $(DESTDIR)$(LIBDIR)/$$(basename $$lib); \
	    echo "  installed $(LIBDIR)/$$(basename $$lib)"; \
	done

install-tools-sourced: build-sourced install-lib
	$(INSTALL) -d $(DESTDIR)$(BINDIR)
	@for tool in $(CORE_TOOLS); do \
	    if [ -f $(SOURCED_DIR)/$$tool ]; then \
	        $(INSTALL) -m 755 $(SOURCED_DIR)/$$tool $(DESTDIR)$(BINDIR)/$$tool; \
	        echo "  installed $(BINDIR)/$$tool"; \
	    fi; \
	done

# An inlined tool carries the shell library in itself. The library directory is
# still installed: `lamboot-toolkit verify`, the finding-family table, the
# offline repair helpers and the Python tools' version all read from it.
install-tools-inlined: build-inlined install-lib
	$(INSTALL) -d $(DESTDIR)$(BINDIR)
	@for tool in $(CORE_TOOLS); do \
	    if [ -f $(INLINED_DIR)/$$tool ]; then \
	        $(INSTALL) -m 755 $(INLINED_DIR)/$$tool $(DESTDIR)$(BINDIR)/$$tool; \
	        echo "  installed (inlined) $(BINDIR)/$$tool"; \
	    fi; \
	done

# Everything both forms share: the Python tools and their packages, the man
# pages, the documents, the examples, the units and the vendored binaries.
install-common:
	$(INSTALL) -d $(DESTDIR)$(MANDIR)/man1
	$(INSTALL) -d $(DESTDIR)$(MANDIR)/man5
	$(INSTALL) -d $(DESTDIR)$(MANDIR)/man7
	$(INSTALL) -d $(DESTDIR)$(DOCDIR)
	@# lamboot-inspect is a Python script + sibling lamboot_inspect/ package,
	@# mirrored from LamBoot. Its _bootstrap() adds
	@# dirname(realpath(__file__)) to sys.path, so both must live in the same
	@# directory: install to $(LIBDIR) and link $(BINDIR)/lamboot-inspect
	@# (INSPECT_MODE=direct) or leave the link to update-alternatives.
	@if [ -f tools/lamboot-inspect ]; then \
	    $(INSTALL) -d $(DESTDIR)$(LIBDIR); \
	    $(INSTALL) -m 755 tools/lamboot-inspect $(DESTDIR)$(LIBDIR)/lamboot-inspect; \
	    if [ "$(INSPECT_MODE)" = direct ]; then \
	        $(INSTALL) -d $(DESTDIR)$(BINDIR); \
	        ln -sfn $$(realpath -m --relative-to=$(BINDIR) $(LIBDIR)/lamboot-inspect) $(DESTDIR)$(BINDIR)/lamboot-inspect; \
	        echo "  installed $(BINDIR)/lamboot-inspect -> $(LIBDIR)/lamboot-inspect"; \
	    fi; \
	fi
	@if [ -d tools/lamboot_inspect ]; then \
	    $(INSTALL) -d $(DESTDIR)$(LIBDIR); \
	    cp -a --no-preserve=ownership tools/lamboot_inspect $(DESTDIR)$(LIBDIR)/; \
	    find $(DESTDIR)$(LIBDIR)/lamboot_inspect -name __pycache__ -type d -prune -exec rm -r {} + 2>/dev/null || true; \
	    find $(DESTDIR)$(LIBDIR)/lamboot_inspect -type f -exec chmod 644 {} +; \
	    find $(DESTDIR)$(LIBDIR)/lamboot_inspect -type d -exec chmod 755 {} +; \
	    echo "  installed $(LIBDIR)/lamboot_inspect/"; \
	fi
	@if [ "$(INSPECT_MODE)" = alternatives ] && [ -f tools/lamboot-inspect-alternative ]; then \
	    $(INSTALL) -d $(DESTDIR)$(LIBDIR)/man; \
	    $(INSTALL) -m 755 tools/lamboot-inspect-alternative $(DESTDIR)$(LIBDIR)/lamboot-inspect-alternative; \
	    gzip -9n -c man/lamboot-inspect.1 > $(DESTDIR)$(LIBDIR)/man/lamboot-inspect.1.gz; \
	    chmod 644 $(DESTDIR)$(LIBDIR)/man/lamboot-inspect.1.gz; \
	    echo "  installed $(LIBDIR)/lamboot-inspect-alternative"; \
	fi
	@# lamboot-nvram is laid out the same way: its script finds the sibling
	@# lamboot_nvram/ package through realpath. lamboot_toolkit/ is the shared
	@# Python package both Python tools import.
	@for tool in $(PYTHON_TOOLS); do \
	    pkg=$$(echo $$tool | tr - _); \
	    [ -f tools/$$tool ] && [ -d tools/$$pkg ] || continue; \
	    $(INSTALL) -d $(DESTDIR)$(BINDIR) $(DESTDIR)$(LIBDIR); \
	    $(INSTALL) -m 755 tools/$$tool $(DESTDIR)$(LIBDIR)/$$tool; \
	    cp -a --no-preserve=ownership tools/$$pkg tools/lamboot_toolkit $(DESTDIR)$(LIBDIR)/; \
	    find $(DESTDIR)$(LIBDIR)/lamboot_toolkit -name __pycache__ -type d -prune -exec rm -r {} + 2>/dev/null || true; \
	    find $(DESTDIR)$(LIBDIR)/lamboot_toolkit -type f -exec chmod 644 {} +; \
	    find $(DESTDIR)$(LIBDIR)/lamboot_toolkit -type d -exec chmod 755 {} +; \
	    find $(DESTDIR)$(LIBDIR)/$$pkg -name __pycache__ -type d -prune -exec rm -r {} + 2>/dev/null || true; \
	    find $(DESTDIR)$(LIBDIR)/$$pkg -type f -exec chmod 644 {} +; \
	    find $(DESTDIR)$(LIBDIR)/$$pkg -type d -exec chmod 755 {} +; \
	    ln -sfn $$(realpath -m --relative-to=$(BINDIR) $(LIBDIR)/$$tool) $(DESTDIR)$(BINDIR)/$$tool; \
	    echo "  installed $(BINDIR)/$$tool -> $(LIBDIR)/$$tool"; \
	done
	@# The pve pages belong to install-pve; the inspect page is an alternative
	@# in a package install.
	@for page in man/*.1; do \
	    [ -f $$page ] || continue; \
	    case "$$(basename $$page)" in \
	        lamboot-pve-*) continue ;; \
	        lamboot-inspect.1) [ "$(INSPECT_MODE)" = direct ] || continue ;; \
	    esac; \
	    $(INSTALL) -m 644 $$page $(DESTDIR)$(MANDIR)/man1/; \
	done
	@for page in man/*.5; do \
	    [ -f $$page ] || continue; \
	    $(INSTALL) -m 644 $$page $(DESTDIR)$(MANDIR)/man5/; \
	done
	@for page in man/*.7; do \
	    [ -f $$page ] || continue; \
	    $(INSTALL) -m 644 $$page $(DESTDIR)$(MANDIR)/man7/; \
	done
	@for doc in CHANGELOG.md README.md LICENSE-MIT LICENSE-APACHE; do \
	    [ -f $$doc ] && $(INSTALL) -m 644 $$doc $(DESTDIR)$(DOCDIR)/; \
	done; true
	@# Without the policy table the doctor refuses to act.
	$(INSTALL) -d $(DESTDIR)$(SHAREDIR)
	$(INSTALL) -m 644 policy-default.toml $(DESTDIR)$(POLICY_FILE)
	@# The pages `explain` prints.
	$(INSTALL) -d $(DESTDIR)$(FINDINGSDIR)
	@$(INSTALL) -m 644 docs/findings/*.md $(DESTDIR)$(FINDINGSDIR)/
	@# contrib/ holds samples (timers, kernel hooks); they're examples, never
	@# enabled or run by an install.
	@if [ -d contrib ]; then \
	    $(INSTALL) -d $(DESTDIR)$(DOCDIR)/examples; \
	    cp -a --no-preserve=ownership contrib/. $(DESTDIR)$(DOCDIR)/examples/; \
	    rm -rf $(DESTDIR)$(DOCDIR)/examples/kernel-hooks; \
	    find $(DESTDIR)$(DOCDIR)/examples -type f -exec chmod u=rw,go=r {} +; \
	    find $(DESTDIR)$(DOCDIR)/examples -type d -exec chmod 755 {} +; \
	    for f in $(DESTDIR)$(DOCDIR)/examples/systemd/*.service; do \
	        sed 's|/usr/bin/lamboot-|$(BINDIR)/lamboot-|g' "$$f" >"$$f.new" && cat "$$f.new" >"$$f" && rm -f "$$f.new"; \
	    done; \
	fi
	@# The hook scripts keep their execute bits: install-hook copies them into
	@# the system's hook directories.
	@if [ -d contrib/kernel-hooks ]; then \
	    $(INSTALL) -d $(DESTDIR)$(HOOKDIR); \
	    cp -a --no-preserve=ownership contrib/kernel-hooks/. $(DESTDIR)$(HOOKDIR)/; \
	    find $(DESTDIR)$(HOOKDIR) -type f -exec chmod go-w {} +; \
	    find $(DESTDIR)$(HOOKDIR) -type d -exec chmod 755 {} +; \
	    echo "  installed $(HOOKDIR)/"; \
	fi
	@if [ -n "$(UNIT_FILES)" ]; then \
	    $(INSTALL) -d $(DESTDIR)$(UNITDIR); \
	    t=$$(mktemp); trap 'rm -f "$$t"' EXIT; \
	    for u in $(UNIT_FILES); do \
	        sed 's|/usr/bin/lamboot-|$(BINDIR)/lamboot-|g' systemd/$$u > "$$t"; \
	        $(INSTALL) -m 644 "$$t" $(DESTDIR)$(UNITDIR)/$$u; \
	        echo "  installed $(UNITDIR)/$$u"; \
	    done; \
	    if [ -z "$(DESTDIR)" ] && [ "$(ENABLE_UNITS)" != 0 ]; then \
	        scripts/enable-units enable $(UNIT_FILES); \
	    fi; \
	fi
	@$(MAKE) --no-print-directory install-firmware
	@[ -n "$(DESTDIR)" ] || scripts/warn-other-copies.sh $(BINDIR)

# Install the vendored static binaries for the host arch (or $(VENDOR_ARCH)).
# Best-effort: silently skipped when INSTALL_FIRMWARE=0 or no binary is
# vendored for the arch, so a source-only checkout still installs cleanly.
install-firmware:
	@if [ "$(INSTALL_FIRMWARE)" != "0" ] && [ -d "$(VENDOR_BIN_DIR)/$(VENDOR_ARCH)" ]; then \
	    $(INSTALL) -d $(DESTDIR)$(BINDIR); \
	    for b in $(FIRMWARE_BINS); do \
	        if [ -f "$(VENDOR_BIN_DIR)/$(VENDOR_ARCH)/$$b" ]; then \
	            $(INSTALL) -m 755 "$(VENDOR_BIN_DIR)/$(VENDOR_ARCH)/$$b" $(DESTDIR)$(BINDIR)/$$b; \
	            echo "  installed (firmware/$(VENDOR_ARCH)) $(BINDIR)/$$b"; \
	        fi; \
	    done; \
	    if [ -d "$(VENDOR_NOTICES)" ]; then \
	        $(INSTALL) -d $(DESTDIR)$(DOCDIR); \
	        for n in $(VENDOR_NOTICES)/*.md; do \
	            [ -f "$$n" ] && $(INSTALL) -m 644 "$$n" $(DESTDIR)$(DOCDIR)/$$(basename $$n); \
	        done; \
	    fi; \
	    if [ -f vendor/BINARY-PROVENANCE.txt ]; then \
	        $(INSTALL) -m 644 vendor/BINARY-PROVENANCE.txt $(DESTDIR)$(DOCDIR)/BINARY-PROVENANCE.txt; \
	    fi; \
	else \
	    echo "  firmware install skipped (INSTALL_FIRMWARE=$(INSTALL_FIRMWARE), arch $(VENDOR_ARCH))"; \
	fi

# An armed GRUB removal runs lamboot-migrate at the next boot: uninstalling
# that copy cancels it, which removes nothing from the system.
GRUB_ARMED ?= /var/lib/lamboot-tools/remove-grub.armed.json
disarm-removal:
	@if [ -z "$(DESTDIR)" ] && [ -f "$(GRUB_ARMED)" ] && grep -qF '"$(BINDIR)/lamboot-migrate"' "$(GRUB_ARMED)"; then \
	    "$(BINDIR)/lamboot-migrate" remove-grub --disarm || \
	        echo "warning: the armed GRUB removal could not be canceled; remove $(GRUB_ARMED)" >&2; \
	fi

ENTRY_ARMED ?= /var/lib/lamboot-tools/boot-entry.armed
disarm-entry:
	@if [ -z "$(DESTDIR)" ] && [ -f "$(ENTRY_ARMED)" ] && grep -qx 'tool $(BINDIR)/lamboot-migrate' "$(ENTRY_ARMED)"; then \
	    "$(BINDIR)/lamboot-migrate" boot-entry-armed --disarm || \
	        echo "warning: the automatic boot entry could not be canceled; remove $(ENTRY_ARMED)" >&2; \
	fi

uninstall: disarm-removal disarm-entry uninstall-pve
	@if [ -z "$(DESTDIR)" ] && [ "$(ENABLE_UNITS)" != 0 ]; then \
	    scripts/enable-units disable $(UNIT_FILES); \
	fi
	@for u in $(UNIT_FILES); do \
	    rm -f $(DESTDIR)$(UNITDIR)/$$u; \
	    echo "  removed $(UNITDIR)/$$u"; \
	done
	@for tool in $(CORE_TOOLS); do \
	    rm -f $(DESTDIR)$(BINDIR)/$$tool; \
	    echo "  removed $(BINDIR)/$$tool"; \
	done
	@for b in $(FIRMWARE_BINS); do \
	    rm -f $(DESTDIR)$(BINDIR)/$$b; \
	    echo "  removed $(BINDIR)/$$b"; \
	done
	@rm -f $(DESTDIR)$(BINDIR)/lamboot-inspect
	@for tool in $(PYTHON_TOOLS); do \
	    rm -f $(DESTDIR)$(BINDIR)/$$tool; \
	    echo "  removed $(BINDIR)/$$tool"; \
	done
	@# Everything under LIBDIR is this package's: the library files (shipped
	@# or not, so a list that changed since the install still cleans up), the
	@# Python tools and packages, the alternatives helper and its page.
	@rm -rf $(DESTDIR)$(LIBDIR)
	@for page in man/*.1 man/*.5 man/*.7; do \
	    [ -f $$page ] || continue; \
	    rm -f $(DESTDIR)$(MANDIR)/man1/$$(basename $$page); \
	    rm -f $(DESTDIR)$(MANDIR)/man5/$$(basename $$page); \
	    rm -f $(DESTDIR)$(MANDIR)/man7/$$(basename $$page); \
	done
	@rm -rf $(DESTDIR)$(DOCDIR) $(DESTDIR)$(HOOKDIR) $(DESTDIR)$(FINDINGSDIR)
	@rm -f $(DESTDIR)$(POLICY_FILE)
	@rmdir $(DESTDIR)$(SHAREDIR) 2>/dev/null || true
	@rmdir $(DESTDIR)$(UNITDIR) 2>/dev/null || true

test:
	@if command -v bats >/dev/null 2>&1; then \
	    bats tests/*.bats; \
	else \
	    echo "bats not installed; install bats-core to run tests" >&2; \
	    exit 1; \
	fi

test-integration:
	@if command -v bats >/dev/null 2>&1; then \
	    bats tests/integration/*.bats; \
	else \
	    echo "bats not installed" >&2; \
	    exit 1; \
	fi

test-pve:
	@if command -v bats >/dev/null 2>&1; then \
	    bats pve/tests/*.bats; \
	else \
	    echo "bats not installed" >&2; \
	    exit 1; \
	fi

test-all: test test-integration test-pve
	@echo "  all test suites complete"

test-full:
	scripts/run-all-tests.sh $(ARGS)

fleet-test:
	scripts/fleet-test.sh

fixtures:
	tests/fixtures/download-fixtures.sh

# The same gate as CI: style findings are advisory, and a package build that
# has shellcheck runs this in its checks.
lint:
	@if ! command -v shellcheck >/dev/null 2>&1; then \
	    echo "shellcheck not installed" >&2; \
	    exit 1; \
	fi
	@failures=0; \
	for f in lib/*.sh tools/lamboot-* .githooks/pre-commit scripts/*; do \
	    [ -f "$$f" ] || continue; \
	    case "$$f" in *.py|*.pyc) continue ;; esac; \
	    if head -1 "$$f" | grep -qE '^#!.*(bash|sh)'; then \
	        if ! shellcheck --severity=warning --external-sources --exclude=SC1091,SC2034,SC2317 "$$f"; then \
	            failures=$$((failures + 1)); \
	        fi; \
	    fi; \
	done; \
	if [ $$failures -gt 0 ]; then \
	    echo "$$failures file(s) failed shellcheck" >&2; \
	    exit 1; \
	fi; \
	echo "  shellcheck clean"

# The Proxmox companion goes through scripts/install-pve, which needs only sh,
# sed, awk and install: a stock Proxmox VE node has no make, so the tarball
# install there runs the script directly, and this target can't drift from it.
# The units are installed, not enabled: monitoring is opt-in. PVE_WITH_LIB=0
# leaves the shared library to the lamboot-tools package.
PVE_WITH_LIB ?= 1
PVE_INSTALL_ENV = PREFIX='$(PREFIX)' BINDIR='$(BINDIR)' LIBDIR='$(LIBDIR)' \
    MANDIR='$(MANDIR)' UNITDIR='$(UNITDIR)' TMPFILESDIR='$(TMPFILESDIR)' \
    SYSCONFDIR='$(SYSCONFDIR)' PVE_DATADIR='$(PVE_DATADIR)' PVE_DOCDIR='$(PVE_DOCDIR)' \
    DESTDIR='$(DESTDIR)' PVE_WITH_LIB='$(PVE_WITH_LIB)' INSTALL='$(INSTALL)'

install-pve:
	@$(PVE_INSTALL_ENV) scripts/install-pve install

uninstall-pve:
	@$(PVE_INSTALL_ENV) scripts/install-pve uninstall

mirror-lamboot-dev:
	publish/mirror-from-lamboot-dev.sh

mirror-pve:
	publish/mirror-pve-from-lamboot-dev.sh

man: $(foreach t,$(CORE_TOOLS),man/$(t).1) $(foreach t,$(PVE_TOOLS),man/$(t).1) $(foreach t,$(PYTHON_TOOLS),man/$(t).1) man/lamboot-pve-monitor.1 man/lamboot-pve-ovmf-vars.1
	@echo "  man pages generated"

# Per-tool man generation rule
man/%.1: tools/% scripts/registry-to-man lib/lamboot-toolkit-help.sh
	@mkdir -p man
	@scripts/registry-to-man $< man/ >/dev/null
	@echo "  generated man/$$(basename $@)"

# PVE companion man generation
$(foreach t,$(PVE_TOOLS),man/$(t).1): man/%.1: pve/tools/% scripts/registry-to-man lib/lamboot-toolkit-help.sh
	@mkdir -p man
	@scripts/registry-to-man $< man/ >/dev/null
	@echo "  generated man/$$(basename $@)"

# The two mirrored pve tools carry their own registry code (registry-to-man
# reads it with --dump-registry=records), so their pages come from it like
# every other tool's. publish/mirror-pve-from-lamboot-dev.sh also makes them.
$(foreach t,$(PVE_MIRRORED_TOOLS),man/$(t).1): man/%.1: pve/tools/% scripts/registry-to-man
	@mkdir -p man
	@scripts/registry-to-man $< man/ >/dev/null
	@echo "  generated man/$$(basename $@)"

# Website doc generation retired. The detailed documentation lives in docs/ as
# standalone documents and is adapted to the website manually by the website
# manager (see pipelines/lamboot-tools/website/). man pages (above) remain the
# generated quick-reference; there is no site generator in this repo.

clean:
	rm -rf $(BUILD_DIR)
	@# Stale Rust target/ from the pre-extraction workspace era. Vendored
	@# binaries live under vendor/ (committed) and are NOT removed by clean.
	rm -rf target
	@# The test suites and the Debian build leave Python caches in the tree.
	rm -rf .pytest_cache tools/tests/.pytest_cache .benchmarks
	find . -name __pycache__ -type d -prune -exec rm -rf {} + 2>/dev/null || true

# ── Vendored Rust component binaries ──────────────────────────────────────
# The lamboot-capcheck and lamboot-reader binaries are built from their own
# sibling repositories (lamco-admin/lamboot-{capcheck,reader}) and vendored
# here as prebuilt static-musl binaries. The toolkit does not compile Rust:
#   publish/vendor-binaries.sh   (re)builds + refreshes vendor/bin/<arch>/
# The shell suite consumes lamboot-capcheck from PATH at runtime via
# lib/lamboot-capcheck-bridge.sh; lamboot-reader ships as a standalone CLI.
vendor:
	publish/vendor-binaries.sh
