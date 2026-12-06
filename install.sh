#!/usr/bin/env bash
# Install cinit without cloning the repository:
#   curl -fsSL https://raw.githubusercontent.com/0xzeroware/cinit/main/install.sh | bash
#
# Environment variables:
#   PREFIX          install prefix (default: ~/.local)
#   CINIT_REF       git branch or tag to install (default: main), e.g. v0.1.0
#   CINIT_BASE_URL  override the download location (used by the test suite)
set -euo pipefail

prefix=${PREFIX:-$HOME/.local}
ref=${CINIT_REF:-main}
base=${CINIT_BASE_URL:-https://raw.githubusercontent.com/0xzeroware/cinit/$ref}

die() { echo "install.sh: $*" >&2; exit 1; }

fetch() {
  if command -v curl >/dev/null; then
    curl -fsSL "$1" -o "$2"
  elif command -v wget >/dev/null; then
    wget -qO "$2" "$1"
  else
    die "curl or wget is required"
  fi
}

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

fetch "$base/cinit" "$tmp/cinit" || die "could not download $base/cinit"
fetch "$base/completions/cinit.bash" "$tmp/cinit.bash" || die "could not download the bash completion"
fetch "$base/completions/_cinit" "$tmp/_cinit" || die "could not download the zsh completion"
bash -n "$tmp/cinit" || die "the downloaded script is not valid bash"

install -d "$prefix/bin" "$prefix/share/bash-completion/completions" "$prefix/share/zsh/site-functions"
install -m 755 "$tmp/cinit" "$prefix/bin/cinit"
install -m 644 "$tmp/cinit.bash" "$prefix/share/bash-completion/completions/cinit"
install -m 644 "$tmp/_cinit" "$prefix/share/zsh/site-functions/_cinit"

echo "Installed $("$prefix/bin/cinit" --version) to $prefix/bin/cinit"
case ":$PATH:" in
  *":$prefix/bin:"*) ;;
  *) echo "Add $prefix/bin to your PATH, e.g.: echo 'export PATH=\"$prefix/bin:\$PATH\"' >> ~/.bashrc" ;;
esac
echo "zsh users: add 'fpath=($prefix/share/zsh/site-functions \$fpath)' before compinit in ~/.zshrc for tab completion."
