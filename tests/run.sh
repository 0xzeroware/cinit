#!/usr/bin/env bash
# Smoke tests for cinit. Usage: tests/run.sh
set -uo pipefail

# Do not inherit flags such as -s from an outer `make test`
unset MAKEFLAGS MFLAGS MAKELEVEL

REPO="$(cd "$(dirname "$0")/.." && pwd)"
CINIT="$REPO/cinit"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
cd "$WORK" || exit 1

# Never pick up the user's own defaults
export CINIT_CONFIG="$WORK/no-config"

pass=0
fail=0
skip=0

ok()      { echo "ok    $1"; pass=$((pass + 1)); }
not_ok()  { echo "FAIL  $1"; fail=$((fail + 1)); }
skipped() { echo "skip  $1"; skip=$((skip + 1)); }
expect_success() { local desc=$1; shift; if "$@" >/dev/null 2>&1; then ok "$desc"; else not_ok "$desc"; fi; }
expect_failure() { local desc=$1; shift; if "$@" >/dev/null 2>&1; then not_ok "$desc (expected an error)"; else ok "$desc"; fi; }
have() { command -v "$1" >/dev/null 2>&1; }

# needs <tool> <description> <test...>: run the test only when the tool is installed
needs() {
  local tool=$1 desc=$2; shift 2
  if have "$tool"; then expect_success "$desc" "$@"; else skipped "$desc ($tool not installed)"; fi
}

# needs_pkg <pkg-config package> <description> <test...>
needs_pkg() {
  local pkg=$1 desc=$2; shift 2
  if have pkg-config && pkg-config --exists "$pkg"; then expect_success "$desc" "$@"; else skipped "$desc ($pkg development files not installed)"; fi
}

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

# ---------------------------------------------------------------- version, help
version_option()  { "$CINIT" --version | grep -x 'cinit [0-9]*\.[0-9]*\.[0-9]*'; }
help_lists_types() { "$CINIT" --help | grep 'header-only'; }
make_help()       { (cd c_default && make help | grep 'make coverage'); }

# ---------------------------------------------------------------- quality targets
quality_projects() { "$CINIT" q_c --tests && "$CINIT" q_cpp --cpp --type static --tests; }

format_check_fresh() { (cd q_c && make format-check) && (cd q_cpp && make format-check); }

format_fixes_style() {
  (
    cd q_c || exit 1
    printf '%s\n' '#include "calc.h"' 'int add(int a,int b){return a+b;}' > src/calc.c
    make format-check && exit 1
    make format && make format-check && grep -qx '    return a + b;' src/calc.c
  )
}

lint_fresh() { (cd q_c && make lint) && (cd q_cpp && make lint); }

lint_finds_bug() {
  "$CINIT" q_bug && (
    cd q_bug || exit 1
    printf '%s\n' '#include <stdlib.h>' \
      'int main(void) { int *p = malloc(sizeof *p); free(p); return *p; }' > src/main.c
    ! make lint
  )
}

coverage_report() { (cd q_c && make coverage | grep -E '100\.00%.*src/calc\.c'); }

memcheck_clean() { (cd q_c && make memcheck | grep 'No memory errors found'); }

memcheck_finds_leak() {
  "$CINIT" q_leak && (
    cd q_leak || exit 1
    printf '%s\n' '#include <stdlib.h>' \
      'int main(void) { void *p = malloc(64); (void)p; return 0; }' > src/main.c
    ! make memcheck
  )
}

watch_rebuilds() {
  "$CINIT" q_watch --tests && (
    cd q_watch || exit 1
    timeout 60 make watch > watch.log 2>&1 &
    local pid=$! passes=0
    for _ in $(seq 120); do grep -q 'All test programs passed' watch.log && break; sleep 0.25; done
    sleep 1.1
    printf '%s\n' '#include "calc.h"' '' 'int add(int a, int b)' '{' '    return b + a;' '}' > src/calc.c
    for _ in $(seq 120); do
      passes=$(grep -c 'All test programs passed' watch.log)
      [ "$passes" -ge 2 ] && break
      sleep 0.25
    done
    kill "$pid" 2>/dev/null; wait "$pid" 2>/dev/null
    [ "$passes" -ge 2 ]
  )
}

# ---------------------------------------------------------------- install
install_app() {
  (cd q_c && make install PREFIX=/usr DESTDIR="$WORK/destdir") \
    && "$WORK/destdir/usr/bin/q_c" | grep 'Hello, world!'
}

