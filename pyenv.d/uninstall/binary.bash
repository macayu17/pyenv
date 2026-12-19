# Let later hooks (e.g. pyenv-virtualenv) see the directory being removed.
find_binary_package() {
  binary_link=
  local package entry pid path marker="$PREFIX/.pyenv-binary"
  [[ -L "$PREFIX" && -f "$marker" && ! -L "$marker" ]] || return 0
  package="$(cd "$PREFIX" && pwd -P)" || return 0
  [[ "$package" -ef "$PREFIX" && "${package%/*}" -ef "$PYENV_ROOT/binaries" ]] || return 0
  read -r entry pid < "$marker" || return 0
  [[ "$entry" = "${package##*/}" && ( -z "$pid" || "$pid" =~ ^[1-9][0-9]*$ ) ]] || return 0
  if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
    echo "pyenv-binary: $VERSION_NAME is being installed" >&2
    exit 1
  fi

  # Leave the package in place if another version still uses it.
  for path in "$PYENV_ROOT/versions/"{*,.*}; do
    [[ "$path" != "$PREFIX" && "$path" -ef "$package" ]] && return 0
  done
  binary_link="$PREFIX"
  PREFIX="$package"
  # A failed rehash exits before after_uninstall. Respect other plugins' traps.
  if [ -z "$(trap -p EXIT)" ]; then trap remove_binary_link EXIT; fi
}

remove_binary_link() {
  if [[ -L "$binary_link" && ! -e "$binary_link" ]]; then
    rm -f "$binary_link"
  fi
  binary_link=
}

before_uninstall find_binary_package
after_uninstall remove_binary_link
