#-------------------------------------------------------------------------
#
# Makefile for src/test/recovery
#
# Losely based on the makefile found in uxdb' src/test/recovery.
# We need to define our own invocation of prove to pass the correct path
# to ux_regress and include uxmpp in the shared preload libraries.
#
#-------------------------------------------------------------------------

subdir = src/test/recovery
top_builddir = ../../..
include $(top_builddir)/Makefile.global

# In UX15, Perl test modules have been moved to a new namespace
# new() and get_new_node() methods have been unified to 1 method: new()
# Relevant UX commits 201a76183e2056c2217129e12d68c25ec9c559c8
#                     b3b4d8e68ae83f432f43f035c7eb481ef93e1583
ux_version = $(shell $(UX_CONFIG) --version 2>/dev/null)
ux_whole_version = $(shell echo "$(ux_version)"| sed -e 's/^UXsinoDB \([0-9]*\)\(\.[0-9]*\)\{0,1\}\(.*\)/\1\2/')
ux_major_version = $(shell echo "$(ux_whole_version)"| sed -e 's/^\([0-9]\{2\}\)\(.*\)/\1/')

# for now, we only have a single test file
# due to the above explanation, we ended up separating the test paths for
# different versions. If you need to add new test files, be careful to add both versions
ifeq ($(ux_major_version),13)
	test_path = t_ux13_ux14/*.pl
else ifeq ($(ux_major_version),14)
	test_path = t_ux13_ux14/*.pl
else
    test_path = t/*.pl
endif

# copied from uxxs/Makefile.global to use uxdb' abs build dir for ux_regress
ifeq ($(enable_tap_tests),yes)

define uxmpp_prove_installcheck
rm -rf '$(CURDIR)'/tmp_check
$(MKDIR_P) '$(CURDIR)'/tmp_check
cd $(srcdir) && \
TESTDIR='$(CURDIR)' \
PATH="$(bindir):$$PATH" \
UXPORT='6$(DEF_UXPORT)' \
top_builddir='$(CURDIR)/$(top_builddir)' \
UX_REGRESS='$(uxxsdir)/src/test/regress/ux_regress' \
TEMP_CONFIG='$(CURDIR)'/uxsinodb.conf \
$(PROVE) $(UX_PROVE_FLAGS) $(PROVE_FLAGS) $(if $(PROVE_TESTS),$(PROVE_TESTS),$(test_path))
endef

else
uxmpp_prove_installcheck = @echo "TAP tests not enabled when uxdb was compiled"
endif

installcheck:
	$(uxmpp_prove_installcheck)

clean distclean maintainer-clean:
	rm -rf tmp_check
