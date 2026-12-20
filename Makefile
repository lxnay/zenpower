# ZenPower — Power & hardware tuning suite for AMD Ryzen laptops (ASUS ROG Flow Z13 GZ302EA, extensible via profiles/)
#
# Standard GNU/Gentoo installation variables:
#   PREFIX          Base install prefix (default: /usr/local; use /usr for distro packages)
#   BINDIR          Executable install dir (default: $(PREFIX)/bin)
#   DATADIR         Shared data dir (default: $(PREFIX)/share)
#   SYSCONFDIR      Configuration dir (default: /etc)
#   SYSTEMD_UNITDIR systemd system unit dir (auto: /usr/lib/systemd/system if PREFIX=/usr, else /etc/systemd/system)
#   UDEV_DIR        udev base dir containing rules.d & hwdb.d (auto: /usr/lib/udev if PREFIX=/usr, else /etc/udev)
#   SYSCTL_DIR      sysctl.d dir (auto: /usr/lib/sysctl.d if PREFIX=/usr, else /etc/sysctl.d)
#   DESTDIR         Staging root for packaging (e.g. Gentoo ebuild ${D})
#   FORCE_CONF      Set to 1 to overwrite an existing $(SYSCONFDIR)/zenpower.conf on install

PREFIX          ?= /usr/local
BINDIR          ?= $(PREFIX)/bin
DATADIR         ?= $(PREFIX)/share
SYSCONFDIR      ?= /etc
DESTDIR         ?=
FORCE_CONF      ?= 0
PURGE_CONF      ?= 0

ifeq ($(PREFIX),/usr)
SYSTEMD_UNITDIR ?= /usr/lib/systemd/system
UDEV_DIR        ?= /usr/lib/udev
SYSCTL_DIR      ?= /usr/lib/sysctl.d
else
SYSTEMD_UNITDIR ?= $(SYSCONFDIR)/systemd/system
UDEV_DIR        ?= $(SYSCONFDIR)/udev
SYSCTL_DIR      ?= $(SYSCONFDIR)/sysctl.d
endif

BUILDDIR        := build
INSTALL         := install
BUILD_VARS      := $(PREFIX)|$(BINDIR)|$(DATADIR)|$(SYSCONFDIR)|$(SYSTEMD_UNITDIR)|$(UDEV_DIR)|$(SYSCTL_DIR)
VARS_STAMP      := $(BUILDDIR)/.build-vars

SED_SUBST = sed \
	-e 's|@PREFIX@|$(PREFIX)|g' \
	-e 's|@BINDIR@|$(BINDIR)|g' \
	-e 's|@DATADIR@|$(DATADIR)|g' \
	-e 's|@SYSCONFDIR@|$(SYSCONFDIR)|g' \
	-e 's|@SYSTEMD_UNITDIR@|$(SYSTEMD_UNITDIR)|g' \
	-e 's|@UDEV_DIR@|$(UDEV_DIR)|g' \
	-e 's|@SYSCTL_DIR@|$(SYSCTL_DIR)|g'

BUILT_BINS := \
	$(BUILDDIR)/zenpower-tuner \
	$(BUILDDIR)/zenpower-watch \
	$(BUILDDIR)/zenpower-check

BUILT_LIBS := \
	$(BUILDDIR)/zenpower-hw.sh

BUILT_UNITS := \
	$(BUILDDIR)/zenpower-tuner.service \
	$(BUILDDIR)/zenpower-watch.service

STATIC_BINS := \
	bin/zenpower-mon \
	bin/zenpower-bench \
	bin/z13-rgb

