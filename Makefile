PREFIX ?= $(HOME)/.local
BINDIR := $(PREFIX)/bin

.RECIPEPREFIX = >
.PHONY: install link uninstall test lint

install:
> install -Dm755 cinit $(BINDIR)/cinit

# Development: symlink so edits take effect immediately
link:
> mkdir -p $(BINDIR)
> ln -sf $(CURDIR)/cinit $(BINDIR)/cinit

uninstall:
> rm -f $(BINDIR)/cinit

test:
> tests/run.sh

lint:
> @command -v shellcheck >/dev/null || { echo "shellcheck is not installed"; exit 1; }
> shellcheck cinit tests/run.sh
