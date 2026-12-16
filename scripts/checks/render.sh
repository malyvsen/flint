#!/usr/bin/env bash
set -euo pipefail

# Full renders (copier _tasks included) are the only way the task-generated
# files (pyproject.toml, src-tauri/Cargo.toml) exist, so description checks
# render for real — once with the sentinel description and once with the empty
# default every variant must also survive.
root="$1"
outputs="$2"
source "$root/scripts/checks/helpers.sh"

main() {
	check_python single-package
	check_python monorepo
	check_python single-package ""
	check_python monorepo ""
	check_tauri single-package
	check_tauri monorepo
	check_tauri single-package ""
	check_tauri monorepo ""
}

render_full() {
	local name="$1" language="$2" repo_size="$3" description="$4"
	local data=(
		--data "language=$language"
		--data "repo_size=$repo_size"
		--data "project_description=$description"
		--data "github_visibility=none"
	)
	if [[ "$language" == tauri ]]; then
		data+=(--data "app_slug=workbench" --data "app_identifier=app.example.workbench")
	fi
	# Uncommitted template changes are expected on the branch under test.
	PYTHONWARNINGS=ignore:Dirty\ template\ changes:UserWarning \
		env -u VIRTUAL_ENV uv run copier copy --trust --defaults "${data[@]}" \
			--vcs-ref=HEAD -q "$root" "$outputs/$name"
	git -C "$outputs/$name" config user.name "Flint Check"
	git -C "$outputs/$name" config user.email "flint-check@example.com"
}

# The expected description line is the entered description, verbatim.
check_description() {
	local directory="$1" path="$2" description="$3"
	expect_match "$directory" "$path" '^description = "'"$description"'"$'
	expect_no_description_placeholders "$directory" "$path"
}

check_python() {
	# ${2-default}: an explicitly empty description must stay empty.
	local repo_size="$1" description="${2-$sentinel_description}"
	local suffix="empty"
	[[ -n "$description" ]] && suffix="sentinel"
	local name="description-python-$repo_size-$suffix"
	render_full "$name" python "$repo_size" "$description"
	check_description "$outputs/$name" pyproject.toml "$description"
	expect_match "$outputs/$name" README.md '^# '"$name"'$'
	[[ -z "$description" ]] || expect_match "$outputs/$name" README.md "$description"
}

check_tauri() {
	# ${2-default}: an explicitly empty description must stay empty.
	local repo_size="$1" description="${2-$sentinel_description}"
	local suffix="empty"
	[[ -n "$description" ]] && suffix="sentinel"
	local name="description-tauri-$repo_size-$suffix"
	render_full "$name" tauri "$repo_size" "$description"
	local cargo="src-tauri/Cargo.toml"
	[[ "$repo_size" == monorepo ]] && cargo="apps/workbench/src-tauri/Cargo.toml"
	check_description "$outputs/$name" "$cargo" "$description"
}

main "$@"
