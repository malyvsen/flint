#!/usr/bin/env bash
set -euo pipefail

# Generated repos must carry what the user entered, never tool placeholders.
# Full renders (copier _tasks included) are the only way the task-generated
# files (pyproject.toml, src-tauri/Cargo.toml) exist, so this check renders
# them for real, once with the sentinel description and once with the empty
# default every variant must also survive.
root="$1"
outputs="$2"
source "$root/scripts/checks/helpers.sh"

sentinel="Flint template check sentinel description"

main() {
	check_python single-package "$sentinel" '^description = "Flint template check sentinel description"$'
	check_python monorepo "$sentinel" '^description = "Flint template check sentinel description"$'
	check_python single-package "" '^description = ""$'
	check_python monorepo "" '^description = ""$'
	check_tauri single-package "$sentinel" '^description = "Flint template check sentinel description"$'
	check_tauri monorepo "$sentinel" '^description = "Flint template check sentinel description"$'
	check_tauri single-package "" '^description = ""$'
	check_tauri monorepo "" '^description = ""$'
	check_new_package
}

render_full() {
	local name="$1" language="$2" repo_size="$3" description="$4"
	shift 4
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

expect_description() {
	local directory="$1" path="$2" pattern="$3"
	expect_match "$directory" "$path" "$pattern"
	reject_match "$directory" "$path" 'Add your description here'
	reject_match "$directory" "$path" 'A Tauri App'
	reject_match "$directory" "$path" '^authors = \["you"\]$'
	reject_match "$directory" "$path" '^license = ""$'
	reject_match "$directory" "$path" '^repository = ""$'
}

check_python() {
	local repo_size="$1" description="$2" pattern="$3"
	local suffix="empty"
	[[ -n "$description" ]] && suffix="sentinel"
	local name="description-python-$repo_size-$suffix"
	render_full "$name" python "$repo_size" "$description"
	expect_description "$outputs/$name" pyproject.toml "$pattern"
	expect_match "$outputs/$name" README.md '^# '"$name"'$'
	if [[ -n "$description" ]]; then
		expect_match "$outputs/$name" README.md "$sentinel"
	fi
}

check_tauri() {
	local repo_size="$1" description="$2" pattern="$3"
	local suffix="empty"
	[[ -n "$description" ]] && suffix="sentinel"
	local name="description-tauri-$repo_size-$suffix"
	render_full "$name" tauri "$repo_size" "$description"
	local cargo="src-tauri/Cargo.toml"
	[[ "$repo_size" == monorepo ]] && cargo="apps/workbench/src-tauri/Cargo.toml"
	expect_description "$outputs/$name" "$cargo" "$pattern"
}

# Members scaffolded later never got a project_description prompt: uv/tauri
# placeholders must still not appear, and the description stays empty.
check_new_package() {
	local workspace="$outputs/description-new-package-python"
	copy_render "$outputs/python-monorepo" "$workspace"
	(cd "$workspace" && unset VIRTUAL_ENV && uv init --bare --vcs none -q)
	task -d "$workspace" new-package NAME=basket KIND=lib >/dev/null
	expect_description "$workspace" libs/basket/pyproject.toml '^description = ""$'

	local tauri_workspace="$outputs/description-new-package-tauri"
	copy_render "$outputs/tauri-monorepo" "$tauri_workspace"
	prepare_tauri_app "$tauri_workspace/apps/workbench" workbench
	fake_tauri_bin "$tauri_workspace"
	PATH="$tauri_workspace/.test-bin:$PATH" task -d "$tauri_workspace" new-package NAME=sibling KIND=app >/dev/null
	expect_description "$tauri_workspace" apps/sibling/src-tauri/Cargo.toml '^description = ""$'
}

# Mirrors the fake pnpm in checks/new-package.sh; the src-tauri tree it emits
# carries the same placeholders `tauri init` seeds in a real generation.
fake_tauri_bin() {
	local workspace="$1"
	local bin="$workspace/.test-bin"
	mkdir -p "$bin"
	cat >"$bin/pnpm" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
if [[ "${1:-}" == "add" ]]; then exit 0; fi
if [[ "${1:-}" == "exec" && "${2:-}" == "tauri" ]]; then
	mkdir -p src-tauri/src src-tauri/capabilities
	cat >src-tauri/tauri.conf.json <<'JSON'
{
	"identifier": "com.tauri.dev",
	"version": "0.1.0",
	"bundle": {}
}
JSON
	cat >src-tauri/Cargo.toml <<'TOML'
[package]
name = "app"
version = "0.1.0"
description = "A Tauri App"
authors = ["you"]
license = ""
repository = ""
edition = "2024"
rust-version = "1.90"

[lib]
name = "app_lib"

[dependencies]
log = "0.4"
tauri-plugin-log = "2"
TOML
	cat >src-tauri/capabilities/default.json <<'JSON'
{
  "$schema": "../gen/schemas/desktop-schema.json",
  "identifier": "default",
  "description": "enables the default permissions",
  "windows": ["main"],
  "permissions": ["core:default"]
}
JSON
	printf '#[cfg_attr(mobile, tauri::mobile_entry_point)]\npub fn run() {}\n' >src-tauri/src/lib.rs
	printf 'fn main() { app_lib::run() }\n' >src-tauri/src/main.rs
	exit 0
fi
exit 0
EOF
	chmod +x "$bin/pnpm"
	local real_cargo
	real_cargo="$(command -v cargo)"
	cat >"$bin/cargo" <<EOF
#!/usr/bin/env bash
set -euo pipefail
if [[ "\${1:-}" == "metadata" ]]; then exec "$real_cargo" "\$@"; fi
exit 0
EOF
	chmod +x "$bin/cargo"
}

main "$@"
