#!/usr/bin/env bash
set -euo pipefail

root="$1"
outputs="$2"

expected="chore: initialize with flint"

main() {
	check_task
	for name in python-single-package python-monorepo tauri-single-package tauri-monorepo null python-no-llm-io; do
		check_render "$outputs/$name"
	done
}

check_task() {
	if grep -Fq -- '--no-verify' "$root/copier.yml"; then
		echo "copier.yml should not contain --no-verify" >&2
		exit 1
	fi
	local commit_line
	commit_line="$(grep -n -F "$expected" "$root/copier.yml" | head -1 | cut -d: -f1)"
	if [[ -z "$commit_line" ]]; then
		echo "_tasks should contain $expected" >&2
		exit 1
	fi
	# Every task after the initial commit must be a gh-only task guarded on github_visibility.
	# The tail starts mid-task, so only `- command:` lines after the commit open new tasks.
	tail -n "+$commit_line" "$root/copier.yml" | awk '
		/- command:/ { tasks++; gh[tasks] = 0; guard[tasks] = 0; next }
		/(- gh|\[gh,)/ { if (tasks >= 1) gh[tasks] = 1 }
		/github_visibility/ { if (tasks >= 1) guard[tasks] = 1 }
		END {
			for (i = 1; i <= tasks; i++) {
				if (!gh[i]) { print "every task after the initial commit should be a gh-only task" > "/dev/stderr"; exit 1 }
				if (!guard[i]) { print "every task after the initial commit should be guarded on github_visibility" > "/dev/stderr"; exit 1 }
			}
		}
	'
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
