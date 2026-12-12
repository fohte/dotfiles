#!/bin/bash

github_repo_from_origin() {
  local repo_root="$1"
  local origin_url
  local repo_name

  origin_url="$(git -C "$repo_root" remote get-url origin 2>&1)" || return 1
  case "$origin_url" in
    git@github.com:*) repo_name="${origin_url#git@github.com:}" ;;
    https://github.com/*) repo_name="${origin_url#https://github.com/}" ;;
    http://github.com/*) repo_name="${origin_url#http://github.com/}" ;;
    ssh://git@github.com/*) repo_name="${origin_url#ssh://git@github.com/}" ;;
    *) return 1 ;;
  esac

  repo_name="${repo_name%.git}"
  [[ "$repo_name" =~ ^[^/]+/[^/]+$ ]] || return 1
  printf '%s\n' "$repo_name"
}

repo_has_no_github_actions_workflows() {
  local repo_name="$1"
  local workflow_count

  [[ "$repo_name" =~ ^[^/]+/[^/]+$ ]] || return 1
  workflow_count="$(gh api "repos/$repo_name/actions/workflows" --jq .total_count 2>&1)" || return 1
  [[ "$workflow_count" =~ ^[0-9]+$ ]] && ((workflow_count == 0))
}
