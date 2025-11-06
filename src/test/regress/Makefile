# Makefile for tests of the UXmpp extension

uxmpp_subdir = src/test/regress
uxmpp_top_builddir = ../../..

include $(uxmpp_top_builddir)/Makefile.global

# ensure MAJORVERSION is defined (missing in older versions)
ifndef MAJORVERSION
MAJORVERSION := $(basename $(VERSION))
endif

# Add ./bin to $PATH so we use our custom diff instead of the default diff tool.
# We do this to be able to mask shard Ids, placement Ids, node ports, etc.
MAKEFILE_DIR := $(dir $(realpath $(firstword $(MAKEFILE_LIST))))
export PATH := $(MAKEFILE_DIR)/bin:$(PATH)
export UX_REGRESS_DIFF_OPTS = -dU10 -w
# Use lower isolation test timeout, the 5 minute default is waaay too long for
# us so we use 60 seconds instead. We should detect blockages very quickly and
# most queries that we run are also very fast. So fast even that 60 seconds is
# usually too long. However, any commands involving logical replication can be
# quite slow, especially shard splits and especially on CI. So we still keep
# this value at the pretty high 60 seconds because even those slow commands are
# definitly stuck when they take longer than that.
export UXISOLATIONTIMEOUT = 60

##
## UXmpp regression support
##
MULTI_INSTALLDIR=$(CURDIR)/tmp_check/install
ux_regress_multi_check = $(PERL) $(uxmpp_abs_srcdir)/ux_regress_multi.pl --uxxsdir="$(uxxsdir)" --bindir="$(bindir)" --libdir="$(libdir)" --majorversion="$(MAJORVERSION)" --uxdb-builddir="$(uxdb_abs_builddir)" --uxdb-srcdir="$(uxdb_abs_srcdir)" --uxmpp_abs_srcdir="$(uxmpp_abs_srcdir)"
MULTI_REGRESS_OPTS = --inputdir=$(uxmpp_abs_srcdir) $(ux_regress_locale_flags) --launcher="$(uxmpp_abs_srcdir)/log_test_times"
MULTI_REGRESS_OPTS_COMPASIBLE = --inputdir=$(uxmpp_abs_srcdir)/compatible_testcase --outputdir=$(uxmpp_abs_srcdir)/compatible_testcase $(ux_regress_locale_flags) --launcher="$(uxmpp_abs_srcdir)/log_test_times"

# Begin added by jinshengqiang for #183446 at 2023/05/12 reviewer:huyuanni
ux_regress_multi_check_compatible = $(PERL) $(uxmpp_abs_srcdir)/ux_regress_multi_compatible.pl --uxxsdir="$(uxxsdir)" --bindir="$(bindir)" --libdir="$(libdir)" --majorversion="$(MAJORVERSION)" --uxdb-builddir="$(uxdb_abs_builddir)"  --uxdb-srcdir="$(uxdb_abs_srcdir)" --uxmpp_abs_srcdir="$(uxmpp_abs_srcdir)/compatible_testcase"
# End added by jinshengqiang for #183446 at 2023/05/12 reviewer:huyuanni

ux_upgrade_check = $(uxmpp_abs_srcdir)/uxmpp_tests/upgrade/ux_upgrade_test.py
uxmpp_upgrade_check =UXMPP_OLD_VERSION=$(uxmpp-old-version) $(uxmpp_abs_srcdir)/uxmpp_tests/upgrade/uxmpp_upgrade_test.py
arbitrary_config_check = $(uxmpp_abs_srcdir)/uxmpp_tests/arbitrary_configs/uxmpp_arbitrary_configs.py

template_isolation_files = $(shell find $(uxmpp_abs_srcdir)/spec/ -name '*.spec')
template_isolation_files_compatible = $(shell find $(uxmpp_abs_srcdir)/compatible_testcase/spec/ -name '*.spec')

generated_isolation_files = $(patsubst $(uxmpp_abs_srcdir)/spec/%,$(uxmpp_abs_srcdir)/build/specs/%,$(template_isolation_files))
generated_isolation_files_compatible = $(patsubst $(uxmpp_abs_srcdir)/compatible_testcase/spec/%,$(uxmpp_abs_srcdir)/compatible_testcase/build/specs/%,$(template_isolation_files_compatible))

