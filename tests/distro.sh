#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf -- "$TMP_DIR"' EXIT
DISTRO_ROOT="$TMP_DIR/distro"
mkdir -p "$DISTRO_ROOT/packages/base" "$DISTRO_ROOT/packages/tool" "$DISTRO_ROOT/packages/app/src"

fail() {
  printf 'not ok - %s\n' "$1" >&2
  exit 1
}

assert_contains() {
  local haystack="$1"
  local needle="$2"
  [[ "$haystack" == *"$needle"* ]] || fail "expected output to contain: $needle"
}

cat >"$DISTRO_ROOT/packages/base/package.sh" <<'EOF'
PKG_NAME=base
PKG_VERSION=1.0
PKG_SOURCE_TYPE=none
PKG_BUILD_FN=base_build
PKG_INSTALL_FN=base_install
PKG_BUILD_DEPS=()
PKG_RUNTIME_DEPS=()
base_build() { :; }
base_install() {
  mkdir -p "$PKG_STAGE_DIR/etc"
  printf 'test base\n' > "$PKG_STAGE_DIR/etc/base-release"
}
EOF

cat >"$DISTRO_ROOT/packages/tool/package.sh" <<'EOF'
PKG_NAME=tool
PKG_VERSION=1.0
PKG_SOURCE_TYPE=none
PKG_BUILD_FN=tool_build
PKG_INSTALL_FN=tool_install
PKG_BUILD_DEPS=()
PKG_RUNTIME_DEPS=()
tool_build() { :; }
tool_install() {
  mkdir -p "$PKG_STAGE_DIR/usr/share"
  printf 'build-only\n' > "$PKG_STAGE_DIR/usr/share/build-tool"
}
EOF

cat >"$DISTRO_ROOT/packages/app/src/app.c" <<'EOF'
#include <stdio.h>
int main(void) { puts("source-cache-ok"); return 0; }
EOF
APP_SHA256="$(sha256sum "$DISTRO_ROOT/packages/app/src/app.c" | cut -d ' ' -f 1)"
cat >"$DISTRO_ROOT/packages/app/package.sh" <<EOF
PKG_NAME=app
PKG_VERSION=1.0
PKG_SOURCE_URL="file://\$ROOT_DIR/packages/app/src/app.c"
PKG_SOURCE_SHA256=$APP_SHA256
PKG_SOURCE_TYPE=raw
PKG_SOURCE_FILE=app.c
PKG_BUILD_FN=app_build
PKG_INSTALL_FN=app_install
PKG_BUILD_DEPS=(tool)
PKG_RUNTIME_DEPS=(base)
app_build() {
  test -f "\$PKG_BUILD_ROOT/usr/share/build-tool"
  "\$CC" -Wall -Wextra -Werror "\$PKG_SOURCE_DIR/app.c" -o "\$PKG_BUILD_DIR/app"
}
app_install() { install -D -m 0755 "\$PKG_BUILD_DIR/app" "\$PKG_STAGE_DIR/usr/bin/app"; }
EOF

build_output="$(B2SDE_ROOT="$DISTRO_ROOT" "$ROOT_DIR/b2sde" image app)"
assert_contains "$build_output" "==> base-1.0"
assert_contains "$build_output" "==> tool-1.0"
assert_contains "$build_output" "==> app-1.0"
[[ -x "$DISTRO_ROOT/.b2sde/rootfs/usr/bin/app" ]] || fail "app not installed to rootfs"
[[ -f "$DISTRO_ROOT/.b2sde/rootfs/etc/base-release" ]] || fail "runtime dependency not installed"
[[ ! -e "$DISTRO_ROOT/.b2sde/rootfs/usr/share/build-tool" ]] || fail "build-only dependency leaked into rootfs"
"$DISTRO_ROOT/.b2sde/rootfs/usr/bin/app" | grep -qx 'source-cache-ok' || fail "built app did not run"
[[ -f "$DISTRO_ROOT/.b2sde/cache/sources/$APP_SHA256" ]] || fail "source was not cached"
assert_contains "$(cat "$DISTRO_ROOT/.b2sde/images/b2sde-$(uname -m).manifest")" "/usr/bin/app"
tar -tzf "$DISTRO_ROOT/.b2sde/images/b2sde-$(uname -m).tar.gz" >"$TMP_DIR/image-files"
grep -q 'usr/bin/app' "$TMP_DIR/image-files" || fail "image tarball does not contain app"
IMAGE_SHA256="$(sha256sum "$DISTRO_ROOT/.b2sde/images/b2sde-$(uname -m).tar.gz" | cut -d ' ' -f 1)"
B2SDE_ROOT="$DISTRO_ROOT" "$ROOT_DIR/b2sde" image app >/dev/null
[[ "$(sha256sum "$DISTRO_ROOT/.b2sde/images/b2sde-$(uname -m).tar.gz" | cut -d ' ' -f 1)" == "$IMAGE_SHA256" ]] ||
  fail "image tarball should be reproducible"

