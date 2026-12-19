#!/usr/bin/env bats

load test_helper
load binary_helper

_setup() {
  local plugins="$_PYENV_INSTALL_PREFIX/plugins"
  PATH="$BATS_TEST_TMPDIR/stubs:$plugins/python-build/bin:$plugins/pyenv-link/bin:$PATH"
  PYENV_HOOK_PATH="${_PYENV_INSTALL_PREFIX}/pyenv.d"
  use_records
  set_platform Linux x86_64 'ubuntu 24.04'
  create_stub pyenv-latest '[ "$1 $2" = "-f -k" ] && echo "$3"'
  # The checksum of the definition that `stub_downloads' serves
  definition_sha="4c4ed1afbfdaa1e4c3bf7bbb82d730cecb7e384da91eea4f3cc093fd545524d6"
}

stub_downloads() {
  create_stub curl <<'STUB'
output=
while [ "$#" -gt 0 ]; do
  case "$1" in
  -o ) output="$2"; shift ;;
  http* ) url="$1" ;;
  esac
  shift
done
case "$url" in
*/3.14.7-ubuntu-24.04-x86_64 ) printf definition > "$output" ;;
* ) exit 1 ;;
esac
STUB
}

@test "rejects a modified published definition" {
  printf 'ubuntu-24.04-x86_64\t%064d\n' 0 > "$records/3.14.7"
  stub_downloads
  create_stub pyenv-install 'echo installed'

  run pyenv-binary-install 3.14.7
  assert_failure "pyenv-binary: checksum mismatch for 3.14.7-ubuntu-24.04-x86_64"
}

@test "completion does not offer source-only versions" {
  create_stub pyenv-install 'echo 3.14.7'

  run pyenv-binary-install --complete
  assert_success ""
}

@test "rejects unsafe version names" {
  local name
  for name in '' . .. ../3.14.7 $'3.14.7\nother'; do
    run pyenv-binary-install "$name"
    assert_failure "pyenv-binary: invalid version name \`$name'"
  done
}

@test "a plugin binary definition overrides a published binary without its checksum" {
  export TMPDIR="$BATS_TEST_TMPDIR/temp"
  mkdir -p "$TMPDIR"
  local entry="3.14.7-ubuntu-24.04-x86_64"
  printf 'ubuntu-24.04-x86_64\t\n' > "$records/3.14.7"
  create_stub curl 'touch "$BATS_TEST_TMPDIR/downloaded"; exit 1'
  mkdir -p "$PYENV_ROOT/plugins/first/share/pyenv-binary/definitions" "$PYENV_ROOT/plugins/second/share/pyenv-binary/definitions"
  printf '%s\n' 'mkdir -p "$PREFIX_PATH"; echo first > "$PREFIX_PATH/marker"' \
    > "$PYENV_ROOT/plugins/first/share/pyenv-binary/definitions/$entry"
  echo 'exit 1' > "$PYENV_ROOT/plugins/second/share/pyenv-binary/definitions/$entry"

  run pyenv-binary-install 3.14.7
  assert_success ""
  assert_equal first "$(cat "$PYENV_ROOT/versions/3.14.7/marker")"
  [ ! -e "$BATS_TEST_TMPDIR/downloaded" ]
  assert_equal "" "$(find "$TMPDIR" -mindepth 1 -maxdepth 1 -type d)"
}

