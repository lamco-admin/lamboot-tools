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

PREFIX      ?= /usr/local
BINDIR      ?= $(PREFIX)/bin
LIBDIR      ?= $(PREFIX)/lib/lamboot-tools
MANDIR      ?= $(PREFIX)/share/man
DOCDIR      ?= $(PREFIX)/share/doc/lamboot-tools
DESTDIR     ?=

BUILD_DIR   = build
SOURCED_DIR = $(BUILD_DIR)/sourced
INLINED_DIR = $(BUILD_DIR)/inlined

LIB_FILES   = lib/lamboot-toolkit-lib.sh lib/lamboot-toolkit-help.sh lib/esp-deploy.sh
LIB_PY_FILES = lib/_nvram_set_first_boot.py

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

# lamboot-inspect is mirrored at release-build time from lamboot-dev/tools/;
# not built from sources in this repo.

# PVE companion tools — live under pve/tools/ in this repo.
# Built from the same source tree; ship as the lamboot-toolkit-pve RPM
# subpackage (see packaging/rpm/lamboot-tools.spec).
# Makefile-level install-pve target provided for dev-tree local installation.
PVE_TOOLS = \
    lamboot-pve-setup \
    lamboot-pve-fleet \
    lamboot-pve-migrate
# lamboot-pve-monitor + lamboot-pve-ovmf-vars are mirrored from lamboot-dev
# (see publish/mirror-pve-from-lamboot-dev.sh)

# Toolkit-native Python tools (live under tools/). Excluded from CORE_TOOLS
# because the inlined-build + shellcheck loops are bash-only; they carry their
# own man rules below. registry-to-man detects the python shebang and extracts
# the registry via --dump-registry instead of
# sourcing. lamboot-inspect is Python too but its source + registry-generated man
# page are mirrored in from lamboot-dev (its canonical home) at release time, not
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

.PHONY: all build build-sourced build-inlined install install-inlined \
        install-firmware uninstall vendor clean test lint help

all: build

help:
	@echo "lamboot-tools Makefile targets:"
	@echo "  build              Build both sourced and inlined forms (core)"
	@echo "  build-sourced      Build tools that source the library at runtime"
	@echo "  build-inlined      Build tools with the library concatenated"
	@echo "  install            Install sourced form (distro-package target)"
	@echo "  install-inlined    Install inlined form (tarball target)"
	@echo "  install-pve        Install PVE companion tools (dev-tree local)"
	@echo "  uninstall          Remove every installed artifact"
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
	@echo "  fixtures           Download fixture disk images"
	@echo "  fleet-test         Run Tier 1 fleet test (requires Proxmox host)"
	@echo "  vendor             Build + vendor sibling Rust binaries into vendor/"
	@echo "  install-firmware   Install vendored binaries for the host arch"

build: build-sourced build-inlined

build-sourced: $(SOURCED_DIR)/.stamp

$(SOURCED_DIR)/.stamp: $(LIB_FILES) $(foreach t,$(CORE_TOOLS),tools/$(t)) Makefile
	@mkdir -p $(SOURCED_DIR)
	@# Patch the hardcoded `LAMBOOT_LIB_DIR:-/usr/lib/lamboot-tools` default to
	@# the configured $(LIBDIR). When PREFIX=/usr (distro package) this is a
	@# no-op; when PREFIX=/usr/local (local make install) the tools correctly
	@# source the lib we actually installed, instead of silently loading a
	@# stale `/usr/lib/lamboot-tools/` left over from a prior install.
	@for tool in $(CORE_TOOLS); do \
	    if [ -f tools/$$tool ]; then \
	        sed 's|LAMBOOT_LIB_DIR:-/usr/lib/lamboot-tools|LAMBOOT_LIB_DIR:-$(LIBDIR)|g' \
	            tools/$$tool > $(SOURCED_DIR)/$$tool; \
	        chmod +x $(SOURCED_DIR)/$$tool; \
	    fi; \
	done
	@touch $@

build-inlined: $(INLINED_DIR)/.stamp

$(INLINED_DIR)/.stamp: $(LIB_FILES) $(foreach t,$(CORE_TOOLS),tools/$(t))
	@mkdir -p $(INLINED_DIR)
	@for tool in $(CORE_TOOLS); do \
	    if [ -f tools/$$tool ]; then \
	        ./scripts/inline-tool tools/$$tool > $(INLINED_DIR)/$$tool; \
	        chmod +x $(INLINED_DIR)/$$tool; \
	    fi; \
	done
	@touch $@