printf 'source-cache-must-not-be-used\n' >"$DISTRO_ROOT/packages/app/src/app.c"
B2SDE_ROOT="$DISTRO_ROOT" "$ROOT_DIR/b2sde" build app >/dev/null ||
  fail "valid cached source should be used after upstream changes"
"$DISTRO_ROOT/.b2sde/rootfs/usr/bin/app" | grep -qx 'source-cache-ok' ||
  fail "build did not use the verified cached source"

printf 'tampered-cache\n' >"$DISTRO_ROOT/.b2sde/cache/sources/$APP_SHA256"
if B2SDE_ROOT="$DISTRO_ROOT" "$ROOT_DIR/b2sde" build app >"$TMP_DIR/output" 2>&1; then
  fail "tampered cache and changed source should fail checksum verification"
fi
assert_contains "$(cat "$TMP_DIR/output")" "SHA-256 mismatch for app"

mkdir -p "$DISTRO_ROOT/packages/loop-a" "$DISTRO_ROOT/packages/loop-b"
cat >"$DISTRO_ROOT/packages/loop-a/package.sh" <<'EOF'
PKG_NAME=loop-a
PKG_VERSION=1
PKG_SOURCE_TYPE=none
PKG_BUILD_FN=loop_a_build
PKG_INSTALL_FN=loop_a_install
PKG_BUILD_DEPS=(loop-b)
PKG_RUNTIME_DEPS=()
loop_a_build() { :; }
loop_a_install() { :; }
EOF
cat >"$DISTRO_ROOT/packages/loop-b/package.sh" <<'EOF'
PKG_NAME=loop-b
PKG_VERSION=1
PKG_SOURCE_TYPE=none
PKG_BUILD_FN=loop_b_build
PKG_INSTALL_FN=loop_b_install
PKG_BUILD_DEPS=(loop-a)
PKG_RUNTIME_DEPS=()
loop_b_build() { :; }
loop_b_install() { :; }
EOF
if B2SDE_ROOT="$DISTRO_ROOT" "$ROOT_DIR/b2sde" build loop-a >"$TMP_DIR/output" 2>&1; then
  fail "package dependency cycle should fail"
fi
assert_contains "$(cat "$TMP_DIR/output")" "dependency cycle detected"

mkdir -p "$DISTRO_ROOT/packages/conflict"
cat >"$DISTRO_ROOT/packages/conflict/package.sh" <<'EOF'
PKG_NAME=conflict
PKG_VERSION=1
PKG_SOURCE_TYPE=none
PKG_BUILD_FN=conflict_build
PKG_INSTALL_FN=conflict_install
PKG_BUILD_DEPS=()
PKG_RUNTIME_DEPS=(base)
conflict_build() { :; }
conflict_install() {
  mkdir -p "$PKG_STAGE_DIR/etc"
  printf 'collision\n' > "$PKG_STAGE_DIR/etc/base-release"
}
EOF
if B2SDE_ROOT="$DISTRO_ROOT" "$ROOT_DIR/b2sde" build conflict >"$TMP_DIR/output" 2>&1; then
  fail "overlapping package files should fail"
fi
assert_contains "$(cat "$TMP_DIR/output")" "staged path conflicts"

mkdir -p "$DISTRO_ROOT/packages/archive-app/distfiles/content"
printf 'archive source\n' >"$DISTRO_ROOT/packages/archive-app/distfiles/content/message"
tar -czf "$DISTRO_ROOT/packages/archive-app/distfiles/source.tar.gz" \
  -C "$DISTRO_ROOT/packages/archive-app/distfiles" content
ARCHIVE_SHA256="$(sha256sum "$DISTRO_ROOT/packages/archive-app/distfiles/source.tar.gz" | cut -d ' ' -f 1)"
cat >"$DISTRO_ROOT/packages/archive-app/package.sh" <<EOF
PKG_NAME=archive-app
PKG_VERSION=1.0
PKG_SOURCE_URL="file://\$ROOT_DIR/packages/archive-app/distfiles/source.tar.gz"
PKG_SOURCE_SHA256=$ARCHIVE_SHA256
PKG_SOURCE_TYPE=archive
PKG_BUILD_FN=archive_app_build
PKG_INSTALL_FN=archive_app_install
PKG_BUILD_DEPS=()
PKG_RUNTIME_DEPS=(base)
archive_app_build() { test -f "\$PKG_SOURCE_DIR/content/message"; }
archive_app_install() {
  install -D -m 0644 "\$PKG_SOURCE_DIR/content/message" "\$PKG_STAGE_DIR/usr/share/archive-message"
}
EOF
B2SDE_ROOT="$DISTRO_ROOT" "$ROOT_DIR/b2sde" build archive-app >/dev/null
[[ "$(cat "$DISTRO_ROOT/.b2sde/rootfs/usr/share/archive-message")" == "archive source" ]] ||
  fail "archive source was not extracted and installed"
B2SDE_ROOT="$DISTRO_ROOT" "$ROOT_DIR/b2sde" clean >/dev/null
[[ ! -e "$DISTRO_ROOT/.b2sde" ]] || fail "clean should remove generated build state"

printf 'ok - distro framework\n'
