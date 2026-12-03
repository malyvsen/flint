#!/usr/bin/env bash
# Scaffolds a new monorepo member: a full Tauri app under apps/ or a plain
# TypeScript package under packages/. Mirrors the copier _tasks that initialize
# the first app, generalized from the initial app slug to the given name.
set -euo pipefail

if [[ $# -ne 2 ]]; then
	echo "usage: new-package.sh <name> <app|lib>" >&2
	exit 1
fi

name="$1"
kind="$2"

if ! [[ "$name" =~ ^[a-z][a-z0-9-]*$ ]]; then
	echo "name should use lowercase letters, digits, or dashes; start with a letter" >&2
	exit 1
fi

case "$kind" in
app) parent="apps" ;;
lib | package) parent="packages" ;;
*)
	echo "usage: new-package.sh <name> <app|lib>" >&2
	exit 1
	;;
esac

root="$(git rev-parse --show-toplevel)"
dir="$parent/$name"
if [[ -e "$root/$dir" ]]; then
	echo "$dir already exists" >&2
	exit 1
fi

scope="$(node -e "process.stdout.write(JSON.parse(require('fs').readFileSync(process.argv[1], 'utf8')).name)" "$root/package.json")"

if [[ "$parent" == "packages" ]]; then
	mkdir -p "$root/$dir"
	cat >"$root/$dir/package.json" <<EOF
{
	"name": "@$scope/$name",
	"private": true,
	"type": "module"
}
EOF
	cat >"$root/$dir/Taskfile.yml" <<EOF
version: "3"

includes:
  ts: ../../taskfiles/typescript.yml

tasks:
  check:
    desc: Run all checks
    cmds:
      - task: ts:check
EOF
	exit 0
fi

sibling_taskfile="$(find "$root/apps" -mindepth 2 -maxdepth 2 -name Taskfile.yml -print -quit)"
if [[ -z "$sibling_taskfile" ]]; then
	echo "no existing app to scaffold from under apps/" >&2
	exit 1
fi
template="$(dirname "$sibling_taskfile")"

mkdir -p "$root/$dir"
cp -R "$template/." "$root/$dir/"
rm -rf "$root/$dir/src-tauri" "$root/$dir/node_modules" "$root/$dir/dist"

cat >"$root/$dir/package.json" <<EOF
{
	"name": "@$scope/$name",
	"private": true,
	"type": "module",
	"scripts": {
		"dev": "vite",
		"build": "tsc && vite build",
		"tauri": "tauri"
	}
}
EOF

identifier="app.$(basename "$root" | tr '[:upper:]' '[:lower:]' | tr '_' '-').$name"
sed -i.bak \
	-e "s#^      ARTIFACT_NAME: .*#      ARTIFACT_NAME: \"$name\"#" \
	-e "s#^      APP_IDENTIFIER: .*#      APP_IDENTIFIER: \"$identifier\"#" \
	"$root/$dir/Taskfile.yml"
rm "$root/$dir/Taskfile.yml.bak"

pnpm --filter "@$scope/$name" add --save-catalog react react-dom "@tauri-apps/plugin-log"
pnpm --filter "@$scope/$name" add --save-dev --save-catalog \
	"@tauri-apps/cli" "@types/node" "@types/react" "@types/react-dom" \
	"@vitejs/plugin-react" typescript vite vitest

(cd "$root/$dir" && pnpm exec tauri init --ci \
	--app-name "$(basename "$root")" \
	--window-title "$(basename "$root")" \
	--frontend-dist ../dist \
	--dev-url http://localhost:1420 \
	--before-dev-command "pnpm dev" \
	--before-build-command "pnpm build")
node "$root/scripts/configure-tauri.mjs" "$root/$dir/src-tauri" "$identifier" "$name"

grep -q "apps/$name/src-tauri" "$root/Cargo.toml" \
	|| sed -i.bak "s#members = \[#members = [\"apps/$name/src-tauri\", #" "$root/Cargo.toml"
rm -f "$root/Cargo.toml.bak"

cargo fmt --manifest-path "$root/Cargo.toml"
cargo generate-lockfile --manifest-path "$root/Cargo.toml"
pnpm exec biome check --write --error-on-warnings "$root/$dir"
