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
  PREFIX="$package"
}

remove_binary_link() {
  local link="$PYENV_ROOT/versions/$VERSION_NAME" target
  [[ -L "$link" && ! -e "$link" ]] || return 0

  # A failed rehash can leave the link behind until uninstall is retried.
  target="$(readlink "$link")"
  [[ "$target" = /* ]] || target="${link%/*}/$target"
  if [[ "${target%/*}" -ef "$PYENV_ROOT/binaries" ]]; then
    rm -f "$link"
  fi
}

before_uninstall find_binary_package
after_uninstall remove_binary_link
