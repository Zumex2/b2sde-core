PKG_NAME=hello
PKG_VERSION=0.1
PKG_SOURCE_URL="file://$ROOT_DIR/packages/hello/src/hello.c"
PKG_SOURCE_SHA256=444ef1282f2ce38381bae604d951483c0554b403c0c111eff023711525baa525
PKG_SOURCE_TYPE=raw
PKG_SOURCE_FILE=hello.c
PKG_BUILD_FN=hello_build
PKG_INSTALL_FN=hello_install
PKG_BUILD_DEPS=()
PKG_RUNTIME_DEPS=(base-files)

hello_build() {
  "$CC" -O2 -Wall -Wextra -Werror "$PKG_SOURCE_DIR/hello.c" -o "$PKG_BUILD_DIR/hello"
}

hello_install() {
  install -D -m 0755 -- "$PKG_BUILD_DIR/hello" "$PKG_STAGE_DIR/usr/bin/hello"
}
