resolve_vibe_mode() {
  local target_repo="$1" normal_flow="$2" caller_vibe=false repo_vibe=false
  local status_attempt=1 repo_attempt=1 status_code repo_error
  local vibe_status_output repo_vibe_output

  if [[ $normal_flow == true ]]; then
    printf 'false\n'
    return 0
  fi

  while :; do
    if vibe_status_output=$(a agent vibe status 2>&1); then
      caller_vibe=true
      break
    else
      status_code=$?
    fi
    if [[ $vibe_status_output == 'Vibe mode is not enabled.' || $vibe_status_output == 'Error: Vibe mode is not enabled.' ]]; then
      break
    fi
    if ((status_attempt == 2)); then
      printf 'Error: Could not determine caller vibe status after retry: %s\n' "${vibe_status_output:-exit $status_code}" >&2
      return 2
    fi
    status_attempt=$((status_attempt + 1))
  done

  while :; do
    if repo_vibe_output=$(cd "$target_repo" && a config get repo.vibe 2>&1); then
      case "$repo_vibe_output" in
        true | false)
          repo_vibe=$repo_vibe_output
          break
          ;;
        *)
          repo_error="expected true or false, got: $repo_vibe_output"
          ;;
      esac
    else
      status_code=$?
      repo_error="${repo_vibe_output:-exit $status_code}"
    fi
    if ((repo_attempt == 2)); then
      printf 'Error: Could not determine repo.vibe after retry: %s\n' "$repo_error" >&2
      return 2
    fi
    repo_attempt=$((repo_attempt + 1))
  done

  if [[ $caller_vibe == true && $repo_vibe == true ]]; then
    printf 'true\n'
  else
    printf 'false\n'
  fi
}
