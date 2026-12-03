#!/usr/bin/env bash
set -euo pipefail

# uv resolves the project from the working directory; an inherited VIRTUAL_ENV only produces warnings.
unset VIRTUAL_ENV

root="$(cd "$(dirname "$0")/.." && pwd)"
outputs="$(mktemp -d)"
trap 'rm -rf "$outputs"' EXIT

main() {
	render python single-package
	render python monorepo
	render tauri single-package
	render tauri monorepo workbench
	render tauri single-package desktop null
	render python single-package python-no-llm-io "features=[]"

	for check in \
		template-layout \
		llm-io \
		configure-tauri \
		tauri-version \
		tauri-delivery \
		initial-commit \
		workspace-tasks \
		new-package; do
		bash "$root/scripts/checks/$check.sh" "$root" "$outputs"
	done
}

render() {
	local language="$1"
	local size="$2"
	local app_slug="desktop"
	local output_name="$language-$size"
	local extra_data=""
	if [[ "$language" == tauri ]]; then
		app_slug="${3:-desktop}"
		output_name="${4:-$language-$size}"
		extra_data="${5:-}"
	else
		output_name="${3:-$language-$size}"
		extra_data="${4:-}"
	fi
	local data=(
		--data "language=$language"
		--data "repo_size=$size"
		--data "project_description=Flint template check sentinel description"
		--data "github_visibility=none"
	)
	if [[ -n "$extra_data" ]]; then
		data+=(--data "$extra_data")
	fi
	if [[ "$language" == tauri ]]; then
		data+=(
			--data "app_slug=$app_slug"
			--data "app_identifier=app.example.$app_slug"
		)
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
