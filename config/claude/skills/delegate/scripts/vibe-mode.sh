forward_vibe_status_warnings() {
  local output="$1" line
  while IFS= read -r line; do
    [[ $line == Warning:* ]] && printf '%s\n' "$line" >&2
  done <<< "$output"
}

is_vibe_disabled_message() {
  local output="$1" line matched=false
  while IFS= read -r line; do
    [[ -n $line ]] || continue
    [[ $line == Warning:* ]] && continue
    case "$line" in
      'Vibe mode is not enabled.' | 'Error: Vibe mode is not enabled.')
        matched=true
        ;;
      *)
        return 1
        ;;
    esac
  done <<< "$output"
  [[ $matched == true ]]
}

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
      status_code=0
    else
      status_code=$?
    fi
    forward_vibe_status_warnings "$vibe_status_output"
    if ((status_code == 0)); then
      caller_vibe=true
      break
    fi
    if is_vibe_disabled_message "$vibe_status_output"; then
      printf 'false\n'
      return 0
    fi
    if ((status_attempt == 2)); then
      printf 'Error: Could not determine caller vibe status after retry (exit %s; output: %s).\n' \
        "$status_code" "${vibe_status_output:-empty}" >&2
      return 2
    fi
    status_attempt=$((status_attempt + 1))
  done

  while :; do
    if repo_vibe_output=$(cd "$target_repo" && a config get repo.vibe); then
      status_code=0
    else
      status_code=$?
    fi
    if ((status_code == 0)); then
      case "$repo_vibe_output" in
        true | false)
          repo_vibe=$repo_vibe_output
          break
          ;;
        *)
          repo_error="expected true or false, got: ${repo_vibe_output:-empty output}"
          ;;
      esac
    else
      repo_error="exit $status_code; stdout: ${repo_vibe_output:-empty}"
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
