# UXmpp toplevel Makefile

uxmpp_subdir = .
uxmpp_top_builddir = .
extension_dir = $(shell $(UX_CONFIG) --sharedir)/extension

# Hint that configure should be run first
ifeq (,$(wildcard Makefile.global))
  $(error ./configure needs to be run before compiling UXmpp)
endif

include Makefile.global

all: extension

# build extension
extension: $(uxmpp_top_builddir)/src/include/uxmpp_version.h
	$(MAKE) -C src/backend/distributed/ all
	$(MAKE) -C src/backend/columnar/ all
install-extension: extension
	$(MAKE) -C src/backend/distributed/ install
	$(MAKE) -C src/backend/columnar/ install
install-headers: extension
	$(MKDIR_P) '$(DESTDIR)$(includedir_server)/distributed/'
# generated headers are located in the build directory
	$(INSTALL_DATA) $(uxmpp_top_builddir)/src/include/uxmpp_version.h '$(DESTDIR)$(includedir_server)/'
# the rest in the source tree
	$(INSTALL_DATA) $(uxmpp_abs_srcdir)/src/include/distributed/*.h '$(DESTDIR)$(includedir_server)/distributed/'

clean-extension:
	$(MAKE) -C src/backend/distributed/ clean
clean-full:
	$(MAKE) -C src/backend/distributed/ clean-full
.PHONY: extension install-extension clean-extension clean-full
# Add to generic targets
install: install-extension install-headers
install-downgrades:
	$(MAKE) -C src/backend/distributed/ install-downgrades
	$(MAKE) -C src/backend/columnar/ install-downgrades
install-downgrades-compatible:
	$(MAKE) -C src/backend/distributed/ install-downgrades-compatible
	$(MAKE) -C src/backend/columnar/ install-downgrades-compatible
install-all: install-headers
	$(MAKE) -C src/backend/distributed/ install-all
	$(MAKE) -C src/backend/columnar/ install-all

clean: clean-extension

# apply or check style
reindent:
	${uxmpp_abs_top_srcdir}/ci/fix_style.sh
check-style:
	cd ${uxmpp_abs_top_srcdir} && uxmpp_indent --quiet --check
.PHONY: reindent check-style

# depend on install-all so that downgrade scripts are installed as well
checks: all install-all
	$(MAKE) -C src/test/regress check-full

.PHONY: all checks clean install install-downgrades install-all
