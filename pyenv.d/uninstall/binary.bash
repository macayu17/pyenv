binary_link=

find_binary_package() {
  local package path env
  [[ -L "$PREFIX" && -d "$PREFIX" ]] || return 0
  package="$(cd "$PREFIX" && pwd -P)"
  [[ "$package" -ef "$PREFIX" && "${package%/*}" -ef "$PYENV_ROOT/binaries" ]] || return 0

  for path in "$PYENV_ROOT"/versions/{*,.*}; do
    [[ "$path" != "$PREFIX" && "$path" -ef "$package" ]] || continue
    # A virtualenv's short name can point through the link being removed.
    for env in "$PREFIX"/envs/*; do
      [ -d "$env" ] || continue
      if [ "$(readlink "$PYENV_ROOT/versions/${env##*/}" 2>/dev/null)" = "$env" ]; then
        echo "pyenv-binary: remove virtualenv \`${env##*/}' or the other version links first" >&2
        exit 1
      fi
    done
    return 0
  done

  # Let pyenv-virtualenv see the directory being removed.
  binary_link="$PREFIX"
  PREFIX="$package"
}

remove_binary_link() {
  if [[ -L "$binary_link" && ! -e "$binary_link" ]]; then
    rm -f "$binary_link"
  fi
  binary_link=
}

before_uninstall find_binary_package
after_uninstall remove_binary_link
