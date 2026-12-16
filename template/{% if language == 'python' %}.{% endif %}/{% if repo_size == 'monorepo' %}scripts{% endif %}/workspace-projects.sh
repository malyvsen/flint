#!/usr/bin/env bash
set -euo pipefail

# List monorepo members: immediate children of the known member parents that
# contain a Taskfile.yml. Only these directories are walked, so nested
# checkouts, caches, and deeper Taskfiles inside a real member never match.
for parent in apps libs; do
	[[ -d "$parent" ]] || continue
	for dir in "$parent"/*/; do
		if [[ -f "$dir/Taskfile.yml" ]]; then
			printf '%s\n' "${dir%/}"
		fi
	done
done
