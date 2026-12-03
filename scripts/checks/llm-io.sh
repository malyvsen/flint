#!/usr/bin/env bash
set -euo pipefail

root="$1"
outputs="$2"
source "$root/scripts/checks/helpers.sh"

expect_match "$outputs/python-single-package" AGENTS.md "LLM I/O"
reject_match "$outputs/python-no-llm-io" AGENTS.md "LLM I/O"
