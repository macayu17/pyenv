# Nested installs should use the original hook path.
PYENV_HOOK_PATH="${PYENV_HOOK_PATH#*:}"

before_install 'PREFIX="$(cd "$PYENV_ROOT/binaries/$VERSION_NAME" && pwd -P)"'
after_install 'if [ "$STATUS" -eq 0 ]; then pyenv-link-version --quiet "$PREFIX" "$VERSION_ALIAS"; fi'
