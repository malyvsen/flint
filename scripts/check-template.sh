#!/usr/bin/env bash
set -euo pipefail

# uv resolves the project from the working directory; an inherited VIRTUAL_ENV only produces warnings.
unset VIRTUAL_ENV

root="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=checks/helpers.sh
source "$root/scripts/checks/helpers.sh"
outputs="$(mktemp -d)"
trap 'rm -rf "$outputs"' EXIT

main() {
	render python-single-package language=python repo_size=single-package
	render python-monorepo language=python repo_size=monorepo
	render tauri-single-package language=tauri repo_size=single-package app_slug=desktop
	render tauri-monorepo language=tauri repo_size=monorepo app_slug=workbench
	render null language=tauri repo_size=single-package app_slug=desktop
	render python-no-llm-io language=python repo_size=single-package features=[]

	for check in \
		template-layout \
		llm-io \
		configure-tauri \
		tauri-version \
		tauri-delivery \
		initial-commit \
		workspace-tasks \
		new-package \
		python-projects \
		render; do
		bash "$root/scripts/checks/$check.sh" "$root" "$outputs"
	done
}

render() {
	local output_name="$1"
	shift
	local data=(
		--data "project_description=$sentinel_description"
		--data "github_visibility=none"
	)
	local app_slug=""
	local pair
	for pair in "$@"; do
		data+=(--data "$pair")
		case "$pair" in
			app_slug=*) app_slug="${pair#app_slug=}" ;;
		esac
	done
	if [[ -n "$app_slug" ]]; then
		data+=(--data "app_identifier=app.example.$app_slug")
	fi
	uv run copier copy \
		--trust \
		--skip-tasks \
		--defaults \
		"${data[@]}" \
		--vcs-ref=HEAD \
		-q \
		"$root" \
		"$outputs/$output_name"
	git -C "$outputs/$output_name" init -q
}

main "$@"
