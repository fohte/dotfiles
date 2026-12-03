is_vibe_disabled_message() {
  local stdout="$1" stderr="$2" line matched=false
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
  done < <(printf '%s\n%s\n' "$stdout" "$stderr")
  [[ $matched == true ]]
}

resolve_vibe_mode() {
  local target_repo="$1" normal_flow="$2" caller_vibe=false repo_vibe=false
  local status_attempt=1 repo_attempt=1 status_code repo_error status_stderr
  local vibe_status_output repo_vibe_output stderr_file

  if [[ $normal_flow == true ]]; then
    printf 'false\n'
    return 0
  fi

  if ! stderr_file=$(mktemp "$AGENT_TMPDIR/vibe-mode-stderr.XXXXXX"); then
    printf 'Error: Could not create vibe-check stderr file in AGENT_TMPDIR.\n' >&2
    return 2
  fi
  trap "rm -f -- $(printf '%q' "$stderr_file")" EXIT

  while :; do
    if vibe_status_output=$(a agent vibe status 2>"$stderr_file"); then
      status_code=0
    else
      status_code=$?
    fi
    status_stderr=$(<"$stderr_file")
    [[ -z $status_stderr ]] || printf '%s\n' "$status_stderr" >&2
    if ((status_code == 0)); then
      caller_vibe=true
      break
    fi
    if is_vibe_disabled_message "$vibe_status_output" "$status_stderr"; then
      printf 'false\n'
      return 0
    fi
    if ((status_attempt == 2)); then
      printf 'Error: Could not determine caller vibe status after retry (exit %s; stdout: %s; stderr: %s).\n' \
        "$status_code" "${vibe_status_output:-empty}" "${status_stderr:-empty}" >&2
      return 2
    fi
    status_attempt=$((status_attempt + 1))
  done

  while :; do
    if repo_vibe_output=$(cd "$target_repo" && a config get repo.vibe 2>"$stderr_file"); then
      status_code=0
    else
      status_code=$?
    fi
    status_stderr=$(<"$stderr_file")
    [[ -z $status_stderr ]] || printf '%s\n' "$status_stderr" >&2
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
      repo_error="exit $status_code; stdout: ${repo_vibe_output:-empty}; stderr: ${status_stderr:-empty}"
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
