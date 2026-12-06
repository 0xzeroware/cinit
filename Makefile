PREFIX  ?= $(HOME)/.local
BINDIR  := $(DESTDIR)$(PREFIX)/bin
BASHDIR := $(DESTDIR)$(PREFIX)/share/bash-completion/completions
ZSHDIR  := $(DESTDIR)$(PREFIX)/share/zsh/site-functions
VERSION := $(shell sed -n 's/^CINIT_VERSION=//p' cinit)
DEB     := dist/cinit_$(VERSION)_all.deb

.RECIPEPREFIX = >
.PHONY: install link uninstall test lint deb clean version

install:
> install -d $(BINDIR) $(BASHDIR) $(ZSHDIR)
> install -m 755 cinit $(BINDIR)/cinit
> install -m 644 completions/cinit.bash $(BASHDIR)/cinit
> install -m 644 completions/_cinit $(ZSHDIR)/_cinit

# Development: symlink so edits take effect immediately
link:
> install -d $(BINDIR) $(BASHDIR) $(ZSHDIR)
> ln -sf $(CURDIR)/cinit $(BINDIR)/cinit
> ln -sf $(CURDIR)/completions/cinit.bash $(BASHDIR)/cinit
> ln -sf $(CURDIR)/completions/_cinit $(ZSHDIR)/_cinit

uninstall:
> rm -f $(BINDIR)/cinit $(BASHDIR)/cinit $(ZSHDIR)/_cinit

test:
> tests/run.sh

lint:
> @command -v shellcheck >/dev/null || { echo "shellcheck is not installed"; exit 1; }
> shellcheck cinit install.sh tests/run.sh
> shellcheck --shell=bash completions/cinit.bash
> @if command -v zsh >/dev/null; then zsh -n completions/_cinit && echo "zsh completion: syntax ok"; fi

# Debian/Ubuntu package
deb:
> rm -rf build/deb
> install -d build/deb/DEBIAN build/deb/usr/bin build/deb/usr/share/doc/cinit
> install -d build/deb/usr/share/bash-completion/completions build/deb/usr/share/zsh/vendor-completions
> install -m 755 cinit build/deb/usr/bin/cinit
> install -m 644 completions/cinit.bash build/deb/usr/share/bash-completion/completions/cinit
> install -m 644 completions/_cinit build/deb/usr/share/zsh/vendor-completions/_cinit
> install -m 644 LICENSE build/deb/usr/share/doc/cinit/copyright
> sed 's/@VERSION@/$(VERSION)/' packaging/debian/control > build/deb/DEBIAN/control
> install -d dist
> dpkg-deb --root-owner-group --build build/deb $(DEB)

version:
> @echo $(VERSION)

clean:
> rm -rf build dist
