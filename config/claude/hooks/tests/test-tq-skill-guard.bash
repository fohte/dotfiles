#!/bin/bash
set -euo pipefail

script_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
tmp_root=${AGENT_TMPDIR:-${TMPDIR:-/tmp}}
tmp_dir=$(mktemp -d "$tmp_root/tq-skill-guard-test.XXXXXX")
trap 'rm -r "$tmp_dir"' EXIT
guard="$script_dir/tq-skill-guard"
transcript="$tmp_dir/transcript.jsonl"

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

run_guard() {
  local command=$1
  local agent_id=${2:-}
  jq -nc --arg command "$command" --arg transcript "$transcript" --arg agent_id "$agent_id" '{
    tool_name: "Bash",
    tool_input: {command: $command},
    transcript_path: $transcript,
    agent_id: $agent_id
  }' | env -u AGENT_TMPDIR "$guard"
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

assert_denied_both() {
  local command=$1
  local output
  output=$(run_guard "$command")
  jq -e '
    .hookSpecificOutput.permissionDecision == "deny"
    and (.hookSpecificOutput.permissionDecisionReason | contains("track-in-tq") and contains("split-into-prs"))
  ' <<< "$output" > /dev/null || fail "expected both skill names in denial for: $command"
}

assert_allowed() {
  local command=$1
  local agent_id=${2:-}
  local output
  output=$(run_guard "$command" "$agent_id")
  [ -z "$output" ] || fail "expected allow for: $command; got $output"
}

: > "$transcript"
assert_denied 'tq task create --title sample' track-in-tq
assert_denied "T=t; Q=q; \"\$T\$Q\" task create --title sample" track-in-tq
assert_denied "t''q task create --title sample" track-in-tq
assert_denied 't\q task create --title sample' track-in-tq
assert_denied 'tq --author codex task create --title sample' track-in-tq
assert_denied 'echo ready && tq --author codex task create --title sample' track-in-tq
assert_denied $'echo ready\ntq\n--author codex\ntask\ncreate --title sample' track-in-tq
assert_denied 'function create_task() { tq task create --title sample; }; create_task' track-in-tq
assert_denied "T=\"tq --author X\"; cl=\$(\$T checklist create 123 --name sample)" split-into-prs
assert_denied 'FOO=1 tq task create --title sample' track-in-tq
assert_denied 'env tq task create --title sample' track-in-tq
assert_denied 'command tq task create --title sample' track-in-tq
assert_denied 'timeout 10 tq task create --title sample' track-in-tq
assert_denied "echo \`tq task create --title sample\`" track-in-tq
assert_denied 'eval "tq task create --title sample"' track-in-tq
assert_denied "cat <<'EOF'
it's a fixture
tq task create --title sample
EOF" track-in-tq
assert_denied 'tq checklist create 123 --name implementation' split-into-prs
assert_denied_both 'tq task create --title sample && tq checklist item add abc sample'
assert_denied 'tq --author codex checklist item add abc "PR 1: sample"' split-into-prs
assert_denied 'echo ready; tq --author codex checklist item add abc sample' split-into-prs
assert_denied 'tq --api-url https://example.invalid --web-url https://example.invalid -H name:value task create --title sample' track-in-tq
assert_denied 'tq -a codex task create --title sample' track-in-tq
assert_denied 'tq task create --title "--help"' track-in-tq
assert_denied 'tq task create # --help' track-in-tq
assert_denied "tq task create --title \"\$(tq task create --title nested)\" --help" track-in-tq
assert_denied "bash -c 'T=\"tq --author X\"; cl=\$(\$T checklist create 123 --name sample)'" split-into-prs
assert_denied "bash -c 'tq task create --title sample'" track-in-tq
assert_denied "rg 'tq task create' ." track-in-tq
assert_denied 'echo tq task create' track-in-tq
assert_denied 'echo "tq task create --help"' track-in-tq
assert_allowed 'echo task create'
assert_allowed "rg 'task create' ."
assert_allowed 'tq task create --help'
assert_allowed 'tq checklist item add --help'
assert_allowed 'tq --author codex checklist create 123 --help'
assert_allowed 'tq -h checklist create'
assert_allowed 'tq --help task create'

cat > "$transcript" << 'EOF'
{"type":"assistant","message":{"content":[{"type":"tool_use","name":"Skill","input":{"skill":"track-in-tq"}}]}}
EOF
assert_allowed 'tq --author codex task create --title sample'
: > "$transcript"
assert_denied 'tq task create --title sample && tq checklist item add abc sample' split-into-prs
: > "$transcript"
assert_denied 'tq task create --title sample' track-in-tq
assert_denied 'tq checklist create 123 --name implementation' split-into-prs

if malformed_output=$(printf '{not-json' | env -u AGENT_TMPDIR "$guard"); then
  jq -e '.hookSpecificOutput.permissionDecision == "deny"' <<< "$malformed_output" > /dev/null || fail 'expected malformed input to fail closed'
else
  fail 'expected malformed input to return a denial decision'
fi

cat > "$transcript" << 'EOF'
{"type":"user","message":{"role":"user","content":"<command-message>track-in-tq</command-message>\n<command-name>/track-in-tq</command-name>"}}
EOF
assert_allowed 'tq task create --title sample'
assert_denied 'tq checklist create 123 --name implementation' split-into-prs

cat > "$transcript" << 'EOF'
{"type":"user","message":{"role":"user","content":"<command-message>split-into-prs</command-message>\n<command-name>/split-into-prs</command-name>"}}
EOF
assert_allowed 'tq checklist create 123 --name implementation'
assert_allowed 'tq checklist item add abc sample'
assert_denied 'tq task create --title sample' track-in-tq

cat > "$transcript" << 'EOF'
{"type":"assistant","message":{"content":[{"type":"tool_use","name":"Skill","input":{"skill":"track-in-tq"}}]}}
{"type":"assistant","message":{"content":[{"type":"tool_use","name":"Skill","input":{"skill":"split-into-prs"}}]}}
EOF
assert_allowed 'tq task create --title sample && tq checklist item add abc sample'

cat > "$transcript" << 'EOF'
{"type":"assistant","message":{"content":[{"type":"tool_use","name":"Skill","input":{"skill":"track-in-tq"}}]}}
{"type":"assistant","message":{"content":
EOF
assert_allowed 'tq task create --title sample'

cat > "$transcript" << 'EOF'
{"type":"assistant","message":{"content":
{"type":"assistant","message":{"content":[{"type":"tool_use","name":"Skill","input":{"skill":"track-in-tq"}}]}}
EOF
assert_allowed 'tq task create --title sample'

cat > "$transcript" << 'EOF'
{"type":"assistant","message":{"content":
EOF
assert_denied 'tq task create --title sample' track-in-tq

cat > "$transcript" << 'EOF'
{"type":"user","message":{"role":"user","content":"Please print <command-message>track-in-tq</command-message>\n<command-name>/track-in-tq</command-name> in the output."}}
EOF
assert_denied 'tq task create --title sample' track-in-tq

mkdir -p "$tmp_dir/transcript/subagents"
cat > "$tmp_dir/transcript/subagents/agent-worker-1.jsonl" << 'EOF'
{"type":"assistant","message":{"content":[{"type":"tool_use","name":"Skill","input":{"skill":"track-in-tq"}}]}}
EOF
assert_allowed 'tq task create --title sample' worker-1

echo 'tq-skill-guard tests passed'
