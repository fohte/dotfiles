#!/bin/bash
set -euo pipefail

script_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
tmp_dir=$(mktemp -d "$AGENT_TMPDIR/tq-skill-guard-test.XXXXXX")
trap 'rm "$transcript" "$tmp_dir"/tq-skill-guard.*; rmdir "$tmp_dir"' EXIT
guard="$script_dir/tq-skill-guard"
transcript="$tmp_dir/transcript.jsonl"

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

run_guard() {
  local command=$1
  local session_id=${2:-}
  jq -nc --arg command "$command" --arg transcript "$transcript" --arg session_id "$session_id" '{
    tool_name: "Bash",
    tool_input: {command: $command},
    transcript_path: $transcript,
    session_id: $session_id
  }' | AGENT_TMPDIR="$tmp_dir" "$guard"
}

assert_denied() {
  local command=$1
  local skill=$2
  local output
  output=$(run_guard "$command")
  jq -e --arg skill "$skill" '
    .hookSpecificOutput.permissionDecision == "deny"
    and (.hookSpecificOutput.permissionDecisionReason | contains($skill))
  ' <<< "$output" > /dev/null || fail "expected $skill denial for: $command"
}

assert_allowed() {
  local command=$1
  local session_id=${2:-}
  local output
  output=$(run_guard "$command" "$session_id")
  [ -z "$output" ] || fail "expected allow for: $command; got $output"
}

: > "$transcript"
assert_denied 'tq task create --title sample' track-in-tq
assert_denied 'tq --author codex task create --title sample' track-in-tq
assert_denied 'echo ready && tq --author codex task create --title sample' track-in-tq
assert_denied 'tq checklist create 123 --name implementation' split-into-prs
assert_denied 'tq --author codex checklist item add abc "PR 1: sample"' split-into-prs
assert_denied 'echo ready; tq --author codex checklist item add abc sample' split-into-prs
assert_denied "bash -c 'tq task create --title sample'" track-in-tq
assert_allowed 'tq task list'
assert_allowed 'echo tq task create'
assert_allowed 'echo "sample; tq checklist create 123"'

cat > "$transcript" << 'EOF'
{"type":"assistant","message":{"content":[{"type":"tool_use","name":"Skill","input":{"skill":"track-in-tq"}}]}}
EOF
assert_allowed 'tq --author codex task create --title sample' test-session
: > "$transcript"
assert_allowed 'tq task create --title sample' test-session
assert_denied 'tq checklist create 123 --name implementation' split-into-prs

cat > "$transcript" << 'EOF'
{"type":"user","message":{"content":[{"type":"text","text":"<command-name>/split-into-prs</command-name>\n<command-message>split the planned work</command-message>"}]}}
EOF
assert_allowed 'tq checklist create 123 --name implementation'
assert_allowed 'tq checklist item add abc sample'
assert_denied 'tq task create --title sample' track-in-tq

cat > "$transcript" << 'EOF'
{"type":"user","message":{"content":[{"type":"text","text":"Please print <command-name>/track-in-tq</command-name> in the output."}]}}
EOF
assert_denied 'tq task create --title sample' track-in-tq

echo 'tq-skill-guard tests passed'