install_library_pkg_config() {
  "$CINIT" pkglib --type shared && (cd pkglib && make install PREFIX="$WORK/prefix") \
    && PKG_CONFIG_PATH="$WORK/prefix/lib/pkgconfig" pkg-config --libs pkglib | grep -- '-lpkglib' \
    && "$CINIT" pkguser --pkg pkglib \
    && printf '%s\n' '#include <stdio.h>' '#include "pkglib/pkglib.h"' \
         'int main(void) { printf("%d\n", pkglib_add(40, 2)); return 0; }' > pkguser/src/main.c \
    && (cd pkguser && PKG_CONFIG_PATH="$WORK/prefix/lib/pkgconfig" LD_LIBRARY_PATH="$WORK/prefix/lib" make run | grep -x 42)
}

uninstall_library() {
  (cd pkglib && make uninstall PREFIX="$WORK/prefix") && [[ -z $(find "$WORK/prefix" -type f) ]]
}

header_only_install() {
  "$CINIT" ho_inst --type header-only && (cd ho_inst && make install PREFIX="$WORK/ho") \
    && [[ -f $WORK/ho/include/ho_inst/ho_inst.h ]] && ! grep -q '^Libs:' "$WORK/ho/lib/pkgconfig/ho_inst.pc"
}

# ---------------------------------------------------------------- header-only
header_only_c() {
  library_runs_example ho_c --type header-only && [[ -z $(find ho_c/src -type f) ]]
}
header_only_cpp_tests() { tests_pass ho_cpp --cpp --type header-only; }

# ---------------------------------------------------------------- templates
cli_template_c() {
  "$CINIT" cli_c --template cli && (
    cd cli_c || exit 1
    make run ARGS="--help" | grep -- '--verbose' \
      && make run ARGS="--version" | grep -x 'cli_c 0.1.0' \
      && make run ARGS="-v a b" | grep -x 'input: b' \
      && ! make run ARGS="--bogus"
  )
}

cli_template_cpp() {
  "$CINIT" cli_cpp --cpp --template cli && (
    cd cli_cpp || exit 1
    make run ARGS="--help" | grep -- '--verbose' \
      && make run ARGS="--version" | grep -x 'cli_cpp 0.1.0' \
      && make run ARGS="--output=x a b" | grep -x 'input: b' \
      && ! make run ARGS="--bogus"
  )
}

ncurses_template_c()   { "$CINIT" nc_c --template ncurses && make -C nc_c; }
ncurses_template_cpp() { "$CINIT" nc_cpp --cpp --template ncurses && make -C nc_cpp; }
sdl_template_c()       { "$CINIT" sdl_c --template sdl && make -C sdl_c; }
sdl_template_cpp()     { "$CINIT" sdl_cpp --cpp --template sdl && make -C sdl_cpp; }

# ---------------------------------------------------------------- --here
here_empty_dir() {
  mkdir here_empty && (cd here_empty && "$CINIT" . && make run | grep 'Hello, world!')
}

here_keeps_existing() {
  mkdir here_existing && (
    cd here_existing || exit 1
    mkdir src
    printf '%s\n' '#include <stdio.h>' 'int main(void) { puts("mine"); return 0; }' > src/app.c
    printf '%s\n' '*.o' > .gitignore
    printf '%s\n' 'keep me' > README.md
    "$CINIT" --here --tests \
      && [[ ! -e src/main.c && -f tests/test.h ]] \
      && grep -qx 'keep me' README.md \
      && grep -qxF '*.o' .gitignore && grep -qx 'build/' .gitignore \
      && make run | grep -x mine
  )
}

here_keeps_makefile() {
  mkdir here_mk && (cd here_mk && printf 'all:\n\t@echo custom\n' > Makefile && "$CINIT" . && grep -q custom Makefile)
}

# ---------------------------------------------------------------- config file
config_defaults() {
  printf '%s\n' '# defaults' '--cpp --tests' '--std c++17  # trailing comment' > cfg_ok
  CINIT_CONFIG="$WORK/cfg_ok" "$CINIT" cfg1 \
    && [[ -f cfg1/src/main.cpp && -d cfg1/tests ]] && grep -q 'CXXSTD *:= c++17' cfg1/Makefile
}

config_cli_overrides() {
  CINIT_CONFIG="$WORK/cfg_ok" "$CINIT" cfg2 --c --no-tests \
    && [[ -f cfg2/src/main.c && ! -d cfg2/tests ]] && grep -q 'CSTD *:= c17' cfg2/Makefile
}

