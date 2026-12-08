#!/usr/bin/env bash
set -euo pipefail

root="$1"
outputs="$2"
source "$root/scripts/checks/helpers.sh"

main() {
	mono="$outputs/python-monorepo"
	reject_match "$mono" Taskfile.yml 'find \.'
	expect_match "$mono" Taskfile.yml 'for parent in apps libs'

	local workspace="$outputs/python-projects"
	copy_render "$mono" "$workspace"
	mkdir -p "$workspace/apps/checkout" "$workspace/libs/basket"
	stub_member "$workspace/apps/checkout"
	stub_member "$workspace/libs/basket"

	# Decoys covering the whole class: nested checkouts, tooling dot-dirs,
	# and Taskfiles nested deeper inside a real member.
	mkdir -p \
		"$workspace/.samokod/worktrees/sentinel/apps/sneaky" \
		"$workspace/.samokod/worktrees/sentinel/libs/sneaky" \
		"$workspace/.venv/sneaky" \
		"$workspace/apps/checkout/nested"
	printf 'version: "3"\n' >"$workspace/.samokod/worktrees/sentinel/Taskfile.yml"
	stub_member "$workspace/.samokod/worktrees/sentinel/apps/sneaky"
	stub_member "$workspace/.samokod/worktrees/sentinel/libs/sneaky"
	stub_member "$workspace/.venv/sneaky"
	stub_member "$workspace/apps/checkout/nested"

	local discovery
	discovery="$(sed -n 's/^[[:space:]]*sh: //p' "$workspace/Taskfile.yml")"
	local projects
	projects="$(cd "$workspace" && eval "$discovery" | sort)"
	if [[ "$projects" != "$(printf 'apps/checkout\nlibs/basket')" ]]; then
		echo "discovery should list only real members, got: $projects" >&2
		exit 1
	fi

	# A missing member parent must not fail discovery.
	rm -rf "$workspace/libs"
	projects="$(cd "$workspace" && eval "$discovery" | sort)"
	if [[ "$projects" != "apps/checkout" ]]; then
		echo "discovery should tolerate a missing parent, got: $projects" >&2
		exit 1
	fi
}

stub_member() {
	printf 'version: "3"\ntasks:\n  check:\n    cmds:\n      - echo ok\n' >"$1/Taskfile.yml"
}

main "$@"