PROFILES := $(wildcard profiles/*.conf)

.PHONY: all check install activate uninstall clean help FORCE

all: $(BUILT_BINS) $(BUILT_LIBS) $(BUILT_UNITS)

$(BUILDDIR):
	mkdir -p $(BUILDDIR)

$(VARS_STAMP): FORCE | $(BUILDDIR)
	@printf '%s\n' '$(BUILD_VARS)' | cmp -s - $@ 2>/dev/null || printf '%s\n' '$(BUILD_VARS)' > $@

$(BUILDDIR)/zenpower-tuner: bin/zenpower-tuner.in $(VARS_STAMP)
	$(SED_SUBST) $< > $@
	chmod 0755 $@

$(BUILDDIR)/zenpower-watch: bin/zenpower-watch.in $(VARS_STAMP)
	$(SED_SUBST) $< > $@
	chmod 0755 $@

$(BUILDDIR)/zenpower-check: bin/zenpower-check.in $(VARS_STAMP)
	$(SED_SUBST) $< > $@
	chmod 0755 $@

$(BUILDDIR)/zenpower-hw.sh: lib/zenpower-hw.sh.in $(VARS_STAMP)
	$(SED_SUBST) $< > $@
	chmod 0644 $@

$(BUILDDIR)/%.service: systemd/%.service.in $(VARS_STAMP)
	$(SED_SUBST) $< > $@
	chmod 0644 $@

check: all
	@echo "Checking shell script & profile syntax..."
	bash -n $(BUILT_BINS) $(BUILT_LIBS) bin/zenpower-bench $(PROFILES)
	@echo "Checking Python script syntax..."
	python3 -c 'import ast, sys; [ast.parse(open(p).read(), p) for p in sys.argv[1:]]' bin/zenpower-mon bin/z13-rgb
	@echo "Checking for unsubstituted template tokens..."
	@! grep -rn '@[A-Z_]*@' $(BUILDDIR)/ || (echo "ERROR: Unsubstituted tokens remain in $(BUILDDIR)/" && exit 1)
	@echo "All checks passed."

install: all
	$(INSTALL) -d \
		$(DESTDIR)$(BINDIR) \
		$(DESTDIR)$(DATADIR)/zenpower/profiles.d \
		$(DESTDIR)$(SYSCONFDIR)/zenpower/profiles.d \
		$(DESTDIR)$(SYSTEMD_UNITDIR) \
		$(DESTDIR)$(UDEV_DIR)/rules.d \
		$(DESTDIR)$(UDEV_DIR)/hwdb.d \
		$(DESTDIR)$(SYSCTL_DIR)

	$(INSTALL) -m 0755 $(BUILT_BINS) $(STATIC_BINS) $(DESTDIR)$(BINDIR)/
	$(INSTALL) -m 0644 $(BUILT_LIBS) $(DESTDIR)$(DATADIR)/zenpower/
	$(INSTALL) -m 0644 $(PROFILES) $(DESTDIR)$(DATADIR)/zenpower/profiles.d/

	@if [ ! -e "$(DESTDIR)$(SYSCONFDIR)/zenpower.conf" ] || [ "$(FORCE_CONF)" = "1" ]; then \
		$(INSTALL) -m 0644 etc/zenpower.conf $(DESTDIR)$(SYSCONFDIR)/zenpower.conf; \
	else \
		echo "Preserving existing $(DESTDIR)$(SYSCONFDIR)/zenpower.conf (use FORCE_CONF=1 to overwrite)"; \
	fi

	$(INSTALL) -m 0644 etc/sysctl.d/99-zenpower.conf $(DESTDIR)$(SYSCTL_DIR)/99-zenpower.conf
	$(INSTALL) -m 0644 $(BUILT_UNITS) $(DESTDIR)$(SYSTEMD_UNITDIR)/
	$(INSTALL) -m 0644 udev/rules.d/99-zenpower.rules $(DESTDIR)$(UDEV_DIR)/rules.d/99-zenpower.rules
	$(INSTALL) -m 0644 udev/hwdb.d/71-touchpad-z13.hwdb $(DESTDIR)$(UDEV_DIR)/hwdb.d/71-touchpad-z13.hwdb

activate:
	@if [ -n "$(DESTDIR)" ]; then \
		echo "Skipping live activation because DESTDIR is set."; \
	else \
		sysctl --system; \
		systemctl daemon-reload; \
		systemctl enable zenpower-tuner.service; \
		systemctl enable --now zenpower-watch.service; \
		systemctl restart zenpower-watch.service; \
		$(BINDIR)/zenpower-tuner --no-delay; \
		systemd-hwdb update; \
		udevadm control --reload-rules; \
		udevadm trigger /dev/input/event*; \
	fi

uninstall:
	rm -f \
		$(DESTDIR)$(BINDIR)/zenpower-tuner \
		$(DESTDIR)$(BINDIR)/zenpower-watch \
		$(DESTDIR)$(BINDIR)/zenpower-check \
		$(DESTDIR)$(BINDIR)/zenpower-mon \
		$(DESTDIR)$(BINDIR)/zenpower-bench \
		$(DESTDIR)$(BINDIR)/z13-rgb \
		$(DESTDIR)$(DATADIR)/zenpower/zenpower-hw.sh \
		$(DESTDIR)$(SYSTEMD_UNITDIR)/zenpower-tuner.service \
		$(DESTDIR)$(SYSTEMD_UNITDIR)/zenpower-watch.service \
		$(DESTDIR)$(UDEV_DIR)/rules.d/99-zenpower.rules \
		$(DESTDIR)$(UDEV_DIR)/hwdb.d/71-touchpad-z13.hwdb \
		$(DESTDIR)$(SYSCTL_DIR)/99-zenpower.conf
	rm -rf $(DESTDIR)$(DATADIR)/zenpower/profiles.d
	@if [ "$(PURGE_CONF)" = "1" ]; then \
		rm -f $(DESTDIR)$(SYSCONFDIR)/zenpower.conf; \
	else \
		echo "Kept $(DESTDIR)$(SYSCONFDIR)/zenpower.conf (use PURGE_CONF=1 to remove)"; \
	fi

clean:
	rm -rf $(BUILDDIR) __pycache__ bin/__pycache__

help:
	@echo "Targets:"
	@echo "  make [PREFIX=/usr]            Build scripts, helpers, and systemd units into build/"
	@echo "  make check                    Validate shell/Python/profile syntax and template substitution"
	@echo "  make install [DESTDIR=...]    Install binaries, profiles, configs, systemd units, udev rules/hwdb"
	@echo "  make activate                 Reload sysctl/systemd/udev/hwdb and enable services (live host)"
	@echo "  make uninstall [PURGE_CONF=1] Remove installed files"
	@echo "  make clean                    Remove build artifacts"
