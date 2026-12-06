# cinit

[![CI](https://github.com/0xzeroware/cinit/actions/workflows/ci.yml/badge.svg)](https://github.com/0xzeroware/cinit/actions/workflows/ci.yml)

Scaffold C and C++ projects that build, run, test and debug without writing a Makefile.

```bash
cinit hello
cd hello
make run
```

`cinit` creates a ready-to-use project with a generic Makefile that finds your
sources automatically, tracks header dependencies and turns on AddressSanitizer
and UndefinedBehaviorSanitizer in debug builds. It can create applications,
static, shared or header-only libraries, add unit tests with a dependency-free
test helper, and start from templates for command-line tools, ncurses and SDL2
apps. Every project gets targets for testing, debugging, memory checking,
coverage, static analysis, formatting, file watching and installation, plus
clangd and VS Code configuration.

## Requirements

- Linux or WSL (macOS is untested: it needs GNU make 3.82+ and bash 4.4+ from Homebrew)
- `bash`, `make`, and `clang` or `gcc` (clang is preferred when both are installed)
- Optional, per feature: `git`, `gdb` (`make debug`), `valgrind` (`make memcheck`),
  `gcov` (`make coverage`), `clang-tidy` (`make lint`), `clang-format` (`make format`),
  `inotify-tools` (faster `make watch`), `pkg-config` (`--pkg`, templates), `cmake` (`--cmake`)

## Installation

One-line install to `~/.local/bin`:

```bash
curl -fsSL https://raw.githubusercontent.com/0xzeroware/cinit/main/install.sh | bash
```

Use `CINIT_REF=v0.1.0` to install a specific release and `PREFIX=...` to change
the location. From a clone:

```bash
git clone https://github.com/0xzeroware/cinit.git
cd cinit
make install            # ~/.local/bin/cinit plus bash and zsh completions
```

A Debian/Ubuntu package is attached to each
[release](https://github.com/0xzeroware/cinit/releases), or build it with `make deb`.
An AUR `PKGBUILD` and a Homebrew formula are in [`packaging/`](packaging).

### Tab completion

- **bash**: works automatically with `bash-completion` installed.
- **zsh**: add the completion directory to `fpath` before `compinit` in `~/.zshrc`:

  ```zsh
  fpath=(~/.local/share/zsh/site-functions $fpath)
  ```

## Usage

```
cinit <project-name> [options]     create a new project directory
cinit . [options]                  initialize the current directory
cinit --update [directory]         refresh an existing project's Makefile
```

| Option | Description |
|---|---|
| `--c` | C project (default) |
| `--cpp`, `--c++` | C++ project |
| `--std <standard>` | Language standard. Default: `c17` for C, `c++20` for C++ |
| `--type <type>` | `app` (default), `static` (`lib<name>.a`), `shared` (`lib<name>.so`) or `header-only` |
| `--template <name>` | Starter code for apps: `cli`, `ncurses` or `sdl` |
| `--tests` / `--no-tests` | Add `tests/` with a minimal test helper; run with `make test` |
| `-l <name>`, `--lib <name>`, `-l<name>` | Link a library; repeatable |
| `--pkg <name>` | Use a pkg-config package (compile and link flags); repeatable |
| `--cs50` | Link the [CS50 library](https://github.com/cs50/libcs50) and use it in `main.c` |
| `--here` | Initialize the current directory, same as `cinit .` |
| `--cmake` | Also generate `CMakeLists.txt` for IDEs and Windows |
| `--no-git` | Do not initialize a git repository |
| `--no-vscode` | Do not create `.vscode/` |
| `--no-config` | Ignore the config file |
| `--update [dir]` | Refresh the generic part of a project's Makefile |
| `--version`, `-h`, `--help` | Show the version or help |

Options may appear before or after the project name.

### Examples

```bash
cinit hello
cinit engine --cpp --std c++23 --tests
cinit mathx --type static --tests
cinit vec --cpp --type header-only --tests
cinit plugin --cpp --type shared
cinit tool --template cli
cinit game --template sdl --cmake
cinit server -lpthread --pkg openssl
```

### Templates

| Template | What you get | Needs |
|---|---|---|
| `cli` | Argument parsing (`--help`, `--version`, `--verbose`, `--output`, inputs) with `getopt_long` in C or a small parser in C++ | nothing |
| `ncurses` | A terminal UI: move a character with the arrow keys, quit with `q` | `libncurses-dev` |
| `sdl` | An SDL2 window with an animated rectangle, quit with Esc | `libsdl2-dev` |

### Config file

Put options you always use in `~/.config/cinit/config` (or `$XDG_CONFIG_HOME/cinit/config`),
one or more per line. Command-line options override it; `--no-config` ignores it.

```
# ~/.config/cinit/config
--cpp --tests
--std c++20
```

### Initializing an existing directory

`cinit .` (or `cinit --here`) adds the Makefile and tooling to the current
directory. Existing files are never overwritten, `build/` is appended to an
existing `.gitignore`, and no sample code is added when `src/` or `include/`
already contain files.

### Updating projects

The generated Makefile has a settings block at the top and generic rules below
a marker line. When `cinit` gains features, `cinit --update` replaces the
generic rules with the current version, keeps your settings, saves the old file
as `Makefile.bak`, and adds config files introduced since (such as `.clang-format`).

## Generated project

An application (`cinit hello --tests`):

```
hello/
├── src/main.c          entry point; other sources go next to it (subdirectories are fine)
├── src/calc.c          sample module (only with --tests)
├── include/calc.h      headers, already on the include path
├── tests/test_calc.c   one test program per tests/test_*.c file
├── tests/test.h        minimal test helper
├── Makefile            settings + generic build rules
├── .clang-format       style for make format
├── .clang-tidy         checks for make lint
├── compile_flags.txt   flags for clangd
├── .vscode/            build/test tasks and gdb launch config
└── .gitignore
```

A library (`cinit mathx --type static --tests`):

```
mathx/
├── src/mathx.c              library sources (none for header-only)
├── include/mathx/mathx.h    public header: #include "mathx/mathx.h"
├── examples/demo.c          one program per examples/*.c file, linked with the library
├── tests/test_mathx.c       tests, linked with the library
└── ...
```

C libraries get `extern "C"` guards so they can be used from C++. C++ libraries
put their API in a namespace named after the project. Shared library examples
and tests find the `.so` through an `$ORIGIN`-relative RUNPATH, so they run from
any directory without `LD_LIBRARY_PATH`.

### Commands

| Command | Description |
|---|---|
| `make` | Debug build with `-g`, ASan and UBSan in `build/debug/` |
| `make release` | Optimized build (`-O2 -DNDEBUG`) in `build/release/` |
| `make run` | Build and run the app, or the first example of a library. `ARGS="a b"`, `EXAMPLE=name` |
| `make debug` | Build and start `gdb` on what `make run` would run |
| `make test` | Build and run every `tests/test_*` program; fails if any test fails |
| `make watch` | Rebuild (and test, when there are tests) on every change. `WATCH="targets"` |
| `make memcheck` | Run the program and the tests under valgrind (separate non-sanitizer build) |
| `make coverage` | Run the tests (or the program) and print line coverage of `src/` and `include/` |
| `make lint` | Static analysis with clang-tidy; fails on findings |
| `make format` / `make format-check` | Format all sources with clang-format / verify formatting |
| `make install` | Install to `PREFIX` (default `/usr/local`, `DESTDIR` supported); libraries also get headers and a pkg-config file |
| `make uninstall` | Remove what `make install` added |
| `make clean` | Remove `build/` |
| `make help` | List the commands |
| `make LIBS="-lfoo"` | Link an extra library for this build only |

Project settings live at the top of the generated Makefile and are safe to edit:

```make
# Project settings (generated by cinit; safe to edit)
KIND         := app
VERSION      := 0.1.0
CSTD         := c17
CXXSTD       := c++20
PROJECT_LIBS := -lpthread
PKGS         := sdl2
RUN_ENV      :=
```

`RUN_ENV` is prepended to `make run`, e.g. `ASAN_OPTIONS=detect_leaks=0` for
libraries such as ncurses and SDL that intentionally keep memory until exit.

### Using an installed library

```bash
cd mathx && make install PREFIX=~/.local
cinit app --pkg mathx      # with PKG_CONFIG_PATH=~/.local/lib/pkgconfig
```

### CMake

With `--cmake`, a `CMakeLists.txt` that mirrors the Makefile (source globbing,
project type, examples, tests via CTest, sanitizers in Debug, libraries and
pkg-config packages) is added for IDEs such as CLion, Visual Studio and VS Code
CMake Tools:

```bash
cmake -B build/cmake && cmake --build build/cmake && ctest --test-dir build/cmake
```

## Writing tests

`tests/test.h` has no dependencies and works in C and C++:

```c
#include "calc.h"
#include "test.h"

TEST(adds_numbers)
{
    CHECK_EQ_INT(add(2, 3), 5);
    CHECK(add(0, 0) == 0);
}

TEST(formats_names)
{
    CHECK_EQ_STR(greeting("Ada"), "Hello, Ada!");
    CHECK_NEAR(average(1, 2), 1.5, 1e-9);
}

int main(void)
{
    RUN_TEST(adds_numbers);
    RUN_TEST(formats_names);
    return TEST_REPORT();
}
```

A failed check prints the file, line, expression and both values, and
`make test` exits with a non-zero status. In an app project, tests link every
source file except `src/main.*`.

## Development

```bash
make link       # symlink cinit and the completions in ~/.local to this checkout
make test       # run the test suite (tests needing missing tools are skipped)
make lint       # shellcheck and zsh syntax check
make deb        # build dist/cinit_<version>_all.deb
```

CI runs the test suite on Ubuntu 22.04 and 24.04 with gcc and clang. To publish
a release, set `CINIT_VERSION` in `cinit`, commit, and push a matching tag
(`git tag v0.1.0 && git push origin v0.1.0`); the release workflow runs the
tests and attaches the script, `install.sh` and the `.deb` package.

## License

[MIT](LICENSE)
