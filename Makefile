# Builds with GCC or tcc, the Tiny C Compiler, picked by CC. Executables go
# into OUT, everything else into OUT/obj.
#   make                         release top.exe with GCC, in .
#   make debug | test | clean
#   CC=tcc make test
#   make CC=tcc OUT=foo debug
ifeq ($(origin CC),default)
CC       = gcc
endif
OUT     ?= .
OBJ      = $(OUT)/obj
# Names the compiler that built the programs, so that switching compilers
# rebuilds. Rewritten whenever its content differs, so the next make notices.
STAMP    = $(OBJ)/cc
ifneq ($(MAKECMDGOALS),clean)
$(shell mkdir -p $(OBJ); echo '$(CC)' | cmp -s - $(STAMP) || echo '$(CC)' > $(STAMP))
endif

ifneq ($(findstring tcc,$(notdir $(CC))),)
# The release build links no C runtime, like GCC's. The debug build and the
# tests use tcc's bounds checker (-b), which needs tcc's own runtime (see
# base.c), so they do not get -nostdlib.
CFLAGS   = -std=c11 -Wall
RELEASE  = -nostdlib -Wl,-e,mainCRTStartup -Wl,-subsystem=console
DEBUG    = -b -bt -g -DDEBUG
# tcc's bundled kernel32.def predates GetTickCount64 and
# GlobalMemoryStatusEx, so kernel32x.def adds them.
LIBS     = -lkernel32 -L. -lkernel32x -ltcc1 -lntdll
EXTRA    = kernel32x.def
# -b makes tcc write the exports of every program next to it.
TIDY     = @rm -f $(@:.exe=.def)
else
CFLAGS   = -std=c11 -nostdlib \
           -Wall -Wextra -Wconversion -Wno-sign-conversion -Wno-unused-function \
           -Wdouble-promotion -Wshadow -Wnull-dereference -Wstrict-prototypes -Wvla
# Release only: debuggers and profilers need the unwind tables to walk the
# stack on x64 Windows.
RELEASE  = -O2 -s -fno-asynchronous-unwind-tables
DEBUG    = -g3 -DDEBUG -fsanitize=undefined -fsanitize=bounds-strict \
           -fsanitize-trap -ftrivial-auto-var-init=pattern
# libgcc for ___chkstk_ms, which frames over a page call. -nostdlib keeps
# msvcrt out, so a stray libc call is a link error rather than an import.
LIBS     = -lkernel32 -lntdll -lgcc
EXTRA    =
TIDY     =
endif

SRC      = base.c win32.c sample.c ui.c
EXES     = $(OUT)/top.exe $(OUT)/top-debug.exe $(OUT)/top-test.exe

.DEFAULT_GOAL := release
release: $(OUT)/top.exe
debug: $(OUT)/top-debug.exe

$(OUT)/top.exe: main.c $(SRC) $(EXTRA) $(STAMP)
	$(CC) $(CFLAGS) $(RELEASE) -o $@ main.c $(LIBS)
	$(TIDY)

$(OUT)/top-debug.exe: main.c $(SRC) $(EXTRA) $(STAMP)
	$(CC) $(CFLAGS) $(DEBUG) -o $@ main.c $(LIBS)
	$(TIDY)

$(OUT)/top-test.exe: test.c $(SRC) $(EXTRA) $(STAMP)
	$(CC) $(CFLAGS) $(DEBUG) -o $@ test.c $(LIBS)
	$(TIDY)

# Under tcc's bounds checker the tests pick a smaller default, see test.c.
test: $(OUT)/top-test.exe
	$(OUT)/top-test.exe

clean:
	rm -f $(EXES)
	rm -rf $(OBJ)

.PHONY: release debug test clean
