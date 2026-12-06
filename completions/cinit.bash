# bash completion for cinit
# Installed to ~/.local/share/bash-completion/completions/cinit by `make install`.

_cinit() {
  local cur prev
  cur=${COMP_WORDS[COMP_CWORD]}
  prev=${COMP_WORDS[COMP_CWORD-1]}
  COMPREPLY=()

  case $prev in
    --type)
      mapfile -t COMPREPLY < <(compgen -W "app static shared header-only" -- "$cur")
      return ;;
    --template)
      mapfile -t COMPREPLY < <(compgen -W "cli ncurses sdl" -- "$cur")
      return ;;
    --std)
      mapfile -t COMPREPLY < <(compgen -W "c99 c11 c17 c23 gnu99 gnu11 gnu17 gnu23 c++11 c++14 c++17 c++20 c++23 gnu++17 gnu++20 gnu++23" -- "$cur")
      return ;;
    --pkg)
      mapfile -t COMPREPLY < <(compgen -W "$(pkg-config --list-package-names 2>/dev/null)" -- "$cur")
      return ;;
    -l|--lib)
      return ;;
    --update)
      mapfile -t COMPREPLY < <(compgen -d -- "$cur")
      return ;;
  esac

  if [[ $cur == -* ]]; then
    mapfile -t COMPREPLY < <(compgen -W "--c --cpp --c++ --std --type --template --tests --no-tests
      --lib --pkg --cs50 --here --cmake --no-git --no-vscode --no-config --update --version --help" -- "$cur")
  else
    mapfile -t COMPREPLY < <(compgen -d -- "$cur")
  fi
}

complete -F _cinit cinit
