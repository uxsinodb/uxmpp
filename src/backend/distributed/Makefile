# Makefile for the UXmpp extension

uxmpp_subdir = src/backend/distributed
uxmpp_top_builddir = ../../..
safestringlib_srcdir = $(uxmpp_abs_top_srcdir)/vendor/safestringlib
safestringlib_builddir = $(uxmpp_top_builddir)/vendor/safestringlib/build
safestringlib_a = $(safestringlib_builddir)/libsafestring_static.a
safestringlib_sources = $(wildcard $(safestringlib_srcdir)/safeclib/*)

MODULE_big = uxmpp
EXTENSION = uxmpp

# function sqlfilebackup() 
# 回退部分不应该转换为大写的字符串
# "s#'R'#'r'#g" relkind
# "s#'T'#'t'#g" repmodel
define sqlfilebackup
	@sed -i "s#\\\\D+#\\\\d+#g" $(1)
	@sed -i "s#\\\\ECHO#\\\\echo#g" $(1)
	@sed -i "s#\\\\QUIT#\\\\quit#g" $(1)
	@sed -i "s#'N'#'n'#g" $(1)
	@sed -i "s#AS 'UXMPP'#AS 'uxmpp'#g" $(1)
	@sed -i "s#'OBJECT'#'object'#g" $(1)
	@sed -i "s#'NULL'#'null'#g" $(1)
	@sed -i "s#'TABLE CONSTRAINT'#'table constraint'#g" $(1)
	@sed -i "s#'FOREIGN TABLE'#'foreign table'#g" $(1)
	@sed -i "s#'TABLE'#'table'#g" $(1)
	@sed -i "s#'SEQUENCE'#'sequence'#g" $(1)
	@sed -i "s#'VIEW'#'view'#g" $(1)
	@sed -i "s#'MATERIALIZED VIEW'#'materialized view'#g" $(1)
	@sed -i "s#'INDEX'#'index'#g" $(1)
	@sed -i "s#'R'#'r'#g" $(1)
	@sed -i "s#'I'#'i'#g" $(1)
	@sed -i "s#'S'#'s'#g" $(1)
	@sed -i "s#'T'#'t'#g" $(1)
	@sed -i "s#'V'#'v'#g" $(1)
	@sed -i "s#'M'#'m'#g" $(1)
	@sed -i "s#'C'#'c'#g" $(1)
	@sed -i "s#'F'#'f'#g" $(1)
	@sed -i "s#'P'#'p'#g" $(1)
	@sed -i "s#'E'#'e'#g" $(1)
	@sed -i "s#'NEVER'#'never'#g" $(1)
	@sed -i "s#'ALWAYS'#'always'#g" $(1)
	@sed -i 's#MESSAGE TEXT NOT NULL DEFAULT ''#MESSAGE TEXT DEFAULT ''#g' $(1) 
endef

## The filename of the sql source file
template_sql_files = $(patsubst $(uxmpp_abs_srcdir)/%,%,$(wildcard $(uxmpp_abs_srcdir)/sql/*.sql))

## The filename of the sql source file (downgrades)
template_downgrade_sql_files = $(patsubst $(uxmpp_abs_srcdir)/sql/downgrades/%,%,$(wildcard $(uxmpp_abs_srcdir)/sql/downgrades/*.sql))

## The file name of the sql source file is spliced into the build below
generated_sql_files = $(patsubst %,$(uxmpp_abs_srcdir)/build/%,$(template_sql_files))
generated_sql_files_compatible = $(patsubst sql/%,$(uxmpp_abs_srcdir)/build/sql_compatible/%,$(template_sql_files))

generated_downgrade_sql_files += $(patsubst %,$(uxmpp_abs_srcdir)/build/sql/%,$(template_downgrade_sql_files))
generated_downgrade_sql_files_compatible += $(patsubst %,$(uxmpp_abs_srcdir)/build/sql_compatible/%,$(template_downgrade_sql_files))
# All uxmpp--*.sql files that are used to upgrade between versions

DATA_built = $(generated_sql_files)
DATA_built_compatible = $(generated_sql_files_compatible)
EXTRA_CLEAN = $(generated_downgrade_sql_files) + $(generated_downgrade_sql_files_compatible)

# directories with source files
SUBDIRS = . commands connection ddl deparser executor metadata operations planner progress relay replication safeclib shardsplit test transaction utils worker clock
#SUBDIRS = . commands connection ddl deparser executor metadata operations planner progress relay safeclib test transaction utils worker
# columnar modules
#SUBDIRS += ../columnar
# enterprise modules
SUBDIRS +=

# Symlinks are not copied over to the build directory if a separete build
# directory is used during configure (such as on CI)
ENSURE_SUBDIRS_EXIST := $(shell mkdir -p $(SUBDIRS))

# That patsubst rule searches all directories listed in SUBDIRS for .c
# files, and adds the corresponding .o files to OBJS
OBJS += \
	$(patsubst $(uxmpp_abs_srcdir)/%.c,%.o,$(foreach dir,$(SUBDIRS), $(sort $(wildcard $(uxmpp_abs_srcdir)/$(dir)/*.c))))

# be explicit about the default target
all:

NO_UXXS = 1

SHLIB_LINK = $(libuxsql)

include $(uxmpp_top_builddir)/Makefile.global

# make sure uxmpp_version.o is recompiled whenever any change is made to the binary or any
# other artifact being installed to reflect the correct gitref for every build
UXMPP_VERSION_INVALIDATE := $(filter-out utils/uxmpp_version.o,$(OBJS))

UXMPP_VERSION_INVALIDATE += $(generated_sql_files)
UXMPP_VERSION_INVALIDATE += $(generated_sql_files_compatible)

ifneq ($(wildcard $(uxmpp_top_builddir)/.git/.*),)
        UXMPP_VERSION_INVALIDATE += $(uxmpp_top_builddir)/.git/index
endif
utils/uxmpp_version.o: $(UXMPP_VERSION_INVALIDATE)

SHLIB_LINK += $(filter -lssl -lcrypto -lssleay32 -leay32, $(LIBS))

override CPPFLAGS += -I$(libuxsql_srcdir) -I$(safestringlib_srcdir)/include

SQL_DEPDIR=.deps/sql
SQL_DEPDIR_COMPATIBLE=.deps/sql_compatible
SQL_BUILDDIR=build/sql
SQL_BUILDDIR_COMPATIBLE=build/sql_compatible

$(generated_sql_files): $(uxmpp_abs_srcdir)/build/sql/%: sql/%
	@mkdir -p $(uxmpp_abs_srcdir)/$(SQL_DEPDIR) $(uxmpp_abs_srcdir)/$(SQL_BUILDDIR)
	@# -MF is used to store dependency files(.Po) in another directory for separation
	@# -MT is used to change the target of the rule emitted by dependency generation.
	@# -P is used to inhibit generation of linemarkers in the output from the preprocessor.
	@# -undef is used to not predefine any system-specific or GCC-specific macros.
	@# `man cpp` for further information
	cd $(uxmpp_abs_srcdir) && cpp -undef -w -P -MMD -MP -MF$(SQL_DEPDIR)/$(*F).Po -MT$@ $< > $@

$(generated_sql_files_compatible): $(uxmpp_abs_srcdir)/build/sql_compatible/%: sql/%
	@mkdir -p $(uxmpp_abs_srcdir)/$(SQL_DEPDIR_COMPATIBLE) $(uxmpp_abs_srcdir)/$(SQL_BUILDDIR_COMPATIBLE)
	@# -MF is used to store dependency files(.Po) in another directory for separation
	@# -MT is used to change the target of the rule emitted by dependency generation.
	@# -P is used to inhibit generation of linemarkers in the output from the preprocessor.
	@# -undef is used to not predefine any system-specific or GCC-specific macros.
	@# `man cpp` for further information
	@# 通过 tr 命令, 在重定向时将sql文件修改为纯大写文件
	cd $(uxmpp_abs_srcdir) && cpp -undef -w -P -MMD -MP -MF$(SQL_DEPDIR_COMPATIBLE)/$(*F).Po -MT$@ $< | tr 'a-z' 'A-Z' > $@
	$(call sqlfilebackup, $@)

$(generated_downgrade_sql_files): $(uxmpp_abs_srcdir)/build/sql/%: sql/downgrades/%
	@mkdir -p $(uxmpp_abs_srcdir)/$(SQL_DEPDIR) $(uxmpp_abs_srcdir)/$(SQL_BUILDDIR)
	@# -MF is used to store dependency files(.Po) in another directory for separation
	@# -MT is used to change the target of the rule emitted by dependency generation.
	@# -P is used to inhibit generation of linemarkers in the output from the preprocessor.
	@# -undef is used to not predefine any system-specific or GCC-specific macros.
	@# `man cpp` for further information
	cd $(uxmpp_abs_srcdir) && cpp -undef -w -P -MMD -MP -MF$(SQL_DEPDIR)/$(*F).Po -MT$@ $< > $@

$(generated_downgrade_sql_files_compatible): $(uxmpp_abs_srcdir)/build/sql_compatible/%: sql/downgrades/%
	@mkdir -p $(uxmpp_abs_srcdir)/$(SQL_DEPDIR_COMPATIBLE) $(uxmpp_abs_srcdir)/$(SQL_BUILDDIR_COMPATIBLE)
	@# -MF is used to store dependency files(.Po) in another directory for separation
	@# -MT is used to change the target of the rule emitted by dependency generation.
	@# -P is used to inhibit generation of linemarkers in the output from the preprocessor.
	@# -undef is used to not predefine any system-specific or GCC-specific macros.
	@# `man cpp` for further information
	@# 通过 tr 命令, 在重定向时将sql文件修改为纯大写文件
	cd $(uxmpp_abs_srcdir) && cpp -undef -w -P -MMD -MP -MF$(SQL_DEPDIR_COMPATIBLE)/$(*F).Po -MT$@ $< | tr 'a-z' 'A-Z' > $@
	$(call sqlfilebackup, $@)

SQL_Po_files := $(wildcard $(SQL_DEPDIR)/*.Po)
ifneq (,$(SQL_Po_files))
include $(SQL_Po_files)
endif

.PHONY: clean-full install install-downgrades install-downgrades-compatible install-all

cleanup-before-install:
	find $(DESTDIR)$(datadir)/$(datamoduledir) -name "uxmpp--*" ! -name uxmpp--11.0-3--11.0-2.sql -exec rm -f {} \;
	find $(DESTDIR)$(datadir)/extension_compatible -name "uxmpp--*" ! -name uxmpp--11.0-3--11.0-2.sql -exec rm -f {} \;
	rm -rf UXMPP.so
	#rm -f $(DESTDIR)$(datadir)/$(datamoduledir)/uxmpp--* !($(DESTDIR)$(datadir)/$(datamoduledir)/uxmpp--11.0-3--11.0-2.sql)
	#rm -f $(DESTDIR)$(datadir)/extension_compatible/uxmpp--* !($(DESTDIR)$(datadir)/$(datamoduledir)/uxmpp--11.0-3--11.0-2.sql)

install: cleanup-before-install

# install and install-downgrades should be run sequentially
install-all: install
	$(MAKE) install-downgrades-compatible
	$(MAKE) install-downgrades
	# cp -rf uxmpp.so UXMPP.so
	# cp -rf UXMPP.so $(DESTDIR)$(datadir)/../lib

install-downgrades: $(generated_downgrade_sql_files)
	$(INSTALL_DATA) $(generated_downgrade_sql_files) '$(DESTDIR)$(datadir)/$(datamoduledir)/'

install-downgrades-compatible: $(generated_downgrade_sql_files_compatible)
	$(INSTALL_DATA) $(generated_downgrade_sql_files_compatible) '$(DESTDIR)$(datadir)/extension_compatible/'

clean-full:
	$(MAKE) clean
	rm -rf $(safestringlib_builddir)
