# Nested installs should use the original hook path.
PYENV_HOOK_PATH="${PYENV_HOOK_PATH#*:}"

# pyenv-install skips cleanup if a before_install hook fails.
binary_package=
trap 'if [ -n "$binary_package" ]; then rmdir "$binary_package" 2>/dev/null || true; fi' EXIT

before_install 'PREFIX="$PYENV_ROOT/binaries/$VERSION_NAME"'
before_install 'mkdir "$PREFIX"; binary_package="$PREFIX"'
before_install 'PREFIX="$(cd "$PREFIX" && pwd -P)"'

link_binary_version() {
  local package="$binary_package"
  binary_package=
  if [ "$STATUS" -eq 0 ] && ! pyenv-link-version --quiet "$PREFIX" "$VERSION_ALIAS"; then
    [ "$PYENV_ROOT/versions/$VERSION_ALIAS" -ef "$package" ] || PREFIX="$package" cleanup
    exit 1
  fi
}

after_install link_binary_version
