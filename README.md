# cinit

Scaffold C and C++ projects that build, run and debug without writing a Makefile.

```bash
cinit hello
cd hello
make run
```

`cinit` creates a ready-to-use project with a generic Makefile that finds your
sources automatically, tracks header dependencies, and turns on AddressSanitizer
and UndefinedBehaviorSanitizer in debug builds. It also sets up clangd and
VS Code so that completion, building (Ctrl+Shift+B) and debugging (F5) work
right away.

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
| `--cs50` | Link the [CS50 library](https://github.com/cs50/libcs50) and use it in `main.c` |
| `-l <name>`, `--lib <name>`, `-l<name>` | Link a library; repeatable |
| `--no-git` | Do not initialize a git repository |
| `--no-vscode` | Do not create `.vscode/` |
| `-h`, `--help` | Show help |

Options may appear before or after the project name.

### Examples

```bash
cinit hello
cinit engine --cpp --std c++23
cinit server -lpthread --lib ssl --lib crypto
cinit mario --cs50
```

## Generated project

```
hello/
├── src/main.c          sources (subdirectories are fine)
├── include/            headers, already on the include path
├── Makefile            generic build rules
├── compile_flags.txt   flags for clangd
├── .vscode/            build task and gdb launch config
└── .gitignore
```

| Command | Description |
|---|---|
| `make` | Debug build with `-g`, ASan and UBSan |
| `make run` | Build and run; pass arguments with `make run ARGS="a b"` |
| `make debug` | Build and start `gdb` |
| `make release` | Optimized build (`-O2 -DNDEBUG`) in `build/release/` |
| `make clean` | Remove `build/` |
| `make LIBS="-lfoo"` | Link an extra library for this build only |

The executable is named after the project directory and placed in
`build/debug/` or `build/release/`.

Project settings live at the top of the generated Makefile and are safe to edit:

```make
CSTD         := c17
CXXSTD       := c++20
PROJECT_LIBS := -lpthread
```

## Development

```bash
make link       # symlink ~/.local/bin/cinit to this checkout
make test       # run the test suite
make lint       # run shellcheck (if installed)
```

## License

[MIT](LICENSE)
