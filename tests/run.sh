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

# ---------------------------------------------------------------- libraries
# $1 = project name, remaining args = cinit options
library_runs_example() {
  local proj=$1; shift
  "$CINIT" "$proj" "$@" && (cd "$proj" && make run | grep -x '2 + 3 = 5')
}

static_c_library() {
  library_runs_example lib_static_c --type static && [[ -f lib_static_c/build/debug/liblib_static_c.a ]] \
    && [[ -f lib_static_c/include/lib_static_c/lib_static_c.h && -f lib_static_c/examples/demo.c ]]
}

shared_c_library() {
  library_runs_example lib_shared_c --type shared && [[ -f lib_shared_c/build/debug/liblib_shared_c.so ]]
}

static_cpp_library() {
  library_runs_example lib_static_cpp --cpp --type static \
    && [[ -f lib_static_cpp/include/lib_static_cpp/lib_static_cpp.hpp ]]
}

shared_cpp_library() {
  library_runs_example lib_shared_cpp --cpp --type shared
}

shared_library_found_from_any_dir() {
  # The example finds the .so through its RUNPATH, not the working directory
  (cd / && "$WORK/lib_shared_c/build/debug/examples/demo" | grep -x '2 + 3 = 5')
}

library_name_with_dashes() {
  library_runs_example my-lib.2 --type shared && grep -q 'my_lib_2_add' my-lib.2/include/my-lib.2/my-lib.2.h
}

library_release_build() {
  make -C lib_static_c release && [[ -f lib_static_c/build/release/liblib_static_c.a \
    && -x lib_static_c/build/release/examples/demo ]]
}

library_run_selects_example() {
  printf '%s\n' '#include <stdio.h>' 'int main(void) { puts("second"); return 0; }' > lib_static_c/examples/other.c
  (cd lib_static_c && make run EXAMPLE=other | grep -x second)
}

# ---------------------------------------------------------------- tests
# $1 = project name, remaining args = cinit options
tests_pass() {
  local proj=$1; shift
  "$CINIT" "$proj" --tests "$@" && (cd "$proj" && make test | grep 'All test programs passed')
}

app_tests_c()          { tests_pass t_app_c && [[ -f t_app_c/tests/test_calc.c && -f t_app_c/tests/test.h ]]; }
app_tests_cpp()        { tests_pass t_app_cpp --cpp && [[ -f t_app_cpp/tests/test_calc.cpp ]]; }
static_tests_c()       { tests_pass t_static_c --type static; }
shared_tests_c()       { tests_pass t_shared_c --type shared; }
static_tests_cpp()     { tests_pass t_static_cpp --cpp --type static; }
shared_tests_cpp()     { tests_pass t_shared_cpp --cpp --type shared; }

app_still_runs_with_tests() {
  (cd t_app_c && make run | grep 'Hello, world!')
}

failing_test_fails_make_test() {
  (
    cd t_app_c || exit 1
    printf '%s\n' '#include "calc.h"' '#include "test.h"' \
      'TEST(wrong) { CHECK_EQ_INT(add(2, 2), 5); }' \
      'int main(void) { RUN_TEST(wrong); return TEST_REPORT(); }' > tests/test_wrong.c
    out=$(make test 2>&1) && exit 1
    rm tests/test_wrong.c
    grep -q 'got 4, expected 5' <<<"$out" && grep -q '1 test program(s) failed' <<<"$out"
  )
}

test_helpers_all_work() {
  (
    cd t_app_c || exit 1
    printf '%s\n' '#include "test.h"' \
      'TEST(helpers) { CHECK(1 + 1 == 2); CHECK_EQ_STR("abc", "abc"); CHECK_NEAR(0.1 + 0.2, 0.3, 1e-9); }' \
      'int main(void) { RUN_TEST(helpers); return TEST_REPORT(); }' > tests/test_helpers.c
    make test | grep '3 checks, 0 failed'
  )
}

make_test_without_tests() {
  local out
  out=$(cd c_default && make test 2>&1) && return 1
  grep -q 'No tests found' <<<"$out"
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

expect_success "static C library runs its example"  static_c_library
expect_success "shared C library runs its example"  shared_c_library
expect_success "static C++ library runs its example" static_cpp_library
expect_success "shared C++ library runs its example" shared_cpp_library
expect_success "shared library is found from any directory" shared_library_found_from_any_dir
expect_success "library name with '-' and '.' works" library_name_with_dashes
expect_success "library release build"              library_release_build
expect_success "make run EXAMPLE= selects an example" library_run_selects_example

expect_success "--tests: C app tests pass"          app_tests_c
expect_success "--tests: C++ app tests pass"        app_tests_cpp
expect_success "--tests: static C library tests pass" static_tests_c
expect_success "--tests: shared C library tests pass" shared_tests_c
expect_success "--tests: static C++ library tests pass" static_tests_cpp
expect_success "--tests: shared C++ library tests pass" shared_tests_cpp
expect_success "app with tests still runs main"     app_still_runs_with_tests
expect_success "a failing test fails make test"     failing_test_fails_make_test
expect_success "CHECK, CHECK_EQ_STR, CHECK_NEAR work" test_helpers_all_work
expect_success "make test without tests reports it" make_test_without_tests

expect_failure "invalid --type is rejected"          "$CINIT" bad0 --type exe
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
