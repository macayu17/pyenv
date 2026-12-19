#!/usr/bin/env bats

load test_helper

_setup() {
  PATH="${BATS_TEST_DIRNAME}/../../python-build/bin:$PATH"
  PYENV_HOOK_PATH="${_PYENV_INSTALL_PREFIX}/pyenv.d"
  mkdir -p "$PYENV_ROOT/versions"
  create_package 3.14.7
}

create_package() {
  local package="$PYENV_ROOT/binaries/$1-ubuntu-24.04-x86_64"
  mkdir -p "$package"
  echo "${package##*/}" > "$package/.pyenv-binary"
  ln -s "$package" "$PYENV_ROOT/versions/$1"
}

@test "removes the packages of uninstalled versions" {
  create_package 3.13.1
  create_package 3.12.2

  run pyenv-uninstall -f 3.14.7 3.13.1
  assert_success "pyenv: 3.14.7 uninstalled
pyenv: 3.13.1 uninstalled"
  assert_equal 3.12.2-ubuntu-24.04-x86_64 "$(ls "$PYENV_ROOT/binaries")"
  assert_equal 3.12.2 "$(ls "$PYENV_ROOT/versions")"
}

@test "keeps the package while another version links to it" {
  ln -s "$PYENV_ROOT/binaries/3.14.7-ubuntu-24.04-x86_64" "$PYENV_ROOT/versions/..backup"

  run pyenv-uninstall -f 3.14.7
  assert_success
  [ -e "$PYENV_ROOT/versions/..backup/.pyenv-binary" ]

  run pyenv-uninstall -f ..backup
  assert_success
  assert_equal "" "$(ls "$PYENV_ROOT/binaries")"
}

@test "a failed rehash leaves no dangling link" {
  create_stub pyenv-rehash 'exit 17'
  run pyenv-uninstall -f 3.14.7
  assert_equal 17 "$status"
  [ ! -L "$PYENV_ROOT/versions/3.14.7" ]
}

@test "uninstall preserves an existing exit trap" {
  PYENV_HOOK_PATH="$BATS_TEST_TMPDIR/hooks" create_hook uninstall trap.bash <<< "trap 'echo cleanup' EXIT"
  PYENV_HOOK_PATH="$PYENV_HOOK_PATH:$BATS_TEST_TMPDIR/hooks"

  run pyenv-uninstall -f 3.14.7
  assert_success
  assert_line cleanup
  [ ! -L "$PYENV_ROOT/versions/3.14.7" ]
}

@test "later hooks can remove virtualenvs before the package is unlinked" {
  local version="$PYENV_ROOT/versions/3.14.7"
  mkdir -p "$version/envs/foo"
  ln -s "$version/envs/foo" "$PYENV_ROOT/versions/foo"
  PYENV_HOOK_PATH="$BATS_TEST_TMPDIR/hooks" create_hook uninstall virtualenv.bash <<'SH'
before_uninstall 'if [[ ! -L "$PREFIX" && -d "$PREFIX/envs/foo" ]]; then rm "$PYENV_ROOT/versions/foo"; fi'
SH
  PYENV_HOOK_PATH="$PYENV_HOOK_PATH:$BATS_TEST_TMPDIR/hooks"

  run pyenv-uninstall -f 3.14.7
  assert_success
  [ ! -L "$PYENV_ROOT/versions/foo" ]
}

@test "keeps manual directories and copies outside binaries" {
  local dir="$PYENV_ROOT/binaries" entry="3.14.7-ubuntu-24.04-x86_64"
  mkdir "$dir/manual" "$dir/linked"
  echo linked > "$BATS_TEST_TMPDIR/marker"
  ln -s "$BATS_TEST_TMPDIR/marker" "$dir/linked/.pyenv-binary"
  cp -R "$dir/$entry" "$BATS_TEST_TMPDIR/$entry"
  ln -s "$dir/manual" "$PYENV_ROOT/versions/manual"
  ln -s "$dir/linked" "$PYENV_ROOT/versions/linked"
  ln -s "$BATS_TEST_TMPDIR/$entry" "$PYENV_ROOT/versions/copy"

  run pyenv-uninstall -f manual linked copy
  assert_success
  [ -d "$dir/manual" ]
  [ -L "$dir/linked/.pyenv-binary" ]
  [ -d "$BATS_TEST_TMPDIR/$entry" ]
}
