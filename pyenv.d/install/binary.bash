# Relocation needs the physical prefix. Nested installs choose their own.
if [ -n "${_PYENV_BINARY_PREFIX:-}" ]; then
  export -n _PYENV_BINARY_PREFIX
  before_install 'PREFIX="$_PYENV_BINARY_PREFIX"'
fi
