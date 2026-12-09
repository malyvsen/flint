#!/usr/bin/env bash
set -euo pipefail

root="$1"
outputs="$2"
source "$root/scripts/checks/helpers.sh"

# Every render gets a README titled after its directory with the check description.
sentinel="Flint template check sentinel description"
for name in python-single-package python-monorepo tauri-single-package tauri-monorepo null python-no-llm-io; do
	dir="$outputs/$name"
	expect_paths "$dir" README.md
	expect_match "$dir" README.md "^# $name$"
	expect_match "$dir" README.md "$sentinel"
done

python_single="$outputs/python-single-package"
expect_paths "$python_single" Taskfile.yml taskfiles/python.yml .gitignore scripts/check-prereqs.sh
reject_paths "$python_single" package.json apps libs scripts/new-package.sh taskfiles/rust.yml
expect_match "$python_single" Taskfile.yml '^  fix:$'
reject_match "$python_single" Taskfile.yml 'new-package'
expect_match "$python_single" scripts/check-prereqs.sh 'programs=\(task uv\)'
expect_match "$python_single" .gitignore '__pycache__/'
reject_match "$python_single" .gitignore 'node_modules/'

python_mono="$outputs/python-monorepo"
expect_paths "$python_mono" Taskfile.yml apps/.gitkeep libs/.gitkeep scripts/new-package.sh scripts/workspace-projects.sh taskfiles/python.yml .gitignore scripts/check-prereqs.sh
reject_paths "$python_mono" package.json pnpm-workspace.yaml taskfiles/rust.yml
expect_match "$python_mono" Taskfile.yml '^  fix:$'
expect_match "$python_mono" Taskfile.yml '^  new-package:$'
expect_match "$python_mono" scripts/check-prereqs.sh 'programs=\(task uv\)'
expect_match "$python_mono" .gitignore '__pycache__/'
reject_match "$python_mono" .gitignore 'node_modules/'

tauri_single="$outputs/tauri-single-package"
expect_paths "$tauri_single" \
	.gitignore \
	package.json \
	scripts/check-prereqs.sh \
	scripts/tauri/build.mjs \
	scripts/tauri/bump.mjs \
	scripts/tauri/install-macos.mjs \
	scripts/tauri/logs.mjs \
	src/App.tsx \
	src/logger.ts \
	taskfiles/rust.yml \
	taskfiles/tauri.yml \
	taskfiles/typescript.yml
reject_paths "$tauri_single" \
	Cargo.toml \
	apps \
	libs \
	pnpm-workspace.yaml \
	scripts/configure-tauri.mjs \
	scripts/new-package.sh \
	scripts/workspace-projects.mjs \
	taskfiles/python.yml
generated_package_fields='"(packageManager|version|dependencies|devDependencies)"'
reject_match "$tauri_single" package.json "$generated_package_fields"
reject_match "$tauri_single" package.json '"@tauri-apps/plugin-log"'
expect_match "$tauri_single" src/main.tsx 'from "\./logger"'
expect_match "$tauri_single" src/main.tsx 'initLogging\(\)'
expect_match "$tauri_single" biome.json 'schemas/latest/schema.json'
expect_match "$tauri_single" taskfiles/tauri.yml 'logs\.mjs'
expect_match "$tauri_single" Taskfile.yml 'APP_IDENTIFIER:'
reject_match "$tauri_single" Taskfile.yml 'new-package'
expect_match "$tauri_single" scripts/check-prereqs.sh 'programs=\(task pnpm node cargo\)'
expect_match "$tauri_single" .gitignore 'node_modules/'
reject_match "$tauri_single" .gitignore '__pycache__/'
expect_task "$tauri_single" build
expect_task "$tauri_single" bump
expect_task "$tauri_single" deploy
expect_task "$tauri_single" logs

null_named="$outputs/null"
expect_match "$null_named" Taskfile.yml '^      ARTIFACT_NAME: "null"$'
expect_task "$null_named" build

tauri_mono="$outputs/tauri-monorepo"
expect_paths "$tauri_mono" \
	.gitignore \
	Cargo.toml \
	Taskfile.yml \
	apps/workbench/Taskfile.yml \
	apps/workbench/package.json \
	apps/workbench/src/logger.ts \
	package.json \
	packages/.gitkeep \
	pnpm-workspace.yaml \
	scripts/check-prereqs.sh \
	scripts/tauri/build.mjs \
	scripts/tauri/bump.mjs \
	scripts/tauri/install-macos.mjs \
	scripts/tauri/logging.rs \
	scripts/tauri/logs.mjs \
	scripts/configure-tauri.mjs \
	scripts/new-package.sh \
	scripts/workspace-projects.mjs \
	taskfiles/tauri.yml
reject_paths "$tauri_mono" apps/desktop libs src taskfiles/python.yml
reject_match "$tauri_mono" package.json "$generated_package_fields"
reject_match "$tauri_mono/apps/workbench" package.json "$generated_package_fields"
reject_match "$tauri_mono/apps/workbench" package.json '"@tauri-apps/plugin-log"'
expect_match "$tauri_mono" apps/workbench/src/main.tsx 'from "\./logger"'
expect_match "$tauri_mono" apps/workbench/src/main.tsx 'initLogging\(\)'
expect_match "$tauri_mono" pnpm-workspace.yaml '^catalog: \{\}$'
expect_match "$tauri_mono" Taskfile.yml '^  DEFAULT_PROJECT: apps/workbench$'
expect_match "$tauri_mono" Taskfile.yml '^  new-package:$'
expect_match "$tauri_mono" apps/workbench/Taskfile.yml 'APP_IDENTIFIER:'
expect_match "$tauri_mono" scripts/check-prereqs.sh 'programs=\(task pnpm node cargo\)'
expect_match "$tauri_mono" .gitignore 'node_modules/'
reject_match "$tauri_mono" .gitignore '__pycache__/'
expect_task "$tauri_mono" build
expect_task "$tauri_mono" deploy
reject_task "$tauri_mono" bump
expect_task "$tauri_mono/apps/workbench" build
expect_task "$tauri_mono/apps/workbench" bump
expect_task "$tauri_mono/apps/workbench" deploy
expect_task "$tauri_mono/apps/workbench" logs