vanilla_diffs_file = $(uxmpp_abs_srcdir)/ux_vanilla_outputs/$(MAJORVERSION)/regression.diffs

# have make check actually run all tests, but keep check-full as an
# intermediate, for muscle memory backward compatibility.
check: check-full check-enterprise-full
# check-full triggers all tests that ought to be run routinely
check-full: check-multi check-multi-mx check-operations check-follower-cluster
# check-enterprise-full triggers all enterprise specific tests
check-enterprise-full: check-enterprise check-enterprise-isolation check-enterprise-failure check-enterprise-isolation-logicalrep-1 check-enterprise-isolation-logicalrep-2 check-enterprise-isolation-logicalrep-3
check-enterprise-compatible-full: check-enterprise-compatible check-enterprise-compatible-isolation check-enterprise-compatible-isolation-logicalrep-1 check-enterprise-compatible-isolation-logicalrep-2 check-enterprise-compatible-isolation-logicalrep-3 #check-enterprise-compatible-failure

# Begin added by jinshengqiang for #183446  at 2023/05/12 reviewer:huyuanni
check_compatible: check_compatible-full
check_compatible-full: check-multi-compatible check-multi-mx-compatible check-operations-compatible check-follower-cluster-compatible
# End added by jinshengqiang for #183446  at 2023/05/12 reviewer:huyuanni

ISOLATION_DEPDIR=.deps/isolation
ISOLATION_BUILDDIR=build/specs

# this can be used to print a value of variable
# ex: make print-generated_isolation_files
print-%  : ; @echo $* = $($*)

.PHONY: create-symbolic-link create-symbolic-link-compatibile

create-symbolic-link:
	mkdir -p $(uxmpp_abs_srcdir)/build
	ln -fsn $(uxmpp_abs_srcdir)/expected $(uxmpp_abs_srcdir)/build/
create-symbolic-link-compatibile:
	mkdir -p $(uxmpp_abs_srcdir)/compatible_testcase/build
	ln -fsn $(uxmpp_abs_srcdir)/compatible_testcase/expected $(uxmpp_abs_srcdir)/compatible_testcase/build/
create-tablespaces:
	rm -rf $(uxmpp_abs_srcdir)/tmp_check/ts1
	rm -rf $(uxmpp_abs_srcdir)/compatible_testcase/tmp_check/ts1
	mkdir -p $(uxmpp_abs_srcdir)/tmp_check/ts1
	mkdir -p $(uxmpp_abs_srcdir)/compatible_testcase/tmp_check/ts1
	rm -rf $(uxmpp_abs_srcdir)/tmp_check/ts0
	rm -rf $(uxmpp_abs_srcdir)/compatible_testcase/tmp_check/ts0
	mkdir -p $(uxmpp_abs_srcdir)/tmp_check/ts0
	mkdir -p $(uxmpp_abs_srcdir)/compatible_testcase/tmp_check/ts0
	rm -rf $(uxmpp_abs_srcdir)/tmp_check/ts2
	rm -rf $(uxmpp_abs_srcdir)/compatible_testcase/tmp_check/ts2
	mkdir -p $(uxmpp_abs_srcdir)/tmp_check/ts2
	mkdir -p $(uxmpp_abs_srcdir)/compatible_testcase/tmp_check/ts2

# How this target works:
# cpp is used before running isolation tests to preprocess spec files.
# This way we can include any file we want to. Currently this is used to include mx common part.
# spec files are put to /build/specs for clear separation between generated files and template files
# a symbolic link is created for /expected in build/expected/.
# when running isolation tests, as the inputdir, build is passed so
# it runs the spec files from build/specs and checks the expected output from build/expected.
# /specs is renamed as /spec because uxdb first look at the specs file under current directory,
# so this is renamed to avoid that since we are running the isolation tests from build/specs now.
$(generated_isolation_files): $(uxmpp_abs_srcdir)/build/specs/%: $(uxmpp_abs_srcdir)/spec/% Makefile
	@mkdir -p $(uxmpp_abs_srcdir)/$(ISOLATION_DEPDIR) $(uxmpp_abs_srcdir)/$(ISOLATION_BUILDDIR)
	@# -MF is used to store dependency files(.Po) in another directory for separation
	@# -MT is used to change the target of the rule emitted by dependency generation.
	@# -P is used to inhibit generation of linemarkers in the output from the preprocessor.
	@# -undef is used to not predefine any system-specific or GCC-specific macros.
	@# `man cpp` for further information
	@# sed is used to strip the final // comments, because OSX cpp is weird
	cd $(uxmpp_abs_srcdir) && cpp -undef -w -P -MMD -MP -MF$(ISOLATION_DEPDIR)/$(*F).Po -MT$@ $< | sed '/^\/\//d' | sed '/^$$/d' > $@