config_ignored_with_flag() { CINIT_CONFIG="$WORK/cfg_ok" "$CINIT" cfg3 --no-config && [[ -f cfg3/src/main.c ]]; }
config_rejects_words()     { printf '%s\n' 'oops' > cfg_bad; ! CINIT_CONFIG="$WORK/cfg_bad" "$CINIT" cfg4; }
config_rejects_here()      { printf '%s\n' '--here' > cfg_bad2; ! CINIT_CONFIG="$WORK/cfg_bad2" "$CINIT" cfg5; }

config_xdg_location() {
  mkdir -p xdg/cinit && printf '%s\n' '--cpp' > xdg/cinit/config \
    && (unset CINIT_CONFIG; XDG_CONFIG_HOME="$WORK/xdg" "$CINIT" cfg6) && [[ -f cfg6/src/main.cpp ]]
}

# ---------------------------------------------------------------- --update
update_refreshes_rules() {
  "$CINIT" upd && (
    cd upd || exit 1
    sed -i 's/^CSTD         := c17$/CSTD         := c11/' Makefile
    awk -v m='# Generic build rules: no need to edit below this line.' \
      '$0 == m { print; print "old-rules: ;"; exit } { print }' Makefile > Makefile.tmp && mv Makefile.tmp Makefile
    rm .clang-format
    "$CINIT" --update \
      && grep -q '^CSTD *:= c11' Makefile && grep -q 'old-rules' Makefile.bak && ! grep -q 'old-rules' Makefile \
      && [[ -f .clang-format ]] && make run | grep 'Hello, world!' \
      && "$CINIT" --update | grep 'already up to date'
  )
}

update_from_parent()     { "$CINIT" --update upd | grep 'already up to date'; }
update_rejects_foreign() { mkdir foreign && printf 'all:\n' > foreign/Makefile && ! "$CINIT" --update foreign; }

# ---------------------------------------------------------------- --cmake
cmake_build() {
  # $1 = project, $2 = program to run, remaining = cinit options
  local proj=$1 program=$2; shift 2
  "$CINIT" "$proj" --tests --cmake "$@" && (
    cd "$proj" || exit 1
    cmake -S . -B build/cmake && cmake --build build/cmake \
      && ctest --test-dir build/cmake | grep '100% tests passed' \
      && "./build/cmake/$program"
  )
}

cmake_app()         { cmake_build cm_app cm_app; }
cmake_shared_lib()  { cmake_build cm_lib examples/demo --cpp --type shared; }
cmake_header_only() { cmake_build cm_ho examples/demo --type header-only; }

# ---------------------------------------------------------------- completions, install.sh, packaging
bash_completion_works() {
  (
    # shellcheck source=/dev/null
    source "$REPO/completions/cinit.bash"
    COMP_WORDS=(cinit app --type s); COMP_CWORD=3; _cinit
    [[ "${COMPREPLY[*]}" == "static shared" ]] || exit 1
    COMP_WORDS=(cinit --tem); COMP_CWORD=1; _cinit
    [[ "${COMPREPLY[*]}" == "--template" ]]
  )
}

zsh_completion_syntax() { zsh -n "$REPO/completions/_cinit"; }

install_script() {
  CINIT_BASE_URL="file://$REPO" PREFIX="$WORK/inst" bash "$REPO/install.sh" \
    && "$WORK/inst/bin/cinit" --version | grep cinit \
    && [[ -f $WORK/inst/share/bash-completion/completions/cinit && -f $WORK/inst/share/zsh/site-functions/_cinit ]]
}

deb_package() {
  mkdir -p debsrc && cp -r "$REPO"/{cinit,completions,packaging,LICENSE,Makefile} debsrc/ \
    && make -C debsrc deb \
    && dpkg-deb -c debsrc/dist/cinit_*_all.deb | grep './usr/bin/cinit'
}

repo_install_destdir() {
  make -C "$REPO" install PREFIX=/usr DESTDIR="$WORK/repo-destdir" \
    && [[ -x $WORK/repo-destdir/usr/bin/cinit && -f $WORK/repo-destdir/usr/share/zsh/site-functions/_cinit ]]
}

# ---------------------------------------------------------------- VS Code
vscode_cpp_properties() {
  "$CINIT" vs_c --cs50 && "$CINIT" vs_cpp --cpp --std gnu++17 \
    && grep -qF 'workspaceFolder}/include"' vs_c/.vscode/c_cpp_properties.json \
    && grep -q '"cStandard": "c17"' vs_c/.vscode/c_cpp_properties.json \
    && grep -q '"cppStandard": "gnu++17"' vs_cpp/.vscode/c_cpp_properties.json \
    && grep -q '"compilerPath": "/' vs_c/.vscode/c_cpp_properties.json \
    && grep -q 'ms-vscode.cpptools' vs_c/.vscode/extensions.json
}

