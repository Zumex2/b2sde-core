
# Mini Bash build system

Run `./build.sh [TARGET]` to execute a target from the `Buildfile`. The first
declared target is the default; `./build.sh -h` lists targets and dependencies.
Choose another file with `./build.sh -f path/to/Buildfile [TARGET]`.

A Buildfile is sourced as Bash, so recipes are ordinary shell functions. Declare
each target with `target NAME RECIPE [DEPENDENCY ...]`; use `-` as the recipe
for a dependency-only target. Dependencies run before their target, and a
shared dependency runs only once per build. Unknown targets, missing
dependencies, cycles, and failed recipes stop the build with a nonzero status.

```bash
target all - compile
target compile compile_app

compile_app() {
  mkdir -p build
  cc -o build/app src/main.c
}
```

Buildfiles are trusted shell code. Recipes run from the repository directory
containing `build.sh`.

## Source-based distribution MVP

`./b2sde list` shows available packages, `./b2sde build hello` builds the
dependency closure into an unprivileged root filesystem, and
`./b2sde image hello` also creates a compressed rootfs tarball and package
manifest under `.b2sde/images/`. `./b2sde clean` removes generated build state
and the source cache. Set `B2SDE_ROOT` to use a separate distribution tree.
The initial package set is intentionally small and targets the host architecture.

Each `packages/NAME/package.sh` declares its version, optional source URL and
SHA-256, source type (`none`, `raw`, or `archive`), build/runtime dependency
arrays, and build/install function names. Recipes receive `PKG_SOURCE_DIR`,
`PKG_BUILD_DIR`, `PKG_BUILD_ROOT` (the staged build/runtime dependency
closure), and `PKG_STAGE_DIR`; install files only into the staging directory.
Source downloads are cached by checksum and verified on both cache hits and
downloads. Package files are merged in dependency order, with file collisions
rejected. Build-only dependencies are available to recipes but are excluded
from the final rootfs. Tarballs normalize ownership and timestamps using
`SOURCE_DATE_EPOCH` (default `0`).

For example, a recipe sets `PKG_BUILD_DEPS=(compiler-tools)`,
`PKG_RUNTIME_DEPS=(base-files)`, and names its hooks with
`PKG_BUILD_FN=myapp_build` and `PKG_INSTALL_FN=myapp_install`. The build hook
compiles from `PKG_SOURCE_DIR` into `PKG_BUILD_DIR`; the install hook stages
files under `PKG_STAGE_DIR`.

This MVP does not yet provide cross-compilation, isolation, binary package
repositories, signature verification, or a complete bootable operating system.
Package recipes and source code execute as the current user; use only trusted
package definitions and never run builds as root.
