---
name: github-issue
description: Use `a gh issue-agent` to view, create, and edit GitHub Issues. Use this skill when working with GitHub Issues - viewing issue content, creating new issues, editing issue body/title/labels, or adding/editing comments. IMPORTANT - This skill MUST be used instead of running `gh issue create`, `gh issue edit`, or `gh issue comment` directly. Any GitHub Issue operation (create, view, edit, comment) must go through this skill.
---

# GitHub Issue Management

Use `a gh issue-agent` to manage GitHub Issues as local files. This provides better diff visibility and safer editing compared to direct `gh issue` commands.

## When to Use

Use this skill when:

- Viewing GitHub Issue content (body, comments, metadata, timeline events)
- Creating new GitHub Issues
- Editing Issue body, title, or labels
- Adding or editing comments on Issues

## Images and Videos

`a gh issue-agent` has no attach option, but issues and comments can still include images and videos. Read `~/.agents/skills/github/references/attachments.md`: upload the file first, write the returned URL in the draft, then review and push as usual.

A denied `gh issue comment --attach` does not mean that images cannot be attached.

## Commands

### View (read-only)

```bash
a gh issue-agent view <issue-number> [-R <owner/repo>]
```

Use this when you only need to **read** the issue content. No local cache is created.

The view command displays:

- Issue body and metadata
- Comments
- Timeline events (label changes, assignments, cross-references from other issues/PRs)

**When to use `view` vs `pull`:**

- `view`: Just reading/viewing the issue (no editing needed)
- `pull`: When you plan to edit the issue body, metadata, or comments

### Pull (fetch issue locally)

```bash
a gh issue-agent pull <issue-number> [-R <owner/repo>]
```

This saves the issue to `~/.cache/gh-issue-agent/<owner>/<repo>/<issue-number>/`:

- `issue.md` - Issue body (editable)
- `metadata.json` - Title, labels, assignees, sub-issues, parent issue (editable)
- `comments/` - Comment files (only your own comments are editable)

Sub-issues are automatically fetched via the GitHub Sub-issues REST API during `pull`.

**Note**: Fails if local changes exist. Use `pull --force` to discard and re-fetch.

### Init (create boilerplate)

```bash
# Create new issue boilerplate
a gh issue-agent init issue [-R <owner/repo>]

# Use a specific issue template
a gh issue-agent init issue --template <template-name>

# List available issue templates
a gh issue-agent init issue --list-templates

# Skip templates and use default boilerplate
a gh issue-agent init issue --no-template

# Create new comment boilerplate for an existing issue
a gh issue-agent init comment <issue-number> [--name <name>] [-R <owner/repo>]
```

**Issue template behavior:**

- If the repository has issue templates in `.github/ISSUE_TEMPLATE/`, they are automatically fetched
- If only one template exists, it is auto-selected
- If multiple templates exist, you must choose with `--template <name>` or `--no-template`
- Use `--list-templates` to see available templates

The `init issue` command creates a boilerplate file at `~/.cache/gh-issue-agent/<owner>/<repo>/new/issue.md`:

```markdown
---
title: ''
labels: []
assignees: []
# parentIssue: owner/repo#1
# subIssues:
#   - owner/repo#2
---

Body
```

`parentIssue` / `subIssues` are commented out by default; uncomment and fill them to link the new issue on creation. See "Sub-issues and Parent Issue" below for details.

### Review (approve before push)

```bash
a gh issue-agent review <file-path>
```

Opens a file in an editor (via tmux) for user review. The user must set `submit: true` in the frontmatter to approve. For files without YAML frontmatter (e.g., comment files with HTML comment metadata), a temporary `submit: false` frontmatter is prepended and stripped after review.

Before every `review` run, rewrite Japanese text in the file with `/yomiyasu` (Codex: `$yomiyasu`), passing `<file-path>` as its input. The file lives outside git, so pass `--words ~/ghq/github.com/fohte/dotfiles/config/claude/yomiyasu-words` to yomiyasu's `run` and `lint` commands. yomiyasu saves its final draft under `$AGENT_TMPDIR` and leaves the input untouched, so apply the draft back to `<file-path>` with Edit, keeping the frontmatter and metadata comments. When re-running after exit code 1, rewrite only the text you added or changed and keep the user's wording as is.

Run this in the background:

