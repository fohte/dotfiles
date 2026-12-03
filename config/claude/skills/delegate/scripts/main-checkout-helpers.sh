main_checkout_peer_root() {
  local peer_root
  peer_root=$(git -C "$1" rev-parse --show-toplevel 2> /dev/null) || return 2
  peer_root=$(cd "$peer_root" && pwd -P) || return 2
  [[ $peer_root == "$target_repo" ]]
}

has_registered_main_session() {
  local peers_json="$1" label="$2" baseline_session_ids="$3" peer_cwd
  while IFS= read -r peer_cwd; do
    [[ -n $peer_cwd ]] || continue
    if main_checkout_peer_root "$peer_cwd"; then
      return 0
    fi
  done < <(jq -r --arg label "$label" --argjson baseline "$baseline_session_ids" '
    .[] | select(.session_id | type == "string") as $peer |
    select(
      $peer.work_type == "development" and
      $peer.label == $label and
      (($baseline | index($peer.session_id)) == null)
    ) |
    $peer.cwd // empty
  ' <<< "$peers_json")
  return 1
}

peer_list_with_timeout() {
  local timeout_seconds="$1"
  ~/.claude/hooks/run-with-timeout "$timeout_seconds" a agent peer list 9>&-
}

write_pending_reservation() {
  local label="$1" baseline_session_ids="$2" ttl_seconds="$3" now expires_at pending_temp
  if ! now=$(date +%s); then
    return 1
  fi
  expires_at=$((now + ttl_seconds))
  pending_temp="$pending_file.$$"
  if ! jq -cn --arg label "$label" --argjson baseline "$baseline_session_ids" --argjson expires_at "$expires_at" \
    '{label:$label,baseline_session_ids:$baseline,expires_at:$expires_at}' > "$pending_temp" || ! mv "$pending_temp" "$pending_file"; then
    rm "$pending_temp" 2> /dev/null || true
    return 1
  fi
}