Isolation_Po_files := $(wildcard $(ISOLATION_DEPDIR)/*.Po)
ifneq (,$(Isolation_Po_files))
include $(Isolation_Po_files)
endif

isolation_test_files=$(generated_isolation_files) create-symbolic-link

$(generated_isolation_files_compatible): $(uxmpp_abs_srcdir)/compatible_testcase/build/specs/%: $(uxmpp_abs_srcdir)/compatible_testcase/spec/% Makefile
	@mkdir -p $(uxmpp_abs_srcdir)/compatible_testcase/$(ISOLATION_DEPDIR) $(uxmpp_abs_srcdir)/compatible_testcase/$(ISOLATION_BUILDDIR)
	@# -MF is used to store dependency files(.Po) in another directory for separation
	@# -MT is used to change the target of the rule emitted by dependency generation.
	@# -P is used to inhibit generation of linemarkers in the output from the preprocessor.
	@# -undef is used to not predefine any system-specific or GCC-specific macros.
	@# `man cpp` for further information
	@# sed is used to strip the final // comments, because OSX cpp is weird
	cd $(uxmpp_abs_srcdir)/compatible_testcase && cpp -undef -w -P -MMD -MP -MF$(ISOLATION_DEPDIR)/$(*F).Po -MT$@ $< | sed '/^\/\//d' | sed '/^$$/d' > $@

isolation_test_files_compatible=$(generated_isolation_files_compatible) create-symbolic-link-compatibile


ifndef UXMPP_VALGRIND_LOG_FILE
UXMPP_VALGRIND_LOG_FILE := uxmpp_valgrind_test_log.txt
endif

# check-base only sets up a testing environment so you can specify all your tests using EXTRA_TESTS
check-base: all
	$(ux_regress_multi_check) --load-extension=uxmpp \
	-- $(MULTI_REGRESS_OPTS) --schedule=$(uxmpp_abs_srcdir)/base_schedule $(EXTRA_TESTS)

# check-minimal only sets up the cluster
check-minimal: all
	$(ux_regress_multi_check) --load-extension=uxmpp \
	-- $(MULTI_REGRESS_OPTS) --schedule=$(uxmpp_abs_srcdir)/minimal_schedule $(EXTRA_TESTS)

check-base-vg: all
	$(ux_regress_multi_check) --load-extension=uxmpp \
	--valgrind --ux_ctl-timeout=360 --connection-timeout=500000 --valgrind-path=valgrind --valgrind-log-file=$(UXMPP_VALGRIND_LOG_FILE) \
	-- $(MULTI_REGRESS_OPTS) --schedule=$(uxmpp_abs_srcdir)/base_schedule $(EXTRA_TESTS)

check-base-mx: all
	$(ux_regress_multi_check) --load-extension=uxmpp \
	-- $(MULTI_REGRESS_OPTS) --schedule=$(uxmpp_abs_srcdir)/mx_base_schedule $(EXTRA_TESTS)

check-minimal-mx: all
	$(ux_regress_multi_check) --load-extension=uxmpp \
	-- $(MULTI_REGRESS_OPTS) --schedule=$(uxmpp_abs_srcdir)/mx_minimal_schedule $(EXTRA_TESTS)

check-custom-schedule: all
	$(ux_regress_multi_check) --load-extension=uxmpp \
	-- $(MULTI_REGRESS_OPTS) --schedule=$(uxmpp_abs_srcdir)/$(SCHEDULE) $(EXTRA_TESTS)

check-failure-custom-schedule: all
	$(ux_regress_multi_check) --load-extension=uxmpp --mitmproxy \
	-- $(MULTI_REGRESS_OPTS) --schedule=$(uxmpp_abs_srcdir)/$(SCHEDULE) $(EXTRA_TESTS)

check-isolation-custom-schedule: all  $(isolation_test_files)
	$(ux_regress_multi_check) --load-extension=uxmpp --isolationtester \
	-- $(MULTI_REGRESS_OPTS) --inputdir=$(uxmpp_abs_srcdir)/build --schedule=$(uxmpp_abs_srcdir)/$(SCHEDULE) $(EXTRA_TESTS)

check-custom-schedule-vg: all
	$(ux_regress_multi_check) --load-extension=uxmpp \
	--valgrind --ux_ctl-timeout=360 --connection-timeout=500000 --valgrind-path=valgrind --valgrind-log-file=$(UXMPP_VALGRIND_LOG_FILE) \
	-- $(MULTI_REGRESS_OPTS) --schedule=$(uxmpp_abs_srcdir)/$(SCHEDULE) $(EXTRA_TESTS)

check-failure-custom-schedule-vg: all
	$(ux_regress_multi_check) --load-extension=uxmpp --mitmproxy \
	--valgrind --ux_ctl-timeout=360 --connection-timeout=500000 --valgrind-path=valgrind --valgrind-log-file=$(UXMPP_VALGRIND_LOG_FILE) \
	-- $(MULTI_REGRESS_OPTS) --schedule=$(uxmpp_abs_srcdir)/$(SCHEDULE) $(EXTRA_TESTS)

check-isolation-custom-schedule-vg: all  $(isolation_test_files)
	$(ux_regress_multi_check) --load-extension=uxmpp --isolationtester \
	--valgrind --ux_ctl-timeout=360 --connection-timeout=500000 --valgrind-path=valgrind --valgrind-log-file=$(UXMPP_VALGRIND_LOG_FILE) \
	-- $(MULTI_REGRESS_OPTS) --inputdir=$(uxmpp_abs_srcdir)/build --schedule=$(uxmpp_abs_srcdir)/$(SCHEDULE) $(EXTRA_TESTS)


check-empty: all
	$(ux_regress_multi_check) --load-extension=uxmpp \
	-- $(MULTI_REGRESS_OPTS) $(EXTRA_TESTS)

check-multi: all
	$(ux_regress_multi_check) --load-extension=uxmpp \
	-- $(MULTI_REGRESS_OPTS) --schedule=$(uxmpp_abs_srcdir)/multi_schedule $(EXTRA_TESTS)

check-enterprise-compatible: all
	$(ux_regress_multi_check_compatible) --load-extension=UXMPP \
	-- $(MULTI_REGRESS_OPTS_COMPASIBLE) --schedule=$(uxmpp_abs_srcdir)/compatible_testcase/enterprise_schedule_compatible $(EXTRA_TESTS)

check-enterprise-compatible-isolation-logicalrep-1: all $(isolation_test_files_compatible)
	$(ux_regress_multi_check_compatible) --load-extension=UXMPP --isolationtester \
	-- $(MULTI_REGRESS_OPTS_COMPASIBLE) --inputdir=$(uxmpp_abs_srcdir)/compatible_testcase/build --schedule=$(uxmpp_abs_srcdir)/compatible_testcase/check-enterprise-compatible-isolation-logicalrep-1_schedule $(EXTRA_TESTS)

check-enterprise-compatible-isolation-logicalrep-2: all $(isolation_test_files)
	$(ux_regress_multi_check_compatible) --load-extension=UXMPP --isolationtester \
	-- $(MULTI_REGRESS_OPTS_COMPASIBLE) --inputdir=$(uxmpp_abs_srcdir)/build --schedule=$(uxmpp_abs_srcdir)/compatible_testcase/check-enterprise-compatible-isolation-logicalrep-2_schedule $(EXTRA_TESTS)

check-enterprise-compatible-isolation-logicalrep-3: all $(isolation_test_files)
	$(ux_regress_multi_check_compatible) --load-extension=UXMPP --isolationtester \
	-- $(MULTI_REGRESS_OPTS_COMPASIBLE) --inputdir=$(uxmpp_abs_srcdir)/build --schedule=$(uxmpp_abs_srcdir)/compatible_testcase/check-enterprise-compatible-isolation-logicalrep-3 $(EXTRA_TESTS)

check-enterprise: all
	$(ux_regress_multi_check) --load-extension=uxmpp \
	-- $(MULTI_REGRESS_OPTS) --schedule=$(uxmpp_abs_srcdir)/enterprise_schedule $(EXTRA_TESTS)
check-multi-1: all
	$(ux_regress_multi_check) --load-extension=uxmpp \
	-- $(MULTI_REGRESS_OPTS) --schedule=$(uxmpp_abs_srcdir)/multi_1_schedule $(EXTRA_TESTS)

check-multi-hyperscale: all
	$(ux_regress_multi_check) --conninfo="$(conninfo)" --load-extension=uxmpp \
	-- $(MULTI_REGRESS_OPTS) --schedule=$(uxmpp_abs_srcdir)/multi_schedule_hyperscale $(EXTRA_TESTS)

check-multi-hyperscale-superuser: all
	$(ux_regress_multi_check) --conninfo="$(conninfo)" --worker-1-public-hostname="$(worker_1_public_hostname)" --worker-2-public-hostname="$(worker_2_public_hostname)" --load-extension=uxmpp \
	-- $(MULTI_REGRESS_OPTS) --schedule=$(uxmpp_abs_srcdir)/multi_schedule_hyperscale_superuser $(EXTRA_TESTS)

check-multi-vg: all
	$(ux_regress_multi_check) --load-extension=uxmpp --valgrind \
	--ux_ctl-timeout=360 --connection-timeout=500000 --valgrind-path=valgrind --valgrind-log-file=$(UXMPP_VALGRIND_LOG_FILE) \
	-- $(MULTI_REGRESS_OPTS) --schedule=$(uxmpp_abs_srcdir)/multi_schedule $(EXTRA_TESTS)

check-multi-1-vg: all
	$(ux_regress_multi_check) --load-extension=uxmpp --valgrind \
	--ux_ctl-timeout=360 --connection-timeout=500000 --valgrind-path=valgrind --valgrind-log-file=$(UXMPP_VALGRIND_LOG_FILE) \
	-- $(MULTI_REGRESS_OPTS) --schedule=$(uxmpp_abs_srcdir)/multi_1_schedule $(EXTRA_TESTS)

check-columnar-vg: all
	$(ux_regress_multi_check) --load-extension=uxmpp --valgrind \
	--ux_ctl-timeout=360 --connection-timeout=500000 --valgrind-path=valgrind --valgrind-log-file=$(UXMPP_VALGRIND_LOG_FILE) \
	-- $(MULTI_REGRESS_OPTS) --schedule=$(uxmpp_abs_srcdir)/columnar_schedule $(EXTRA_TESTS)

check-isolation: all  $(isolation_test_files)
	$(ux_regress_multi_check) --load-extension=uxmpp --isolationtester \
	-- $(MULTI_REGRESS_OPTS) --inputdir=$(uxmpp_abs_srcdir)/build --schedule=$(uxmpp_abs_srcdir)/isolation_schedule $(EXTRA_TESTS)

check-enterprise-isolation: all $(isolation_test_files)
	$(ux_regress_multi_check) --load-extension=uxmpp --isolationtester \
	-- $(MULTI_REGRESS_OPTS) --inputdir=$(uxmpp_abs_srcdir)/build --schedule=$(uxmpp_abs_srcdir)/enterprise_isolation_schedule $(EXTRA_TESTS)

check-enterprise-compatible-isolation: all $(isolation_test_files_compatible)
	$(ux_regress_multi_check_compatible) --load-extension=UXMPP --isolationtester \
	-- $(MULTI_REGRESS_OPTS_COMPASIBLE)  --inputdir=$(uxmpp_abs_srcdir)/compatible_testcase/build --schedule=$(uxmpp_abs_srcdir)/compatible_testcase/enterprise_isolation_schedule_compatible $(EXTRA_TESTS)  
# we have separate targets for logical replication tests because they take very long to complete
# hence this increases parallelism a lot without sacrifing any coverage.
check-enterprise-isolation-logicalrep-1: all $(isolation_test_files)
	$(ux_regress_multi_check) --load-extension=uxmpp --isolationtester \
	-- $(MULTI_REGRESS_OPTS) --inputdir=$(uxmpp_abs_srcdir)/build --schedule=$(uxmpp_abs_srcdir)/enterprise_isolation_logicalrep_1_schedule $(EXTRA_TESTS)

check-enterprise-isolation-logicalrep-2: all $(isolation_test_files)
	$(ux_regress_multi_check) --load-extension=uxmpp --isolationtester \
	-- $(MULTI_REGRESS_OPTS) --inputdir=$(uxmpp_abs_srcdir)/build --schedule=$(uxmpp_abs_srcdir)/enterprise_isolation_logicalrep_2_schedule $(EXTRA_TESTS)

check-enterprise-isolation-logicalrep-3: all $(isolation_test_files)
	$(ux_regress_multi_check) --load-extension=uxmpp --isolationtester \
	-- $(MULTI_REGRESS_OPTS) --inputdir=$(uxmpp_abs_srcdir)/build --schedule=$(uxmpp_abs_srcdir)/enterprise_isolation_logicalrep_3_schedule $(EXTRA_TESTS)

check-isolation-base: all  $(isolation_test_files)
	$(ux_regress_multi_check) --load-extension=uxmpp --isolationtester \
	-- $(MULTI_REGRESS_OPTS) --inputdir=$(uxmpp_abs_srcdir)/build --schedule=$(uxmpp_abs_srcdir)/base_isolation_schedule $(EXTRA_TESTS)

# ci takes regression.diffs output from another location, so copy diffs file at the end.
check-vanilla: all
	$(ux_regress_multi_check) --vanillatest || (cp $(vanilla_diffs_file) $(uxmpp_abs_srcdir)/regression.diffs && false)

check-multi-mx: all
	$(ux_regress_multi_check) --load-extension=uxmpp \
	-- $(MULTI_REGRESS_OPTS) --schedule=$(uxmpp_abs_srcdir)/multi_mx_schedule $(EXTRA_TESTS)

check-follower-cluster: all
	$(ux_regress_multi_check) --load-extension=uxmpp --follower-cluster \
	-- $(MULTI_REGRESS_OPTS) --schedule=$(uxmpp_abs_srcdir)/multi_follower_schedule $(EXTRA_TESTS)

check-operations: all
	$(ux_regress_multi_check) --load-extension=uxmpp \
	-- $(MULTI_REGRESS_OPTS) --schedule=$(uxmpp_abs_srcdir)/operations_schedule $(EXTRA_TESTS)

check-columnar: all
	$(ux_regress_multi_check) --load-extension=uxmpp_columnar --load-extension=uxmpp \
	-- $(MULTI_REGRESS_OPTS) --schedule=$(uxmpp_abs_srcdir)/columnar_schedule $(EXTRA_TESTS)

check-columnar-isolation: all  $(isolation_test_files)
	$(ux_regress_multi_check) --load-extension=uxmpp --isolationtester \
	-- $(MULTI_REGRESS_OPTS) --inputdir=$(uxmpp_abs_srcdir)/build --schedule=$(uxmpp_abs_srcdir)/columnar_isolation_schedule $(EXTRA_TESTS)

check-split: all
	$(ux_regress_multi_check) --load-extension=uxmpp \
	-- $(MULTI_REGRESS_OPTS) --schedule=$(uxmpp_abs_srcdir)/split_schedule $(EXTRA_TESTS)

check-failure: all
	$(ux_regress_multi_check) --load-extension=uxmpp --mitmproxy \
	-- $(MULTI_REGRESS_OPTS) --schedule=$(uxmpp_abs_srcdir)/failure_schedule $(EXTRA_TESTS)

check-failure-base: all
	$(ux_regress_multi_check) --load-extension=uxmpp --mitmproxy \
	-- $(MULTI_REGRESS_OPTS) --schedule=$(uxmpp_abs_srcdir)/failure_base_schedule $(EXTRA_TESTS)

check-enterprise-failure: all
	$(ux_regress_multi_check) --load-extension=uxmpp --mitmproxy \
	-- $(MULTI_REGRESS_OPTS) --schedule=$(uxmpp_abs_srcdir)/enterprise_failure_schedule $(EXTRA_TESTS)

check-ux-upgrade: all
	$(ux_upgrade_check) --old-bindir=$(old-bindir) --new-bindir=$(new-bindir) --uxxsdir=$(uxxsdir)

check-arbitrary-configs: all
	${arbitrary_config_check} --bindir=$(bindir) --uxxsdir=$(uxxsdir) --parallel=$(parallel) --configs=$(CONFIGS) --seed=$(seed)

check-arbitrary-base: all
	${arbitrary_config_check} --bindir=$(bindir) --uxxsdir=$(uxxsdir) --parallel=$(parallel) --configs=$(CONFIGS) --seed=$(seed) --base

check-uxmpp-upgrade: all
	$(uxmpp_upgrade_check) \
		--bindir=$(bindir) \
		--uxxsdir=$(uxxsdir) \
		--uxmpp-pre-tar=$(uxmpp-pre-tar) \
		--uxmpp-post-tar=$(uxmpp-post-tar)

check-uxmpp-upgrade-mixed: all
	$(uxmpp_upgrade_check) \
		--bindir=$(bindir) \
		--uxxsdir=$(uxxsdir) \
		--uxmpp-pre-tar=$(uxmpp-pre-tar) \
		--uxmpp-post-tar=$(uxmpp-post-tar) \
		--mixed

check-uxmpp-upgrade-local: all clean-upgrade-artifacts
	$(uxmpp_upgrade_check) \
		--bindir=$(bindir) \
		--uxxsdir=$(uxxsdir) \
		--uxmpp-old-version=$(uxmpp-old-version)

check-uxmpp-upgrade-mixed-local: all clean-upgrade-artifacts
	$(uxmpp_upgrade_check) \
		--bindir=$(bindir) \
		--uxxsdir=$(uxxsdir) \
		--uxmpp-old-version=$(uxmpp-old-version) \
		--mixed

# Begin added by jinshengqiang for #183446  at 2023/05/12 reviewer:huyuanni
check-multi-compatible: all
	$(ux_regress_multi_check_compatible) --load-extension=UXMPP \
	-- $(MULTI_REGRESS_OPTS_COMPASIBLE) --schedule=$(uxmpp_abs_srcdir)/compatible_testcase/multi_schedule_compatible $(EXTRA_TESTS)

check-multi-mx-compatible: all
	$(ux_regress_multi_check_compatible) --load-extension=UXMPP \
	-- $(MULTI_REGRESS_OPTS_COMPASIBLE) --schedule=$(uxmpp_abs_srcdir)/compatible_testcase/multi_mx_schedule_compatible $(EXTRA_TESTS)

check-worker-compatible: all
	$(ux_regress_multi_check_compatible) --load-extension=UXMPP \
	-- $(MULTI_REGRESS_OPTS_COMPASIBLE) --schedule=$(uxmpp_abs_srcdir)/compatible_testcase/worker_schedule_compatible $(EXTRA_TESTS)

check-operations-compatible: all
	$(ux_regress_multi_check_compatible) --load-extension=UXMPP \
	-- $(MULTI_REGRESS_OPTS_COMPASIBLE) --schedule=$(uxmpp_abs_srcdir)/compatible_testcase/operations_schedule_compatible $(EXTRA_TESTS)

check-follower-cluster-compatible: all
	$(ux_regress_multi_check_compatible) --load-extension=UXMPP --follower-cluster \
	-- $(MULTI_REGRESS_OPTS_COMPASIBLE) --schedule=$(uxmpp_abs_srcdir)/compatible_testcase/multi_follower_schedule_compatible $(EXTRA_TESTS)

# End added by jinshengqiang for #183446  at 2023/05/12 reviewer:huyuanni

clean-upgrade-artifacts:
	rm -rf $(uxmpp_abs_srcdir)/tmp_uxmpp_tarballs/ $(uxmpp_abs_srcdir)/tmp_uxmpp_upgrade/ /tmp/uxmpp_copy/

clean distclean maintainer-clean:
	rm -rf input/ output/
	rm -rf tmp_check/
	rm -rf compatible_testcase/tmp_check/
	rm -rf tmp_uxmpp_test/