- Claude Code: `run_in_background: true`. Wait for the `<task-notification>`; do not poll.
- Codex: `a agent bg run -- a gh issue-agent review <file-path>`, then end your turn without polling. You will be resumed with a `<background-task-complete>` message.

The command blocks until the user closes the editor. See [Review exit codes](#review-exit-codes) for how to interpret the result.

The `push` command verifies `.approve` files exist for all changed files and rejects the push if any file is unapproved.

#### Review exit codes

After the background `review` command completes, dispatch on the exit code. **Do NOT proceed to `push` until the command finishes.** Run `push` as a separate command after checking the exit code; chaining it with reading the `review` output pushes before you have read the result.

| Code | Meaning                                                                                    | Action                                                                                                                                                                                                                                                                                                                                                                         |
| ---- | ------------------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| 0    | Approved (user set `submit: true` and closed the editor)                                   | Proceed to `push`.                                                                                                                                                                                                                                                                                                                                                             |
| 1    | A watch-web action failed (stdout has `Watch-web ... failed`)                              | Do not push. Tell the user the failure reason and ask them to retry the action from the watch-web review screen.                                                                                                                                                                                                                                                               |
| 1    | Not approved (user closed without setting `submit: true`)                                  | FIRST read the review command's stdout — it contains the file as the user closed it, including any inline comments / edits the user wrote as feedback. Apply those edits and answer any inline questions directly. Only ask the user for clarification on points stdout does not address. Do NOT ask "what do you want changed?" without inspecting stdout first. Do not push. |
| 2    | Editor is already open for this file (lock exists)                                         | Tell the user to reload the file in their existing editor (e.g., `:e` in Neovim). Do NOT retry the command and do NOT ask the user to close the editor.                                                                                                                                                                                                                        |
| 3    | Terminal emulator failed to launch within 10s (likely macOS is asleep)                     | No lock file is left behind. Tell the user the terminal could not start and ask them to retry once it is available. Do NOT auto-retry — the same condition will fail again.                                                                                                                                                                                                    |
| 4    | Review pane disappeared before the user finished (e.g. its process was killed externally)  | The user has not reviewed anything. Re-run the same `review` command in background once; if it exits with 4 again, report to the user instead of retrying.                                                                                                                                                                                                                     |
| 5    | Nothing left to push (e.g. watch-web already posted the comment or updated the issue body) | Do not run `push`. Report completion using the result in stdout (e.g. the URL).                                                                                                                                                                                                                                                                                                |

### Diff (show changes)

```bash
a gh issue-agent diff <issue-number> [-R <owner/repo>]
```

Shows colored diff between local changes and remote state. Useful for reviewing changes before pushing.

### Push (apply changes to GitHub)

```bash
# Update existing issue
a gh issue-agent push <issue-number>

# Create new issue (pass path instead of number)
a gh issue-agent push <path-to-new-issue-dir>

# Preview changes without applying
a gh issue-agent push <issue-number> --dry-run

# Force overwrite if remote has changed since pull
a gh issue-agent push <issue-number> --force

# Edit other users' comments
a gh issue-agent push <issue-number> --edit-others

# Allow deleting comments from GitHub
a gh issue-agent push <issue-number> --allow-delete
```

## Sub-issues and Parent Issue

`a gh issue-agent` supports managing GitHub Sub-issues via the [Sub-issues API](https://docs.github.com/en/rest/issues/sub-issues). Sub-issues and parent issue relationships are expressed via frontmatter fields in `issue.md`.

### Frontmatter fields

The keys are camelCase (NOT snake_case):

- `subIssues`: array of issue references that are sub-issues of this issue
- `parentIssue`: the parent issue reference if this issue is a sub-issue

Reference format: `owner/repo#number` (e.g., `org/my-repo#42`). Unknown frontmatter keys (e.g., `parent_issue` / `sub_issues` in snake_case, or typos like `parentIssues`) are rejected with an error on parse, so a typo will not silently lose the link.

Frontmatter lives in `issue.md` (YAML), not in `metadata.json`. A `metadata.json` file may also exist but is not the source of truth for these fields.

Example `issue.md` frontmatter with a parent issue:

```yaml
---
title: Sub-task
labels: []
assignees: []
parentIssue: org/repo#5
---
```

### Linking on creation

Both `subIssues` and `parentIssue` are honored when `a gh issue-agent push <new-dir>` creates a new issue. Add them directly to the `init issue` frontmatter:

```yaml
---
title: Child Issue
labels: []
assignees: []
parentIssue: org/repo#1
subIssues:
    - org/repo#10
---
```

The issue is created first, then the Sub-issues API is called to apply the parent/child links in the same `push`. No separate "pull parent → add child → push" workaround is needed.

### How it works

- **pull**: Sub-issues are automatically fetched via REST API (`GET /repos/{owner}/{repo}/issues/{number}/sub_issues`). Parent issue is fetched via GraphQL (`parent` field).
- **push**: Diffs are computed between local and remote state for `subIssues` / `parentIssue`. Changes are applied via the Sub-issues API:
    - Adding a sub-issue: `POST /repos/{owner}/{repo}/issues/{parent_number}/sub_issues` with `{ "sub_issue_id": <id> }`
    - Removing a sub-issue: `DELETE /repos/{owner}/{repo}/issues/{parent_number}/sub_issue` with `{ "sub_issue_id": <id> }`
    - Changing parent issue: removes from old parent, adds to new parent (by manipulating the parent's sub-issue list)
- The API uses internal issue IDs (not issue numbers). `a gh issue-agent` resolves issue numbers to IDs automatically via `GET /repos/{owner}/{repo}/issues/{number}`.

### Verification

After pushing a parent/child link, verify it actually landed:

```bash
gh api "repos/<owner>/<repo>/issues/<parent-number>/sub_issues" --jq '.[] | {number, title, state}'
```

An empty result means the link was not created, even if `push` reported success.

## Absolute Rules

These rules MUST NEVER be violated, regardless of context or convenience.

1. NEVER call `a gh issue-agent push` without first running `a gh issue-agent review` on every changed file and having the user approve each one (by setting `submit: true` in the frontmatter). The `push` command verifies `.approve` files exist for all changed files and will reject the push if any file is unapproved. No exceptions - not even when "continuing from a previous session", "the content was already reviewed", or "the changes are minor". If `a gh issue-agent review` was not run in the current conversation turn, the content has NOT been reviewed.
2. NEVER put flow information (investigation results, root cause analysis, data tables, timeline of events, action items, options/choices) in the issue body. The issue body is for static content that does not change as work progresses (why the issue exists, what will be done, severity, risk). All flow information goes in comments. The body's headings and structure follow the repository's issue template, or the format of existing issues if there is no template; do not impose a fixed structure of your own.
3. NEVER push issue body changes and new comments in the same `push` command. Each must be reviewed (`a gh issue-agent review` with `submit: true`) and pushed separately. Edit the issue body first, get approval, push it, then create the comment, get approval, push it.
4. NEVER paraphrase, summarize, or edit external text provided by the user (e.g., support correspondence, Slack messages, email threads). Copy-paste the original text exactly as-is. The only acceptable changes are formatting adjustments for Markdown rendering (e.g., adding `>` for quotes). If the user provides text to include in a comment, use it verbatim.
5. NEVER duplicate content that already exists in the issue's other comments. Before writing a new comment, read all existing comments and exclude any information already present. For example, if a support inquiry was already posted in an earlier comment, only include subsequent replies in the new comment.
6. NEVER change the structure or formatting that the user has established. If the user edits a file via `a gh issue-agent review` and establishes a particular structure (e.g., separate `<details>` blocks for different parties, specific heading styles), preserve that exact structure in subsequent edits. Do not reorganize, merge, or rename sections.
7. NEVER use the Write tool on files managed by `a gh issue-agent`. Always use the Edit tool instead. `a gh issue-agent review` prepends a `submit: false` frontmatter to files that lack one (e.g., comment files). The Write tool overwrites the entire file, destroying this frontmatter. If the review editor is already open (exit code 2), the frontmatter is gone and cannot be re-added by running review again. Use Edit to modify only the content portion, preserving any frontmatter that `a gh issue-agent review` has added.
8. NEVER stop or kill a running `a gh issue-agent review` (or `a ai draft`) background process. These commands open an editor for the user to review and approve content. They are **supposed to block** until the user closes the editor. "Editor is already open" (exit code 2) means the user is still reviewing — wait patiently. Do NOT interpret a blocking editor process as a stuck/locked process that needs to be killed.

### Issue Body vs Comment Decision Guide

Before writing anything, classify each piece of information:

| Content type      | Where it belongs | Examples                                                                                                      |
| ----------------- | ---------------- | ------------------------------------------------------------------------------------------------------------- |
| Static/structural | Issue body       | Why this issue exists, what the goal is, severity/urgency                                                     |
| Flow/temporal     | Comment          | Investigation results, root cause findings, data analysis, proposed options, progress updates, decisions made |

The test: "Will this content change as work progresses?" If yes → comment. If no → issue body.

- Bad: Issue body contains `## 原因` or `## 調査結果` or `## 対応方針の選択肢`
- Good: Issue body contains only static content (why / what / severity), laid out per the repository's template or existing issues. Investigation results posted as a separate comment

## Workflow: First Analyze, Then Act

**CRITICAL**: When editing an existing issue, ALWAYS start with `view` to understand the current state before deciding what to do.

### Step 1: Analyze with `view`

```bash
a gh issue-agent view <issue-number> [-R <owner/repo>]
```

Read the output carefully and identify:

1. What content exists in the issue body?
2. What comments already exist and what do they contain?
3. Based on user's request, determine the action:
    - Add content to issue body → Edit existing issue workflow
    - Add content to an existing comment → Edit existing comment workflow
    - Add a completely new comment → Add new comment workflow

**DO NOT skip this step.** Without understanding the current state, you cannot make the correct decision.

### Step 2: Choose the correct workflow

Based on Step 1 analysis:

#### Workflow A: Viewing only (no edits)

If user only wants to read the issue, the `view` command output is sufficient. No further action needed.

#### Workflow B: Creating a new issue

**Phase 1: Gather information before writing**

Before writing anything, complete all necessary research. The goal is to write a high-quality draft on the first attempt, minimizing review rounds.

1. Extract from the user's description:
    - The priority/emphasis the user places on each topic (reflect this in section ordering)
    - Issue numbers or URLs the user explicitly mentions as related
    - Facts the user states without linking to specific issues (do not invent links for these)
2. Research external services/tools mentioned in the issue:
    - If the issue references features of an external service (e.g., a SaaS plan's capabilities), fetch the official documentation BEFORE writing the draft
    - Include specific feature names, API endpoints, or capability descriptions from the docs
3. Verify related issues:
    - For issues the user explicitly mentioned: confirm they exist with `gh issue view`
    - Do NOT proactively search for and add issue links the user did not mention. If you believe an issue is relevant, ask the user first rather than including it in the draft
    - If you do add an issue link, you MUST read the issue body (via `view`) to confirm it is actually relevant. Never link based on title alone
4. Check repository conventions: use `view` on a similar existing issue to match formatting

**Phase 2: Create and review**

1. Check available templates: `a gh issue-agent init issue --list-templates [-R <owner/repo>]`
2. Generate boilerplate with appropriate template:
    - If templates exist, use: `a gh issue-agent init issue --template <template-name>`
    - If no templates or user prefers blank: `a gh issue-agent init issue --no-template`
    - **IMPORTANT**: Never assume `--no-template` without checking templates first
3. Edit the file at `~/.cache/gh-issue-agent/<owner>/<repo>/new/issue.md`
4. Rewrite Japanese text with `/yomiyasu` per [Review](#review-approve-before-push), then run `a gh issue-agent review <file-path>` in the background (see [Review](#review-approve-before-push) for how each agent waits for it) to open in terminal + Neovim for user review. This command blocks until the user closes the editor, so it will complete when the user finishes reviewing.
5. **STOP and wait for the background command to complete**, then dispatch on the exit code per [Review exit codes](#review-exit-codes).
6. Create the issue: `a gh issue-agent push ~/.cache/gh-issue-agent/<owner>/<repo>/new` (the push command verifies `.approve` files exist for all changed files)
    - On success, the directory is renamed to `<issue-number>/`

#### Workflow C: Editing issue body/metadata

1. Pull the issue: `a gh issue-agent pull <issue-number>`
2. Edit `issue.md` or `metadata.json` in `~/.cache/gh-issue-agent/<owner>/<repo>/<issue-number>/`
3. Rewrite Japanese text with `/yomiyasu` per [Review](#review-approve-before-push), then run `a gh issue-agent review <file-path>` in the background (see [Review](#review-approve-before-push) for how each agent waits for it) to open the edited file in terminal + Neovim for user review. This command blocks until the user closes the editor.
4. **STOP and wait for the background command to complete**, then dispatch on the exit code per [Review exit codes](#review-exit-codes).
5. Apply changes: `a gh issue-agent push <issue-number>` (the push command verifies `.approve` files exist for all changed files)

#### Workflow D: Editing an EXISTING comment

Use this when the content should be added to or modified in an existing comment, including correcting a comment whose claims turned out to be wrong.

1. Pull the issue: `a gh issue-agent pull <issue-number>`
2. List comments: `ls ~/.cache/gh-issue-agent/<owner>/<repo>/<issue-number>/comments/`
3. Read the target comment file (identified from Step 1 analysis)
4. Edit the comment file directly
5. Rewrite Japanese text with `/yomiyasu` per [Review](#review-approve-before-push), then run `a gh issue-agent review <file-path>` in the background (see [Review](#review-approve-before-push) for how each agent waits for it) for user review. This command blocks until the user closes the editor.
6. **STOP and wait for the background command to complete**, then dispatch on the exit code per [Review exit codes](#review-exit-codes).
7. Push changes: `a gh issue-agent push <issue-number>` (the push command verifies `.approve` files exist)

**Comment file format:**

- Named like `001_comment_<id>.md`, `002_comment_<id>.md`, etc.
- Metadata headers show author, creation date
- Only your own comments can be edited by default

#### Workflow E: Adding a NEW comment

Use this ONLY when a completely new, separate comment is needed. Do NOT use this when content should be added to an existing comment.

1. Pull the issue first (if not already): `a gh issue-agent pull <issue-number>`
2. Generate comment boilerplate: `a gh issue-agent init comment <issue-number>`
3. Edit the generated file in `~/.cache/gh-issue-agent/<owner>/<repo>/<issue-number>/comments/`
4. Rewrite Japanese text with `/yomiyasu` per [Review](#review-approve-before-push), then run `a gh issue-agent review <file-path>` in the background (see [Review](#review-approve-before-push) for how each agent waits for it) for user review. This command blocks until the user closes the editor.
5. **STOP and wait for the background command to complete**, then dispatch on the exit code per [Review exit codes](#review-exit-codes).
6. Push changes: `a gh issue-agent push <issue-number>` (the push command verifies `.approve` files exist)

## Editing Comments

- Only your own comments can be edited by default
- To edit other users' comments, use `--edit-others` flag
- Comment files have metadata in HTML comments at the top (author, id, etc.)

## Safety Features

- `pull` fails if local changes exist (use `--force` to discard)
- `push` uses field-level conflict detection: only fails if locally modified fields were also modified remotely
    - e.g., adding a label remotely does NOT block body edits
    - When a conflict occurs, `pull --force` to re-fetch the latest state, re-apply edits, and push again. NEVER use `push --force`
- **NEVER use `push --force`**. `push --force` blindly overwrites remote changes without merging. If `push` fails due to a conflict, always resolve by `pull --force` → re-edit → push
- `push` fails when editing other users' comments (use `--edit-others` to allow)
- `push` fails when deleting comments (use `--allow-delete` to allow)
- Before using `--force` on `pull`, use `diff` or `push --dry-run` to verify what local changes will be lost
- Always run `a gh issue-agent review <file-path>` in the background (see [Review](#review-approve-before-push) for how each agent waits for it) to let user review edited content before pushing. The user approves by setting `submit: true` in the frontmatter within Neovim. The `push` command verifies `.approve` files exist for all changed files and rejects the push if any file is unapproved.
- **CRITICAL: After running `a gh issue-agent review` in the background, wait for it to complete** (per [Review](#review-approve-before-push)), then dispatch on the exit code per [Review exit codes](#review-exit-codes).

## Writing Style

**まず ~/.agents/skills/github-issue/writing-guide.md を読み込むこと。** Issue 本文とコメントの書き方ルールが定義されている。

日本語の本文・コメントは、[Review](#review-approve-before-push) の手順どおり `review` に出す前に毎回 `/yomiyasu` で書き直す。規範を意識して書くだけでは skill の実行が漏れ、AI っぽい表現が残ったままユーザーに届く。

## Notes

- For other repos, use `-R owner/repo` option
