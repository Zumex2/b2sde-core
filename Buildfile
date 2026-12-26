target all - test
target test run_tests

run_tests() {
  bash "$ROOT_DIR/tests/build-system.sh"
  bash "$ROOT_DIR/tests/distro.sh"
}
