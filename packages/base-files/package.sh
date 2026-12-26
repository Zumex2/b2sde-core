PKG_NAME=base-files
PKG_VERSION=0.1
PKG_SOURCE_TYPE=none
PKG_BUILD_FN=base_files_build
PKG_INSTALL_FN=base_files_install
PKG_BUILD_DEPS=()
PKG_RUNTIME_DEPS=()

base_files_build() {
  :
}

base_files_install() {
  mkdir -p -- "$PKG_STAGE_DIR/etc"
  cat >"$PKG_STAGE_DIR/etc/os-release" <<EOF
NAME="B2SDE"
ID=b2sde
VERSION="$PKG_VERSION"
PRETTY_NAME="B2SDE $PKG_VERSION"
EOF
}
