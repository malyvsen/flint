# Description entered for every check render; generated files must carry it
# verbatim and never the placeholders uv/tauri init would seed instead.
sentinel_description="Flint template check sentinel description"

expect_paths() {
	local directory="$1"
	shift
	for path in "$@"; do
		if [[ ! -e "$directory/$path" ]]; then
			echo "$directory should contain $path" >&2
			exit 1
		fi
	done
}

reject_paths() {
	local directory="$1"
	shift
	for path in "$@"; do
		if [[ -e "$directory/$path" ]]; then
			echo "$directory should not contain $path" >&2
			exit 1
		fi
	done
}

expect_match() {
	local directory="$1"
	local path="$2"
	local pattern="$3"
	if ! grep -Eq "$pattern" "$directory/$path"; then
		echo "$directory/$path should match $pattern" >&2
		exit 1
	fi
}

reject_match() {
	local directory="$1"
	local path="$2"
	local pattern="$3"
	if grep -Eq "$pattern" "$directory/$path"; then
		echo "$directory/$path should not match $pattern" >&2
		exit 1
	fi
}

expect_no_description_placeholders() {
	local directory="$1"
	local path="$2"
	reject_match "$directory" "$path" 'Add your description here'
	reject_match "$directory" "$path" 'A Tauri App'
	reject_match "$directory" "$path" '^authors = \["you"\]$'
	reject_match "$directory" "$path" '^license = ""$'
	reject_match "$directory" "$path" '^repository = ""$'
}

expect_task() {
	local directory="$1"
	local task_name="$2"
	if ! task -d "$directory" -n "$task_name" >/dev/null 2>&1; then
		echo "$directory should define task $task_name" >&2
		exit 1
	fi
}

reject_task() {
	local directory="$1"
	local task_name="$2"
	if task -d "$directory" -n "$task_name" >/dev/null 2>&1; then
		echo "$directory should not define task $task_name" >&2
		exit 1
	fi
}

copy_render() {
	local source="$1"
	local destination="$2"
	rm -rf "$destination"
	cp -R "$source" "$destination"
}

cargo_metadata_field() {
	local manifest="$1"
	local field="$2"
	cargo metadata --format-version 1 --locked --no-deps --manifest-path "$manifest" |
		node -e "let input = ''; process.stdin.on('data', chunk => input += chunk).on('end', () => process.stdout.write(JSON.parse(input)[process.argv[1]]))" "$field"
}

# Fakes `pnpm add|exec tauri` and `cargo metadata` so new-package can scaffold
# a Tauri app offline. The Cargo.toml it emits mirrors what `tauri init` seeds,
# description placeholders included.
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

prepare_tauri_app() {
	local app="$1"
	local name="${2:-fixture}"
	local version="${3:-0.1.0}"
	mkdir -p "$app/src-tauri/src"
	cat >"$app/src-tauri/Cargo.toml" <<EOF
[package]
name = "$name"
version = "$version"
edition = "2024"

[lib]
path = "src/lib.rs"
EOF
	printf '\n' >"$app/src-tauri/src/lib.rs"
}
