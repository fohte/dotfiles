#!/bin/bash

repo_has_no_github_actions_workflows() {
  local repo_name="$1"
  local workflow_count

  [[ "$repo_name" =~ ^[^/]+/[^/]+$ ]] || return 1
  workflow_count="$(
    {
      set -o pipefail
      gh api --paginate "repos/$repo_name/actions/workflows" \
        --jq '[.workflows[] | select((.path | type) == "string" and (.path | startswith(".github/workflows/")))] | length' 2>&1 |
        jq -s 'add'
    } 2>&1
  )" || return 1
  [[ "$workflow_count" =~ ^[0-9]+$ ]] && ((workflow_count == 0))
}
