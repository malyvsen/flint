#!/usr/bin/env bash
set -euo pipefail

# Contract check for the two new-package.sh bodies, which stay separate on
# purpose (python body is uv-init plus a tiny Taskfile; tauri body clones a
# sibling app and rewires Cargo/pnpm identifiers). Both must agree on the
# shared header: `new-package.sh <name> <app|lib>` usage and the lowercase-name
# rule mirroring the copier.yml app_slug validator. Rejection cases below lock
# that header; happy paths above lock each body.
root="$1"
outputs="$2"
source "$root/scripts/checks/helpers.sh"

main() {
	check_python
	check_tauri
}

check_python() {
	local workspace="$outputs/new-package-python"
	copy_render "$outputs/python-monorepo" "$workspace"
	(cd "$workspace" && unset VIRTUAL_ENV && uv init --bare --vcs none -q)

	task -d "$workspace" new-package NAME=basket KIND=lib
	task -d "$workspace" new-package NAME=checkout KIND=app

	for project in libs/basket apps/checkout; do
		expect_match "$workspace/$project" Taskfile.yml '^  python: \.\./\.\./taskfiles/python\.yml$'
		expect_match "$workspace/$project" Taskfile.yml 'task: python:check'
		reject_match "$workspace/$project" Taskfile.yml 'base'
	done

	local tree
	tree="$(cd "$workspace" && unset VIRTUAL_ENV && uv tree --offline)"
	for member in basket checkout; do
		if ! grep -Eq "^$member v" <<<"$tree"; then
			echo "$workspace should resolve $member as a workspace member" >&2
			exit 1
		fi
	done

	check_shared_header "$workspace"
}

check_tauri() {
	local workspace="$outputs/new-package-tauri"
	copy_render "$outputs/tauri-monorepo" "$workspace"
	prepare_tauri_app "$workspace/apps/workbench" workbench
	fake_bin "$workspace"

	PATH="$workspace/.test-bin:$PATH" task -d "$workspace" new-package NAME=sibling KIND=app
	PATH="$workspace/.test-bin:$PATH" task -d "$workspace" new-package NAME=helpers KIND=lib

	expect_match "$workspace/apps/sibling" Taskfile.yml 'taskfile: \.\./\.\./taskfiles/tauri\.yml'
	expect_match "$workspace/apps/sibling" Taskfile.yml 'taskfile: \.\./\.\./taskfiles/rust\.yml'
	expect_match "$workspace/apps/sibling" Taskfile.yml '\.\./\.\./taskfiles/typescript\.yml'
	expect_match "$workspace/apps/sibling" Taskfile.yml 'ARTIFACT_NAME: "sibling"'
	expect_match "$workspace/apps/sibling" Taskfile.yml 'APP_IDENTIFIER: "app\.new-package-tauri\.sibling"'
	reject_match "$workspace/apps/sibling" Taskfile.yml 'base'

	expect_match "$workspace/packages/helpers" Taskfile.yml '^  ts: \.\./\.\./taskfiles/typescript\.yml$'
	expect_match "$workspace/packages/helpers" Taskfile.yml 'task: ts:check'
	reject_match "$workspace/packages/helpers" Taskfile.yml 'base'
	expect_match "$workspace" pnpm-workspace.yaml 'packages/\*'

	expect_match "$workspace" Cargo.toml 'apps/sibling/src-tauri'
	local members
	members="$(cargo_metadata_members "$workspace")"
	for manifest in apps/sibling/src-tauri/Cargo.toml apps/workbench/src-tauri/Cargo.toml; do
		if ! grep -Fq "$workspace/$manifest" <<<"$members"; then
			echo "$manifest should resolve as a workspace member" >&2
			exit 1
		fi
	done

	local projects
	projects="$(cd "$workspace" && node scripts/workspace-projects.mjs check)"
	for project in apps/sibling packages/helpers; do
		if ! grep -Fxq "$project" <<<"$projects"; then
			echo "$project should be discovered by workspace-projects.mjs" >&2
			exit 1
		fi
	done

	check_shared_header "$workspace"
}

# Both new-package.sh variants share only their arg-validation header: the
# `new-package.sh <name> <app|lib>` usage and the lowercase-name rule. These
# rejections must stay identical even as the scaffolding bodies diverge.
check_shared_header() {
	local workspace="$1"
	expect_rejection "$workspace" 'lowercase letters, digits, or dashes' 'Bad_Name' lib
	expect_rejection "$workspace" 'usage: new-package.sh' goodname service
	expect_rejection "$workspace" 'usage: new-package.sh' onlyone
}

expect_rejection() {
	local workspace="$1"
	local pattern="$2"
	shift 2
	local output
	if output="$(cd "$workspace" && bash scripts/new-package.sh "$@" 2>&1)"; then
		echo "$workspace should reject: new-package.sh $*" >&2
		exit 1
	fi
	if ! grep -Fq "$pattern" <<<"$output"; then
		echo "$workspace rejection should mention $pattern, got: $output" >&2
		exit 1
	fi
}

fake_bin() {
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

cargo_metadata_members() {
	local workspace="$1"
	cargo metadata --format-version 1 --no-deps --manifest-path "$workspace/Cargo.toml" |
		node -e "let input = ''; process.stdin.on('data', chunk => input += chunk).on('end', () => { for (const member of JSON.parse(input).packages) process.stdout.write(member.manifest_path + '\n'); })"
}

main "$@"