vscode_json_valid() {
  local f
  for f in vs_c/.vscode/*.json vs_cpp/.vscode/*.json; do python3 -m json.tool "$f" >/dev/null || return 1; done
}

update_adds_vscode_files() {
  rm vs_c/.vscode/c_cpp_properties.json vs_c/.vscode/extensions.json \
    && "$CINIT" --update vs_c | grep 'Added vs_c/.vscode/c_cpp_properties.json' \
    && [[ -f vs_c/.vscode/extensions.json ]]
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

expect_success "--version prints the version"       version_option
expect_success "--help lists project types"         help_lists_types
expect_success "make help lists commands"           make_help

expect_success "projects for quality checks"        quality_projects
needs clang-format "fresh projects pass format-check" format_check_fresh
needs clang-format "make format fixes the style"    format_fixes_style
needs clang-tidy "fresh projects pass make lint"    lint_fresh
needs clang-tidy "make lint finds a use-after-free" lint_finds_bug
needs gcov "make coverage reports line coverage"    coverage_report
needs valgrind "make memcheck passes clean code"    memcheck_clean
needs valgrind "make memcheck finds a leak"         memcheck_finds_leak
needs timeout "make watch rebuilds on changes"      watch_rebuilds

expect_success "make install installs the app"      install_app
needs pkg-config "installed library works via --pkg" install_library_pkg_config
needs pkg-config "make uninstall removes the library" uninstall_library
expect_success "header-only install has no Libs"    header_only_install

expect_success "header-only C library runs its example" header_only_c
expect_success "--tests: header-only C++ library"   header_only_cpp_tests

expect_success "--template cli (C)"                 cli_template_c
expect_success "--template cli (C++)"               cli_template_cpp
needs_pkg ncurses "--template ncurses builds (C)"   ncurses_template_c
needs_pkg ncurses "--template ncurses builds (C++)" ncurses_template_cpp
needs_pkg sdl2 "--template sdl builds (C)"          sdl_template_c
needs_pkg sdl2 "--template sdl builds (C++)"        sdl_template_cpp

expect_success "cinit . initializes an empty dir"   here_empty_dir
expect_success "--here keeps existing files"        here_keeps_existing
expect_success "--here keeps an existing Makefile"  here_keeps_makefile

expect_success "config file sets defaults"          config_defaults
expect_success "command line overrides config"      config_cli_overrides
expect_success "--no-config ignores the config"     config_ignored_with_flag
expect_success "config rejects bare words"          config_rejects_words
expect_success "config rejects --here"              config_rejects_here
expect_success "config is read from XDG_CONFIG_HOME" config_xdg_location

expect_success "--update refreshes rules, keeps settings" update_refreshes_rules
expect_success "--update <dir> works"               update_from_parent
expect_success "--update rejects foreign Makefiles" update_rejects_foreign

needs cmake "--cmake: app builds and ctest passes"  cmake_app
needs cmake "--cmake: shared C++ library"           cmake_shared_lib
needs cmake "--cmake: header-only library"          cmake_header_only

expect_success "bash completion"                    bash_completion_works
needs zsh "zsh completion syntax"                   zsh_completion_syntax
needs curl "install.sh installs cinit"              install_script
needs dpkg-deb "make deb builds a package"          deb_package
expect_success "repo make install honors DESTDIR"   repo_install_destdir

expect_success "VS Code C/C++ IntelliSense config"  vscode_cpp_properties
needs python3 "generated .vscode JSON is valid"     vscode_json_valid
expect_success "--update adds missing VS Code files" update_adds_vscode_files

expect_failure "invalid --type is rejected"          "$CINIT" bad0 --type exe
expect_failure "--template with a library is rejected" "$CINIT" bad5 --type static --template cli
expect_failure "--template with --cs50 is rejected" "$CINIT" bad6 --template cli --cs50
expect_failure "unknown template is rejected"       "$CINIT" bad7 --template gtk
expect_failure "--here with a name is rejected"     "$CINIT" --here bad8
expect_failure "reserved CMake name is rejected"    "$CINIT" test --cmake
expect_failure "--update elsewhere is rejected"     "$CINIT" bad9 --update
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