@test "source definition directories do not override a published binary" {
  local entry="3.14.7-ubuntu-24.04-x86_64"
  printf 'ubuntu-24.04-x86_64\t%s\n' \
    cff275fca6f9076c33577ef1f9dc33c50e01b57b2ee43570ab494d671bc94c68 > "$records/3.14.7"
  create_stub curl <<'STUB'
[ "$4" = https://pyenv.github.io/pythons/binaries/3.14.7-ubuntu-24.04-x86_64 ] || exit 1
printf '%s\n' 'mkdir -p "$PREFIX_PATH"; echo binary > "$PREFIX_PATH/marker"' > "$3"
STUB
  export PYTHON_BUILD_DEFINITIONS="$BATS_TEST_TMPDIR/custom definitions"
  mkdir -p "$PYTHON_BUILD_DEFINITIONS" "$PYENV_ROOT/plugins/custom/share/python-build"
  echo 'exit 1' > "$PYTHON_BUILD_DEFINITIONS/$entry"
  echo 'exit 1' > "$PYENV_ROOT/plugins/custom/share/python-build/$entry"

  run pyenv-binary-install 3.14.7
  assert_success ""
  assert_equal binary "$(cat "$PYENV_ROOT/versions/3.14.7/marker")"
}

@test "installs a matching published binary with an uppercase checksum" {
  local uppercase_sha="$(printf '%s' "$definition_sha" | tr '[:lower:]' '[:upper:]')"
  printf 'ubuntu-24.04-x86_64\t%s\n' "$uppercase_sha" > "$records/3.14.7"
  stub_downloads
  create_stub pyenv-install <<'STUB'
definition="${1%:*}"
printf '%s:%s\n' "${definition##*/}" "${1##*:}"
cat "$definition"
STUB

  run pyenv-binary-install 3.14.7
  assert_success "3.14.7-ubuntu-24.04-x86_64:3.14.7
definition"
}

@test "resolves a version prefix before looking up a binary" {
  create_stub pyenv-latest '[ "$*" = "-f -k 3.14" ] && echo 3.14.7'
  printf 'ubuntu-24.04-x86_64\t%s\n' "$definition_sha" > "$records/3.14.7"
  printf 'ubuntu-24.04-x86_64\t%s\n' "$definition_sha" > "$records/3.14.10"
  stub_downloads
  create_stub pyenv-install 'echo "${1##*:}"'

  run pyenv-binary-install 3.14
  assert_success "3.14.7"
}

@test "does not fall back to an older binary when the resolved version has none" {
  create_stub pyenv-latest '[ "$*" = "-f -k 3.14" ] && echo 3.14.10'
  printf 'ubuntu-24.04-x86_64\t%s\n' "$definition_sha" > "$records/3.14.7"

  run pyenv-binary-install 3.14
  assert_failure "pyenv-binary: no binary available for 3.14.10 on Linux/x86_64"
}

@test "a failed source listing does not download or install a binary" {
  rm "$BATS_TEST_TMPDIR/stubs/pyenv-latest"
  printf 'ubuntu-24.04-x86_64\t%s\n' "$definition_sha" > "$records/3.14.7"
  create_stub pyenv-install 'echo "listing failed" >&2; exit 1'
  create_stub curl 'touch "$BATS_TEST_TMPDIR/downloaded"; exit 1'

  run pyenv-binary-install 3.14.7
  assert_failure "listing failed"
  [ ! -e "$BATS_TEST_TMPDIR/downloaded" ]
}

@test "an empty published checksum is refused before downloading" {
  printf 'ubuntu-24.04-x86_64\t\n' > "$records/3.14.7"
  create_stub curl 'touch "$BATS_TEST_TMPDIR/downloaded"'

  run pyenv-binary-install 3.14.7
  assert_failure "pyenv-binary: invalid checksum for 3.14.7-ubuntu-24.04-x86_64"
  [ ! -e "$BATS_TEST_TMPDIR/downloaded" ]
}

@test "a failed download leaves no temporary files" {
  export TMPDIR="$BATS_TEST_TMPDIR/temp"
  mkdir -p "$TMPDIR"
  printf 'ubuntu-24.04-x86_64\t%s\n' "$definition_sha" > "$records/3.14.7"
  create_stub curl 'exit 1'

  run pyenv-binary-install 3.14.7
  assert_failure
  assert_equal "" "$(find "$TMPDIR" -mindepth 1)"
}

override_definition() {
  entry="3.14.7-ubuntu-24.04-x86_64"
  printf 'ubuntu-24.04-x86_64\t\n' > "$records/3.14.7"
  mkdir -p "$PYENV_ROOT/plugins/custom/share/pyenv-binary/definitions"
  cat > "$PYENV_ROOT/plugins/custom/share/pyenv-binary/definitions/$entry"
}

@test "links the version but installs into the physical package directory" {
  override_definition <<< 'echo "$PREFIX_PATH" > "$PREFIX_PATH/prefix"'
  mkdir "$BATS_TEST_TMPDIR/packages"
  ln -s "$BATS_TEST_TMPDIR/packages" "$PYENV_ROOT/binaries"

  run pyenv-binary-install 3.14.7
  assert_success ""
  assert_equal "$BATS_TEST_TMPDIR/packages/$entry" "$(readlink "$PYENV_ROOT/versions/3.14.7")"
  assert_equal "$BATS_TEST_TMPDIR/packages/$entry" "$(cat "$PYENV_ROOT/versions/3.14.7/prefix")"
}

@test "a definition can recreate its prefix and still be uninstalled" {
  override_definition <<< 'mv "$PREFIX_PATH" "$PREFIX_PATH.old"; mkdir "$PREFIX_PATH"'

  run pyenv-binary-install 3.14.7
  assert_success
  run pyenv-uninstall -f 3.14.7
  assert_success
  [ ! -e "$PYENV_ROOT/binaries/$entry" ]
}

@test "a nested source install gets its own prefix" {
  override_definition <<< 'touch "$PREFIX_PATH/marker"'
  echo 'mkdir -p "$PREFIX_PATH"; touch "$PREFIX_PATH/nested"' > "$BATS_TEST_TMPDIR/source"
  PYENV_HOOK_PATH="$BATS_TEST_TMPDIR/hooks" create_hook install nested.bash <<'SH'
if [ -z "${NESTED:-}" ]; then
  after_install 'NESTED=1 pyenv-install "$BATS_TEST_TMPDIR/source:second"'
fi
SH
  PYENV_HOOK_PATH="$BATS_TEST_TMPDIR/hooks:$PYENV_HOOK_PATH"

  run pyenv-binary-install 3.14.7
  assert_success
  [ -f "$PYENV_ROOT/versions/second/nested" ]
  [ ! -e "$PYENV_ROOT/binaries/$entry/nested" ]
}

@test "the version is available to hooks registered before and after the binary one" {
  override_definition <<< 'touch "$PREFIX_PATH/marker"'
  local dir
  for dir in first last; do
    PYENV_HOOK_PATH="$BATS_TEST_TMPDIR/$dir" create_hook install test.bash <<SH
after_install '[ -e "\$PYENV_ROOT/versions/3.14.7/marker" ] && echo $dir'
SH
  done
  PYENV_HOOK_PATH="$BATS_TEST_TMPDIR/first:$PYENV_HOOK_PATH:$BATS_TEST_TMPDIR/last"

  run pyenv-binary-install 3.14.7
  assert_success "first
last"
}

@test "does not replace an installed version" {
  printf 'ubuntu-24.04-x86_64\t\n' > "$records/3.14.7"
  mkdir -p "$PYENV_ROOT/versions/3.14.7/bin"

  run pyenv-binary-install 3.14.7
  assert_failure "pyenv-binary: version \`3.14.7' already exists"
  [ -d "$PYENV_ROOT/versions/3.14.7/bin" ]
  [ ! -e "$PYENV_ROOT/binaries/3.14.7-ubuntu-24.04-x86_64" ]
}

@test "does not replace an existing package" {
  printf 'ubuntu-24.04-x86_64\t\n' > "$records/3.14.7"
  mkdir -p "$PYENV_ROOT/binaries/3.14.7-ubuntu-24.04-x86_64/bin"

  run pyenv-binary-install 3.14.7
  assert_failure
  [ -d "$PYENV_ROOT/binaries/3.14.7-ubuntu-24.04-x86_64/bin" ]
}

@test "an in-progress installation cannot be uninstalled or replaced" {
  printf 'ubuntu-24.04-x86_64\t%s\n' \
    "cbcb7094682ea5f23c02d629187c22383b1ea6a99c3d119135f24b84faa10e77" > "$records/3.14.7"
  create_stub curl <<'STUB'
if [ -z "$NESTED" ]; then
  pyenv-uninstall -f 3.14.7 >/dev/null 2>&1 && exit 1
  NESTED=1 pyenv-binary-install 3.14.7 2>/dev/null && exit 1
fi
printf 'touch "$PREFIX_PATH/marker"' > "$3"
STUB

  run pyenv-binary-install 3.14.7
  assert_success ""
  [ -e "$PYENV_ROOT/versions/3.14.7/marker" ]
}

@test "a failed build leaves neither a package nor a version" {
  override_definition <<< 'mkdir "$PREFIX_PATH/bin"; exit 1'

  run pyenv-binary-install 3.14.7
  assert_failure
  [ ! -e "$PYENV_ROOT/binaries/$entry" ]
  [ ! -L "$PYENV_ROOT/versions/3.14.7" ]
}

@test "a failed build doesn't remove a version that another process has replaced" {
  override_definition <<'SH'
rm "$PYENV_ROOT/versions/3.14.7"
ln -s /another "$PYENV_ROOT/versions/3.14.7"
exit 1
SH

  run pyenv-binary-install 3.14.7
  assert_failure
  assert_equal /another "$(readlink "$PYENV_ROOT/versions/3.14.7")"
}

@test "a failed hook leaves neither a package nor a version" {
  override_definition <<< 'touch "$PREFIX_PATH/marker"'
  PYENV_HOOK_PATH="$PYENV_HOOK_PATH:$BATS_TEST_TMPDIR/hooks"
  local hook
  for hook in before_install after_install; do
    PYENV_HOOK_PATH="$BATS_TEST_TMPDIR/hooks" create_hook install test.bash <<< "$hook 'exit 5'"

    run pyenv-binary-install 3.14.7
    assert_equal 5 "$status"
    [ ! -e "$PYENV_ROOT/binaries/$entry" ]
    [ ! -L "$PYENV_ROOT/versions/3.14.7" ]
  done
}

@test "leaves a replacement at the same path alone" {
  override_definition <<'SH'
mv "$PREFIX_PATH" "$PREFIX_PATH.old"
mkdir "$PREFIX_PATH"
echo replacement > "$PREFIX_PATH/.pyenv-binary"
SH

  run pyenv-binary-install 3.14.7
  assert_failure "pyenv-binary: 3.14.7 was replaced during installation"
  assert_equal replacement "$(cat "$PYENV_ROOT/versions/3.14.7/.pyenv-binary")"
}

@test "keeps a dangling link that was there before" {
  printf 'ubuntu-24.04-x86_64\t\n' > "$records/3.14.7"
  mkdir -p "$PYENV_ROOT/versions"
  ln -s "$PYENV_ROOT/binaries/3.14.7-ubuntu-24.04-x86_64" "$PYENV_ROOT/versions/3.14.7"

  run pyenv-binary-install 3.14.7
  assert_failure
  [ -L "$PYENV_ROOT/versions/3.14.7" ]
}

@test "uninstall can recover a package after the installer was killed" {
  override_definition < /dev/null
  create_stub pyenv-install 'kill -KILL "$PPID"'

  run pyenv-binary-install 3.14.7
  assert_equal 137 "$status"
  [ -d "$PYENV_ROOT/versions/3.14.7" ]
  run pyenv-uninstall -f 3.14.7
  assert_success
  [ ! -L "$PYENV_ROOT/versions/3.14.7" ]
  [ ! -e "$PYENV_ROOT/binaries/$entry" ]
}

@test "termination during linking removes the newly created link" {
  override_definition < /dev/null
  create_stub pyenv-link-version 'ln -s "$2" "$PYENV_ROOT/versions/$3"; kill -TERM "$PPID"'
  mkdir -p "$PYENV_ROOT/versions"

  run pyenv-binary-install 3.14.7
  assert_equal 143 "$status"
  [ ! -L "$PYENV_ROOT/versions/3.14.7" ]
  [ ! -e "$PYENV_ROOT/binaries/$entry" ]
}

@test "a termination signal is handled after \`pyenv-install' stops writing" {
  override_definition < /dev/null
  create_stub pyenv-install 'kill -"$SIGNAL" "$PPID"; sleep 0.2; mkdir -p "$_PYENV_BINARY_PREFIX/bin"'
  local signal
  for signal in 1 15; do
    SIGNAL="$signal" run pyenv-binary-install 3.14.7
    assert_equal "$((128 + signal))" "$status"
    [ ! -e "$PYENV_ROOT/binaries/$entry" ]
    [ ! -L "$PYENV_ROOT/versions/3.14.7" ]
  done
}
