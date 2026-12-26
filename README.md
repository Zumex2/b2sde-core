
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
