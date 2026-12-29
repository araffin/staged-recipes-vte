#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
cd "$repo_root"

usage() {
  echo "Usage: $0 {anaconda|prefix}" >&2
}

if [[ $# -ne 1 ]]; then
  usage
  exit 2
fi

case "$1" in
  anaconda|prefix) ;;
  *)
    usage
    exit 2
    ;;
esac

recipe="recipes/links_and_nodes/recipe.yaml"
version="$(awk '
  /^context:/ { in_context = 1; next }
  in_context && /^[^[:space:]]/ { exit }
  in_context && $1 == "version:" { gsub(/"/, "", $2); print $2; exit }
' "$recipe")"
build_number="$(awk '
  /^build:/ { in_build = 1; next }
  in_build && /^[^[:space:]]/ { exit }
  in_build && $1 == "number:" { print $2; exit }
' "$recipe")"

if [[ -z "$version" || -z "$build_number" ]]; then
  echo "Could not read version/build number from $recipe" >&2
  exit 1
fi

shopt -s nullglob
packages=("$repo_root"/build_artifacts/linux-64/liblinks_and_nodes-"$version"-*_"$build_number".conda)
if [[ ${#packages[@]} -eq 0 ]]; then
  echo "No build $build_number packages found for liblinks_and_nodes $version." >&2
  echo "Build first with ./build_ln.sh" >&2
  exit 1
fi

printf 'Packages selected for upload:\n'
printf '  %s\n' "${packages[@]}"

case "$1" in
  anaconda)
    exec pixi upload anaconda \
      --owner "${ANACONDA_OWNER:-araffin}" \
      --channel "${ANACONDA_CHANNEL:-main}" \
      --skip-existing \
      "${packages[@]}"
    ;;
  prefix)
    exec pixi upload prefix \
      --channel "${PREFIX_CHANNEL:-links-and-nodes}" \
      --skip-existing \
      "${packages[@]}"
    ;;
  *)
    usage
    exit 2
    ;;
esac
