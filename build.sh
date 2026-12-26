#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
BUILD_FILE="$ROOT_DIR/Buildfile"
GOAL=""

usage() {
  cat <<'EOF'
Usage: ./build.sh [-f FILE] [TARGET]

Run a target from a Bash Buildfile. The first declared target is the default.
Use -f to select a Buildfile; paths are relative to the current directory.

Options:
  -f FILE   Read FILE instead of ./Buildfile
  -h        Show this help and the available targets
EOF
}

while (($#)); do
  case "$1" in
    -f)
      if (($# < 2)); then
        printf 'build: -f requires a file path\n' >&2
        exit 2
      fi
      BUILD_FILE="$2"
      [[ "$BUILD_FILE" = /* ]] || BUILD_FILE="$PWD/$BUILD_FILE"
      shift 2
      ;;
    -h|--help)
      GOAL="help"
      shift
      ;;
    -*)
      printf 'build: unknown option: %s\n' "$1" >&2
      usage >&2
      exit 2
      ;;
    *)
      if [[ -n "$GOAL" ]]; then
        printf 'build: expected at most one target\n' >&2
        exit 2
      fi
      GOAL="$1"
      shift
      ;;
  esac
done

if [[ "$GOAL" == "help" ]]; then
  usage
  if [[ -f "$BUILD_FILE" ]]; then
    declare -A BUILD_RECIPES=()
    declare -A BUILD_DEPS=()
    declare -a BUILD_TARGETS=()
    target() {
      local name="${1-}"
      local recipe="${2-}"
      if [[ "$name" =~ ^[a-zA-Z0-9][a-zA-Z0-9_-]*$ && "$name" != "help" ]]; then
        BUILD_TARGETS+=("$name")
        BUILD_RECIPES["$name"]="$recipe"
        BUILD_DEPS["$name"]="${*:3}"
      fi
    }
    source "$BUILD_FILE"
    printf '\nTargets:\n'
    printf '  %-16s %s\n' "help" "Show this help"
    for target in "${BUILD_TARGETS[@]}"; do
      printf '  %-16s %s\n' "$target" "${BUILD_DEPS[$target]:-(no dependencies)}"
    done
  fi
  exit 0
fi

if [[ ! -f "$BUILD_FILE" ]]; then
  printf 'build: Buildfile not found: %s\n' "$BUILD_FILE" >&2
  exit 2
fi

declare -A BUILD_RECIPES=()
declare -A BUILD_DEPS=()
declare -A BUILD_STATES=()
declare -a BUILD_TARGETS=()

target() {
  if (($# < 2)); then
    printf 'build: target requires a name and recipe (use - for no recipe)\n' >&2
    return 2
  fi
  local name="$1"
  local recipe="$2"
  shift 2
  if [[ ! "$name" =~ ^[a-zA-Z0-9][a-zA-Z0-9_-]*$ || "$name" == "help" ]]; then
    printf 'build: invalid or reserved target name: %s\n' "$name" >&2
    return 2
  fi
  if [[ -n "${BUILD_RECIPES[$name]+x}" ]]; then
    printf 'build: target defined more than once: %s\n' "$name" >&2
    return 2
  fi
  if [[ "$recipe" != "-" && ! "$recipe" =~ ^[a-zA-Z_][a-zA-Z0-9_]*$ ]]; then
    printf 'build: invalid recipe function for target %s: %s\n' "$name" "$recipe" >&2
    return 2
  fi
  BUILD_TARGETS+=("$name")
  BUILD_RECIPES["$name"]="$recipe"
  BUILD_DEPS["$name"]="$*"
}

source "$BUILD_FILE"

if ((${#BUILD_TARGETS[@]} == 0)); then
  printf 'build: no targets declared in %s\n' "$BUILD_FILE" >&2
  exit 2
fi

print_targets() {
  printf 'Targets:\n'
  printf '  %-16s %s\n' "help" "Show this help"
  local target
  for target in "${BUILD_TARGETS[@]}"; do
    printf '  %-16s %s\n' "$target" "${BUILD_DEPS[$target]:-(no dependencies)}"
  done
}

if [[ -z "$GOAL" ]]; then
  GOAL="${BUILD_TARGETS[0]}"
fi

if [[ -z "${BUILD_RECIPES[$GOAL]+x}" ]]; then
  printf 'build: unknown target: %s\n\n' "$GOAL" >&2
  print_targets >&2
  exit 2
fi

run_target() {
  local name="$1"
  local dep
  local recipe
  local status

  if [[ "${BUILD_STATES[$name]-}" == "done" ]]; then
    return 0
  fi
  if [[ "${BUILD_STATES[$name]-}" == "running" ]]; then
    printf 'build: dependency cycle detected at target: %s\n' "$name" >&2
    return 2
  fi
  BUILD_STATES["$name"]="running"

  for dep in ${BUILD_DEPS[$name]}; do
    if [[ -z "${BUILD_RECIPES[$dep]+x}" ]]; then
      printf 'build: target %s depends on unknown target: %s\n' "$name" "$dep" >&2
      return 2
    fi
    run_target "$dep"
  done

  recipe="${BUILD_RECIPES[$name]}"
  if [[ "$recipe" != "-" ]]; then
    if ! declare -F "$recipe" >/dev/null; then
      printf 'build: recipe function %s for target %s is not defined\n' "$recipe" "$name" >&2
      return 2
    fi
    printf '==> %s\n' "$name"
    if "$recipe"; then
      :
    else
      status=$?
      printf 'build: target failed: %s\n' "$name" >&2
      return "$status"
    fi
  fi
  BUILD_STATES["$name"]="done"
}

cd "$ROOT_DIR"
run_target "$GOAL"
