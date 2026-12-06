# cinit

Scaffold C and C++ projects that build, run and debug without writing a Makefile.

```bash
cinit hello
cd hello
make run
```

`cinit` creates a ready-to-use project with a generic Makefile that finds your
sources automatically, tracks header dependencies, and turns on AddressSanitizer
and UndefinedBehaviorSanitizer in debug builds. It can create executables or
static/shared libraries, and add unit tests with a zero-dependency test helper.
It also sets up clangd and VS Code so that completion, building (Ctrl+Shift+B)
and debugging (F5) work right away.

## Requirements

- Linux or WSL (macOS is untested: it needs GNU make 3.82+ and bash 4.4+ from Homebrew)
- `bash`, `make`, and `clang` or `gcc` (clang is preferred when both are installed)
- Optional: `gdb` for `make debug`, `git`, VS Code with the C/C++ extension

## Installation

```bash
git clone https://github.com/0xzeroware/cinit.git
cd cinit
make install            # installs to ~/.local/bin/cinit
```

Use `make install PREFIX=/usr/local` (with `sudo`) for a system-wide install.
Make sure the `bin` directory is on your `PATH`.

## Usage

```
cinit <project-name> [options]
```

| Option | Description |
|---|---|
| `--c` | C project (default) |
| `--cpp`, `--c++` | C++ project |
| `--std <standard>` | Language standard. Default: `c17` for C, `c++20` for C++ |
| `--type <type>` | `app` (default), `static` (`lib<name>.a`) or `shared` (`lib<name>.so`) |
| `--tests` | Add `tests/` with a minimal test helper; run with `make test` |
| `--cs50` | Link the [CS50 library](https://github.com/cs50/libcs50) and use it in `main.c` |
| `-l <name>`, `--lib <name>`, `-l<name>` | Link a library; repeatable |
| `--no-git` | Do not initialize a git repository |
| `--no-vscode` | Do not create `.vscode/` |
| `-h`, `--help` | Show help |

Options may appear before or after the project name.

### Examples

```bash
cinit hello
cinit engine --cpp --std c++23 --tests
cinit mathx --type static --tests
cinit plugin --cpp --type shared
cinit server -lpthread --lib ssl --lib crypto
cinit mario --cs50
```

## Generated project

An application (`cinit hello --tests`):

```
hello/
├── src/main.c          entry point; other sources go next to it (subdirectories are fine)
├── src/calc.c          sample module (only with --tests)
├── include/calc.h      headers, already on the include path
├── tests/test_calc.c   one test program per tests/test_*.c file
├── tests/test.h        minimal test helper
├── Makefile            generic build rules
├── compile_flags.txt   flags for clangd
├── .vscode/            build/test tasks and gdb launch config
└── .gitignore
```

A library (`cinit mathx --type static --tests`):

```
mathx/
├── src/mathx.c              library sources
├── include/mathx/mathx.h    public header: #include "mathx/mathx.h"
├── examples/demo.c          one program per examples/*.c file, linked with the library
├── tests/test_mathx.c       tests, linked with the library
└── ...
```

C libraries get `extern "C"` guards so they can be used from C++. C++ libraries
put their API in a namespace named after the project. Shared library examples
and tests find the `.so` through an `$ORIGIN`-relative RUNPATH, so they run from
any directory without `LD_LIBRARY_PATH`.

| Command | Description |
|---|---|
| `make` | Debug build with `-g`, ASan and UBSan |
| `make run` | Build and run the app, or the first example of a library. Pass arguments with `ARGS="a b"`, pick an example with `EXAMPLE=name` |
| `make test` | Build and run every `tests/test_*` program; fails if any test fails |
| `make debug` | Build and start `gdb` on the program `make run` would run |
| `make release` | Optimized build (`-O2 -DNDEBUG`) in `build/release/` |
| `make clean` | Remove `build/` |
| `make LIBS="-lfoo"` | Link an extra library for this build only |

Outputs are named after the project directory and placed in `build/debug/` or
`build/release/`.

Project settings live at the top of the generated Makefile and are safe to edit:

```make
# KIND: app, static or shared
KIND         := app
CSTD         := c17
CXXSTD       := c++20
PROJECT_LIBS := -lpthread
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
make link       # symlink ~/.local/bin/cinit to this checkout
make test       # run the test suite
make lint       # run shellcheck (if installed)
```

## License

[MIT](LICENSE)
