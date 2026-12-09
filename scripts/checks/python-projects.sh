#!/usr/bin/env bash
set -euo pipefail

# Python discovery stays bash: python repos only guarantee task + uv (see the
# shared check-prereqs), so node and jq are unavailable. The tauri
# workspace-projects.mjs stays node for the inverse reason: its task-existence
# filtering needs `task --list-all --json` plus JSON parsing.
root="$1"
outputs="$2"
source "$root/scripts/checks/helpers.sh"

main() {
	monorepo="$outputs/python-monorepo"
	expect_paths "$monorepo" scripts/workspace-projects.sh
	reject_match "$monorepo" Taskfile.yml 'find \.'
	reject_match "$monorepo" scripts/workspace-projects.sh 'find \.'
	expect_match "$monorepo" Taskfile.yml 'scripts/workspace-projects\.sh'

	local workspace="$outputs/python-projects"
	copy_render "$monorepo" "$workspace"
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

	local projects
	projects="$(cd "$workspace" && bash scripts/workspace-projects.sh | sort)"
	if [[ "$projects" != "$(printf 'apps/checkout\nlibs/basket')" ]]; then
		echo "discovery should list only real members, got: $projects" >&2
		exit 1
	fi

	# A missing member parent must not fail discovery.
	rm -rf "$workspace/libs"
	projects="$(cd "$workspace" && bash scripts/workspace-projects.sh | sort)"
	if [[ "$projects" != "apps/checkout" ]]; then
		echo "discovery should tolerate a missing parent, got: $projects" >&2
		exit 1
	fi
}

stub_member() {
	printf 'version: "3"\ntasks:\n  check:\n    cmds:\n      - echo ok\n' >"$1/Taskfile.yml"
}

main "$@"
