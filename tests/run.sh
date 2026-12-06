#!/usr/bin/env bash
# Smoke tests for cinit. Usage: tests/run.sh
set -uo pipefail

# Do not inherit flags such as -s from an outer `make test`
unset MAKEFLAGS MFLAGS MAKELEVEL

CINIT="$(cd "$(dirname "$0")/.." && pwd)/cinit"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
cd "$WORK" || exit 1

pass=0
fail=0
skip=0

ok()      { echo "ok    $1"; pass=$((pass + 1)); }
not_ok()  { echo "FAIL  $1"; fail=$((fail + 1)); }
expect_success() { local desc=$1; shift; if "$@" >/dev/null 2>&1; then ok "$desc"; else not_ok "$desc"; fi; }
expect_failure() { local desc=$1; shift; if "$@" >/dev/null 2>&1; then not_ok "$desc (expected an error)"; else ok "$desc"; fi; }

# ---------------------------------------------------------------- scenarios
default_c() {
  "$CINIT" c_default && (cd c_default && make run | grep 'Hello, world!')
}

cpp_project() {
  "$CINIT" cpp_default --cpp && (cd cpp_default && make run | grep 'Hello, world!')
}

std_option() {
  "$CINIT" cpp_std --cpp --std c++17 && grep -q 'CXXSTD *:= c++17' cpp_std/Makefile \
    && grep -qx -- '-std=c++17' cpp_std/compile_flags.txt && make -C cpp_std
}

std_equals_form() {
  "$CINIT" c_std --std=gnu11 && grep -q 'CSTD *:= gnu11' c_std/Makefile
}

lib_options() {
  "$CINIT" c_libs -lpthread --lib m --lib=dl \
    && grep -q 'PROJECT_LIBS := -lpthread -lm -ldl' c_libs/Makefile && make -C c_libs
}

options_before_name() {
  "$CINIT" --cpp --no-git cpp_order && [[ -f cpp_order/src/main.cpp ]]
}

subdirs_and_headers() {
  "$CINIT" c_tree && (
    cd c_tree || exit 1
    mkdir -p src/util
    printf '%s\n' 'int add(int a, int b);' > include/add.h
    printf '%s\n' '#include "add.h"' 'int add(int a, int b) { return a + b; }' > src/util/add.c
    printf '%s\n' '#include <stdio.h>' '#include "add.h"' \
      'int main(void) { printf("%d\n", add(2, 3)); }' > src/main.c
    make run | grep -x 5
  )
}

header_change_rebuilds() {
  # Age every file, then touch only the header: main.c must be recompiled
  # through the generated dependency file. No sleep, so no timing flakiness.
  (
    cd c_tree || exit 1
    make >/dev/null || exit 1
    find . -path ./.git -prune -o -type f -exec touch -d '2000-01-01 00:00' {} +
    touch include/add.h
    make | grep 'src/main.c'
  )
}

run_args() {
  "$CINIT" c_args && (
    cd c_args || exit 1
    printf '%s\n' '#include <stdio.h>' \
      'int main(int argc, char **argv) { (void)argv; printf("%d\n", argc); }' > src/main.c
    make run ARGS="a b" | grep -x 3
  )
}

release_build() {
  "$CINIT" c_release && make -C c_release release && [[ -x c_release/build/release/c_release ]]
}

asan_catches_overflow() {
  "$CINIT" c_asan && (
    cd c_asan || exit 1
    printf '%s\n' '#include <stdlib.h>' \
      'int main(void) { int *p = malloc(4 * sizeof *p); p[4] = 1; free(p); }' > src/main.c
    { make run 2>&1 || true; } | grep 'AddressSanitizer'
  )
}

no_git_no_vscode() {
  "$CINIT" c_bare --no-git --no-vscode && [[ ! -e c_bare/.git && ! -e c_bare/.vscode ]]
}

git_and_vscode_by_default() {
  [[ -d c_default/.git && -f c_default/.vscode/launch.json && -f c_default/.vscode/tasks.json ]]
}

cs50_option() {
  "$CINIT" c_cs50 --cs50 && grep -q 'PROJECT_LIBS := -lcs50' c_cs50/Makefile \
    && (cd c_cs50 && echo Ada | make run | grep 'Hello, Ada!')
}

help_option() {
  "$CINIT" --help | grep '^Usage: cinit'
}

# ---------------------------------------------------------------- run
expect_success "default C project builds and runs"   default_c
expect_success "C++ project builds and runs"         cpp_project
expect_success "--std sets the standard"             std_option
expect_success "--std=VALUE form works"              std_equals_form
expect_success "-l, --lib and --lib= link libraries" lib_options
expect_success "options may come before the name"    options_before_name
expect_success "subdirectories and include/ work"    subdirs_and_headers
expect_success "header change triggers a rebuild"    header_change_rebuilds
expect_success "make run passes ARGS"                run_args
expect_success "make release builds optimized binary" release_build
expect_success "ASan catches a heap overflow"        asan_catches_overflow
expect_success "git and .vscode are created by default" git_and_vscode_by_default
expect_success "--no-git and --no-vscode skip them"  no_git_no_vscode
expect_success "--help prints usage"                 help_option

if [[ -e /usr/local/lib/libcs50.so || -e /usr/lib/libcs50.so ]]; then
  expect_success "--cs50 links libcs50"              cs50_option
else
  echo "skip  --cs50 links libcs50 (libcs50 not installed)"; skip=$((skip + 1))
fi

expect_failure "positional 'cpp' is rejected"        "$CINIT" bad1 cpp
expect_failure "unknown option is rejected"          "$CINIT" bad2 --java
expect_failure "C standard with --cpp is rejected"   "$CINIT" bad3 --cpp --std c17
expect_failure "--lib without a value is rejected"   "$CINIT" bad4 --lib
expect_failure "name with a space is rejected"       "$CINIT" "bad name"
expect_failure "existing directory is rejected"      "$CINIT" c_default
expect_failure "missing name is rejected"            "$CINIT"

echo
echo "$pass passed, $fail failed, $skip skipped"
(( fail == 0 ))
