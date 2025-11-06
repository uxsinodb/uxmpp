uxmpp_top_builddir = ../../..

PROGRAM = ux_send_cancellation
UXFILEDESC = "ux_send_cancellation sends a custom cancellation message"
OBJS = $(uxmpp_abs_srcdir)/src/bin/ux_send_cancellation/ux_send_cancellation.o
UX_CPPFLAGS = -I$(libuxsql_srcdir)
UX_LIBS_INTERNAL = $(libuxsql_uxport)
UX_LDFLAGS += $(LDFLAGS)

include $(uxmpp_top_builddir)/Makefile.global

# We reuse all the UXmpp flags (incl. security flags), but we are building a program not a shared library
# We sometimes build UXmpp with a newer version of gcc than Uxdb was built
# with and this breaks LTO (link-time optimization). Even if disabling it can
# have some perf impact this is ok because ux_send_cancellation is only used
# for tests anyway.
override CFLAGS := $(filter-out -shared, $(CFLAGS)) -fno-lto

# Filter out unneeded dependencies
override LIBS := $(filter-out -lz -lreadline -ledit -ltermcap -lncurses -lcurses -lpam, $(LIBS))

clean: clean-ux_send_cancellation
clean-ux_send_cancellation:
	rm -f $(PROGRAM) $(OBJS)
