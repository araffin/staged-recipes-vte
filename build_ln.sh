#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
cd "$repo_root"

if [[ -n "${CPU_COUNT:-}" ]]; then
  cpu_count="$CPU_COUNT"
elif command -v nproc >/dev/null 2>&1; then
  cpu_count="$(nproc)"
else
  cpu_count=1
fi

if [[ ! "$cpu_count" =~ ^[1-9][0-9]*$ ]]; then
  echo "CPU_COUNT must be a positive integer (got: $cpu_count)" >&2
  exit 2
fi

if [[ -t 0 && -t 1 ]]; then
  exec env CPU_COUNT="$cpu_count" python3 build-locally.py linux64
fi

if ! command -v script >/dev/null 2>&1; then
  echo "No terminal detected and the 'script' command is unavailable." >&2
  echo "Install util-linux or run this script from a terminal." >&2
  exit 1
fi

exec script -qec "CPU_COUNT=$cpu_count python3 build-locally.py linux64" /dev/null
