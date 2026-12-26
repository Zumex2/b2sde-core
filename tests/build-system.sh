#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
BUILDER="$ROOT_DIR/build.sh"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf -- "$TMP_DIR"' EXIT

fail() {
  printf 'not ok - %s\n' "$1" >&2
  exit 1
}

assert_contains() {
  local haystack="$1"
  local needle="$2"
  [[ "$haystack" == *"$needle"* ]] || fail "expected output to contain: $needle"
}

cat >"$TMP_DIR/Buildfile" <<'EOF'
target all - first second
target first write_first
target second write_second first

write_first() { printf 'first\n' >> "$BUILD_TEST_LOG"; }
write_second() { printf 'second\n' >> "$BUILD_TEST_LOG"; }
EOF

BUILD_TEST_LOG="$TMP_DIR/log" "$BUILDER" -f "$TMP_DIR/Buildfile" >"$TMP_DIR/output"
[[ "$(cat "$TMP_DIR/log")" == $'first\nsecond' ]] || fail "default target or dependency order"
[[ "$(grep -c '^==> first$' "$TMP_DIR/output")" == 1 ]] || fail "shared dependency should run once"

help_output="$("$BUILDER" -f "$TMP_DIR/Buildfile" --help)"
assert_contains "$help_output" "all"
assert_contains "$help_output" "first second"

if "$BUILDER" -f "$TMP_DIR/Buildfile" missing >"$TMP_DIR/output" 2>&1; then
  fail "unknown target should fail"
fi
assert_contains "$(cat "$TMP_DIR/output")" "unknown target: missing"

cat >"$TMP_DIR/Buildfile" <<'EOF'
target one - absent
EOF
if "$BUILDER" -f "$TMP_DIR/Buildfile" one >"$TMP_DIR/output" 2>&1; then
  fail "unknown dependency should fail"
fi
assert_contains "$(cat "$TMP_DIR/output")" "depends on unknown target: absent"

cat >"$TMP_DIR/Buildfile" <<'EOF'
target one - two
target two - one
EOF
if "$BUILDER" -f "$TMP_DIR/Buildfile" one >"$TMP_DIR/output" 2>&1; then
  fail "dependency cycle should fail"
fi
assert_contains "$(cat "$TMP_DIR/output")" "dependency cycle"

cat >"$TMP_DIR/Buildfile" <<'EOF'
target broken fail_recipe
fail_recipe() { return 7; }
EOF
if "$BUILDER" -f "$TMP_DIR/Buildfile" broken >"$TMP_DIR/output" 2>&1; then
  fail "failed recipe should fail the build"
fi
assert_contains "$(cat "$TMP_DIR/output")" "target failed: broken"

printf 'ok - build system\n'