install: build-sourced
	$(INSTALL) -d $(DESTDIR)$(BINDIR)
	$(INSTALL) -d $(DESTDIR)$(LIBDIR)
	$(INSTALL) -d $(DESTDIR)$(MANDIR)/man1
	$(INSTALL) -d $(DESTDIR)$(MANDIR)/man5
	$(INSTALL) -d $(DESTDIR)$(MANDIR)/man7
	$(INSTALL) -d $(DESTDIR)$(DOCDIR)
	@for lib in $(LIB_FILES); do \
	    $(INSTALL) -m 644 $$lib $(DESTDIR)$(LIBDIR)/$$(basename $$lib); \
	    echo "  installed $(LIBDIR)/$$(basename $$lib)"; \
	done
	@for lib in $(LIB_PY_FILES); do \
	    $(INSTALL) -m 755 $$lib $(DESTDIR)$(LIBDIR)/$$(basename $$lib); \
	    echo "  installed $(LIBDIR)/$$(basename $$lib)"; \
	done
	@for tool in $(CORE_TOOLS); do \
	    if [ -f $(SOURCED_DIR)/$$tool ]; then \
	        $(INSTALL) -m 755 $(SOURCED_DIR)/$$tool $(DESTDIR)$(BINDIR)/$$tool; \
	        echo "  installed $(BINDIR)/$$tool"; \
	    fi; \
	done
	@# lamboot-inspect is a Python script + sibling lamboot_inspect/ package,
	@# mirrored from lamboot-dev at release-build time. Its _bootstrap() adds
	@# dirname(realpath(__file__)) to sys.path, so both must live in the same
	@# directory — we install to $(LIBDIR) and symlink $(BINDIR)/lamboot-inspect.
	@if [ -f tools/lamboot-inspect ]; then \
	    $(INSTALL) -m 755 tools/lamboot-inspect $(DESTDIR)$(LIBDIR)/lamboot-inspect; \
	    ln -sf $(LIBDIR)/lamboot-inspect $(DESTDIR)$(BINDIR)/lamboot-inspect; \
	    echo "  installed $(BINDIR)/lamboot-inspect -> $(LIBDIR)/lamboot-inspect"; \
	fi
	@if [ -d tools/lamboot_inspect ]; then \
	    cp -a tools/lamboot_inspect $(DESTDIR)$(LIBDIR)/; \
	    find $(DESTDIR)$(LIBDIR)/lamboot_inspect -type f -exec chmod 644 {} +; \
	    find $(DESTDIR)$(LIBDIR)/lamboot_inspect -type d -exec chmod 755 {} +; \
	    echo "  installed $(LIBDIR)/lamboot_inspect/"; \
	fi
	@# lamboot-nvram is laid out the same way: its script finds the sibling
	@# lamboot_nvram/ package through realpath. It was released in 0.9.0 and
	@# never installed by this target or by any package.
	@for tool in $(PYTHON_TOOLS); do \
	    pkg=$$(echo $$tool | tr - _); \
	    [ -f tools/$$tool ] && [ -d tools/$$pkg ] || continue; \
	    $(INSTALL) -m 755 tools/$$tool $(DESTDIR)$(LIBDIR)/$$tool; \
	    cp -a tools/$$pkg tools/lamboot_toolkit $(DESTDIR)$(LIBDIR)/; \
	    find $(DESTDIR)$(LIBDIR)/lamboot_toolkit -name __pycache__ -type d -prune -exec rm -r {} + 2>/dev/null || true; \
	    find $(DESTDIR)$(LIBDIR)/lamboot_toolkit -type f -exec chmod 644 {} +; \
	    find $(DESTDIR)$(LIBDIR)/lamboot_toolkit -type d -exec chmod 755 {} +; \
	    find $(DESTDIR)$(LIBDIR)/$$pkg -name __pycache__ -type d -prune -exec rm -r {} + 2>/dev/null || true; \
	    find $(DESTDIR)$(LIBDIR)/$$pkg -type f -exec chmod 644 {} +; \
	    find $(DESTDIR)$(LIBDIR)/$$pkg -type d -exec chmod 755 {} +; \
	    ln -sf $(LIBDIR)/$$tool $(DESTDIR)$(BINDIR)/$$tool; \
	    echo "  installed $(BINDIR)/$$tool -> $(LIBDIR)/$$tool"; \
	done
	@for page in man/*.1; do \
	    [ -f $$page ] || continue; \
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
	@if [ -f CHANGELOG.md ]; then \
	    $(INSTALL) -m 644 CHANGELOG.md $(DESTDIR)$(DOCDIR)/; \
	fi
	@if [ -f README.md ]; then \
	    $(INSTALL) -m 644 README.md $(DESTDIR)$(DOCDIR)/; \
	fi
	@if [ -f LICENSE-MIT ]; then \
	    $(INSTALL) -m 644 LICENSE-MIT $(DESTDIR)$(DOCDIR)/; \
	fi
	@if [ -f LICENSE-APACHE ]; then \
	    $(INSTALL) -m 644 LICENSE-APACHE $(DESTDIR)$(DOCDIR)/; \
	fi
	@$(MAKE) --no-print-directory install-firmware
	@[ -n "$(DESTDIR)" ] || scripts/warn-other-copies.sh $(BINDIR)

install-inlined: build-inlined
	$(INSTALL) -d $(DESTDIR)$(BINDIR)
	$(INSTALL) -d $(DESTDIR)$(LIBDIR)
	$(INSTALL) -d $(DESTDIR)$(MANDIR)/man1
	$(INSTALL) -d $(DESTDIR)$(MANDIR)/man5
	$(INSTALL) -d $(DESTDIR)$(MANDIR)/man7
	$(INSTALL) -d $(DESTDIR)$(DOCDIR)
	@for tool in $(CORE_TOOLS); do \
	    if [ -f $(INLINED_DIR)/$$tool ]; then \
	        $(INSTALL) -m 755 $(INLINED_DIR)/$$tool $(DESTDIR)$(BINDIR)/$$tool; \
	        echo "  installed (inlined) $(BINDIR)/$$tool"; \
	    fi; \
	done
	@# Same lamboot-inspect handling as install: (see that target for rationale)
	@if [ -f tools/lamboot-inspect ]; then \
	    $(INSTALL) -m 755 tools/lamboot-inspect $(DESTDIR)$(LIBDIR)/lamboot-inspect; \
	    ln -sf $(LIBDIR)/lamboot-inspect $(DESTDIR)$(BINDIR)/lamboot-inspect; \
	fi
	@if [ -d tools/lamboot_inspect ]; then \
	    cp -a tools/lamboot_inspect $(DESTDIR)$(LIBDIR)/; \
	    find $(DESTDIR)$(LIBDIR)/lamboot_inspect -type f -exec chmod 644 {} +; \
	    find $(DESTDIR)$(LIBDIR)/lamboot_inspect -type d -exec chmod 755 {} +; \
	fi
	@# lamboot-nvram is laid out the same way: its script finds the sibling
	@# lamboot_nvram/ package through realpath. It was released in 0.9.0 and
	@# never installed by this target or by any package.
	@for tool in $(PYTHON_TOOLS); do \
	    pkg=$$(echo $$tool | tr - _); \
	    [ -f tools/$$tool ] && [ -d tools/$$pkg ] || continue; \
	    $(INSTALL) -m 755 tools/$$tool $(DESTDIR)$(LIBDIR)/$$tool; \
	    cp -a tools/$$pkg tools/lamboot_toolkit $(DESTDIR)$(LIBDIR)/; \
	    find $(DESTDIR)$(LIBDIR)/lamboot_toolkit -name __pycache__ -type d -prune -exec rm -r {} + 2>/dev/null || true; \
	    find $(DESTDIR)$(LIBDIR)/lamboot_toolkit -type f -exec chmod 644 {} +; \
	    find $(DESTDIR)$(LIBDIR)/lamboot_toolkit -type d -exec chmod 755 {} +; \
	    find $(DESTDIR)$(LIBDIR)/$$pkg -name __pycache__ -type d -prune -exec rm -r {} + 2>/dev/null || true; \
	    find $(DESTDIR)$(LIBDIR)/$$pkg -type f -exec chmod 644 {} +; \
	    find $(DESTDIR)$(LIBDIR)/$$pkg -type d -exec chmod 755 {} +; \
	    ln -sf $(LIBDIR)/$$tool $(DESTDIR)$(BINDIR)/$$tool; \
	    echo "  installed $(BINDIR)/$$tool -> $(LIBDIR)/$$tool"; \
	done
	@for page in man/*.1; do \
	    [ -f $$page ] || continue; \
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
	@$(MAKE) --no-print-directory install-firmware

# Install the vendored static binaries for the host arch (or $(VENDOR_ARCH)).
# Best-effort: silently skipped when INSTALL_FIRMWARE=0 or no binary is
# vendored for the arch, so a source-only checkout still installs cleanly.
	@[ -n "$(DESTDIR)" ] || scripts/warn-other-copies.sh $(BINDIR)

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
	else \
	    echo "  firmware install skipped (INSTALL_FIRMWARE=$(INSTALL_FIRMWARE), arch $(VENDOR_ARCH))"; \
	fi

uninstall:
	@for tool in $(CORE_TOOLS); do \
	    rm -f $(DESTDIR)$(BINDIR)/$$tool; \
	    echo "  removed $(BINDIR)/$$tool"; \
	done
	@for b in $(FIRMWARE_BINS); do \
	    rm -f $(DESTDIR)$(BINDIR)/$$b; \
	    echo "  removed $(BINDIR)/$$b"; \
	done
	@rm -f $(DESTDIR)$(BINDIR)/lamboot-inspect
	@rm -f $(DESTDIR)$(LIBDIR)/lamboot-inspect
	@rm -rf $(DESTDIR)$(LIBDIR)/lamboot_inspect
	@for tool in $(PYTHON_TOOLS); do \
	    pkg=$$(echo $$tool | tr - _); \
	    rm -f $(DESTDIR)$(BINDIR)/$$tool $(DESTDIR)$(LIBDIR)/$$tool; \
	    rm -rf $(DESTDIR)$(LIBDIR)/$$pkg; \
	    echo "  removed $(BINDIR)/$$tool"; \
	done
	@rm -rf $(DESTDIR)$(LIBDIR)/lamboot_toolkit
	@rm -f $(DESTDIR)$(LIBDIR)/lamboot-toolkit-lib.sh
	@rm -f $(DESTDIR)$(LIBDIR)/lamboot-toolkit-help.sh
	@rm -f $(DESTDIR)$(LIBDIR)/esp-deploy.sh
	@rm -f $(DESTDIR)$(LIBDIR)/_nvram_set_first_boot.py
	@rmdir $(DESTDIR)$(LIBDIR) 2>/dev/null || true
	@for page in man/*.1 man/*.5 man/*.7; do \
	    [ -f $$page ] || continue; \
	    rm -f $(DESTDIR)$(MANDIR)/man1/$$(basename $$page); \
	    rm -f $(DESTDIR)$(MANDIR)/man5/$$(basename $$page); \
	    rm -f $(DESTDIR)$(MANDIR)/man7/$$(basename $$page); \
	done
	@rm -rf $(DESTDIR)$(DOCDIR)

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

fleet-test:
	scripts/fleet-test.sh

fixtures:
	tests/fixtures/download-fixtures.sh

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
	        if ! shellcheck --severity=style --external-sources "$$f"; then \
	            failures=$$((failures + 1)); \
	        fi; \
	    fi; \
	done; \
	if [ $$failures -gt 0 ]; then \
	    echo "$$failures file(s) failed shellcheck" >&2; \
	    exit 1; \
	fi; \
	echo "  shellcheck clean"

install-pve: build-sourced
	$(INSTALL) -d $(DESTDIR)$(BINDIR)
	@for tool in $(PVE_TOOLS); do \
	    if [ -f pve/tools/$$tool ]; then \
	        $(INSTALL) -m 755 pve/tools/$$tool $(DESTDIR)$(BINDIR)/$$tool; \
	        echo "  installed (pve) $(BINDIR)/$$tool"; \
	    fi; \
	done
	@if [ -f pve/tools/lamboot-pve-monitor ]; then \
	    $(INSTALL) -m 755 pve/tools/lamboot-pve-monitor $(DESTDIR)$(BINDIR)/lamboot-pve-monitor; \
	    echo "  installed (pve mirror) $(BINDIR)/lamboot-pve-monitor"; \
	fi
	@if [ -f pve/tools/lamboot-pve-ovmf-vars ]; then \
	    $(INSTALL) -m 755 pve/tools/lamboot-pve-ovmf-vars $(DESTDIR)$(BINDIR)/lamboot-pve-ovmf-vars; \
	    echo "  installed (pve mirror) $(BINDIR)/lamboot-pve-ovmf-vars"; \
	fi

mirror-lamboot-dev:
	publish/mirror-from-lamboot-dev.sh

mirror-pve:
	publish/mirror-pve-from-lamboot-dev.sh

man: $(foreach t,$(CORE_TOOLS),man/$(t).1) $(foreach t,$(PVE_TOOLS),man/$(t).1) $(foreach t,$(PYTHON_TOOLS),man/$(t).1)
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

# Website doc generation retired. The detailed documentation lives in docs/ as
# standalone documents and is adapted to the website manually by the website
# manager (see pipelines/lamboot-tools/website/). man pages (above) remain the
# generated quick-reference; there is no site generator in this repo.

clean:
	rm -rf $(BUILD_DIR)
	@# Stale Rust target/ from the pre-extraction workspace era. Vendored
	@# binaries live under vendor/ (committed) and are NOT removed by clean.
	rm -rf target

# ── Vendored Rust component binaries ──────────────────────────────────────
# The lamboot-capcheck and lamboot-reader binaries are built from their own
# sibling repositories (lamco-admin/lamboot-{capcheck,reader}) and vendored
# here as prebuilt static-musl binaries. The toolkit does not compile Rust:
#   publish/vendor-binaries.sh   (re)builds + refreshes vendor/bin/<arch>/
# The shell suite consumes lamboot-capcheck from PATH at runtime via
# lib/lamboot-capcheck-bridge.sh; lamboot-reader ships as a standalone CLI.
vendor:
	publish/vendor-binaries.sh
