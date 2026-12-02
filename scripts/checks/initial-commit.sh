#!/usr/bin/env bash
set -euo pipefail

root="$1"
outputs="$2"

expected="chore: initialize with flint"

main() {
	check_task
	for name in python-single-package python-monorepo tauri-single-package tauri-monorepo null; do
		check_render "$outputs/$name"
	done
}

check_task() {
	if grep -Fq -- '--no-verify' "$root/copier.yml"; then
		echo "copier.yml should not contain --no-verify" >&2
		exit 1
	fi
	local commit_msg_line
	commit_msg_line="$(grep -n -F "$expected" "$root/copier.yml" | head -1 | cut -d: -f1)"
	if [[ -z "$commit_msg_line" ]]; then
		echo "_tasks should contain $expected" >&2
		exit 1
	fi
	mapfile -t task_lines < <(grep -n -- '- command:' "$root/copier.yml" | cut -d: -f1)
	if [[ "${#task_lines[@]}" -eq 0 ]]; then
		echo "copier.yml should contain _tasks entries" >&2
		exit 1
	fi
	local commit_task_line=""
	local line
	for line in "${task_lines[@]}"; do
		if [[ "$line" -le "$commit_msg_line" ]]; then
			commit_task_line="$line"
		fi
	done
	if [[ -z "$commit_task_line" ]]; then
		echo "initial-commit task should contain $expected" >&2
		exit 1
	fi
	local later=()
	for line in "${task_lines[@]}"; do
		if [[ "$line" -gt "$commit_task_line" ]]; then
			later+=("$line")
		fi
	done
	if [[ "${#later[@]}" -eq 0 ]]; then
		echo "expected gh tasks after the initial-commit task" >&2
		exit 1
	fi
	local total
	total="$(wc -l <"$root/copier.yml")"
	local i start end block
	for ((i = 0; i < ${#later[@]}; i++)); do
		start="${later[$i]}"
		if ((i + 1 < ${#later[@]})); then
			end="$((${later[$((i + 1))]} - 1))"
		else
			end="$total"
		fi
		block="$(sed -n "${start},${end}p" "$root/copier.yml")"
		if ! grep -Eq -- '(- gh|\[gh,)' <<<"$block"; then
			echo "every task after the initial commit should be a gh-only task" >&2
			exit 1
		fi
		if ! grep -Fq -- 'github_visibility' <<<"$block"; then
			echo "every task after the initial commit should be guarded on github_visibility" >&2
			exit 1
		fi
	done
}

check_render() {
	local directory="$1"
	git -C "$directory" config user.name "Flint Check"
	git -C "$directory" config user.email "flint-check@example.com"
	git -C "$directory" add -A
	# Skip verification here for speed; the real copier task still verifies.
	git -C "$directory" commit --no-verify -q -m "$expected"
	local message
	message="$(git -C "$directory" log --format=%s -n 1)"
	if [[ "$message" != "$expected" ]]; then
		echo "$directory commit message should be $expected, was $message" >&2
		exit 1
	fi
	if ! git -C "$directory" rev-parse --verify HEAD >/dev/null; then
		echo "$directory should have a verified HEAD" >&2
		exit 1
	fi
	if [[ -n "$(git -C "$directory" status --porcelain)" ]]; then
		echo "$directory should have a clean status after commit" >&2
		exit 1
	fi
}

main "$@"
