local env(name) = std.extVar(name);
local obsidianVaultPath = env('OBSIDIAN_VAULT_PATH');

{
  env: {
    CLAUDE_CODE_DISABLE_FEEDBACK_SURVEY: '1',

    // `auto` permission mode otherwise injects an instruction to edit files
    // through Bash (sed / heredoc) instead of the Read / Edit / Write tools.
    CLAUDE_CODE_THRIFTY_SONIC: '0',

    // Subagents can spawn subagents of their own by default (up to three
    // layers below the main conversation), which sometimes runs away in an
    // unintended nested-spawn loop. Setting this to 1 withholds the Agent
    // tool from every subagent, so nesting is impossible.
    // https://code.claude.com/docs/en/sub-agents.md#let-subagents-spawn-their-own-subagents
    CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH: '1',

    // On a macOS memory-pressure notification, Claude Code kills every
    // background Bash task at once. That takes down long-lived servers
    // started from one -- notably `crit preview`, whose launching client
    // forwards the signal to the crit daemon it spawned, so the review URL
    // dies and has to be reopened. The flag has no per-task scope, so this
    // gives up the reap for every background task, not just those servers.
    CLAUDE_CODE_DISABLE_BG_SHELL_PRESSURE_REAP: '1',

    // Unattended sessions limit background commands to max(2 h, this value).
    // Keep this at the largest value Claude Code accepts (2^31 - 1 ms, a
    // setTimeout limit). Local interactive sessions have no time limit.
    BASH_MAX_TIMEOUT_MS: '2147483647',

    // Claude Code's repeating "still running" check-ins have no setting of
    // their own, so this undocumented variable zeroes the flag behind them.
    // agent.bg_task_reminder in armyknife sends the one-shot reminder instead.
    CLAUDE_INTERNAL_FC_OVERRIDES: std.manifestJsonMinified({ tengu_silent_heron: 0 }),
  },

  // Parallel work is driven by separate tmux panes/sessions, not the
  // in-app agent-team feature, so the agent view panel is redundant.
  disableAgentView: true,

  // Artifacts publish work product to claude.ai, which no local workflow here
  // depends on; crit preview covers viewing generated HTML locally.
  disableArtifact: true,

  // `off` removes the SendFeedback tool entirely, so no draft is ever queued.
  // `quiet` would still queue drafts and only hide the per-draft notice.
  feedbackDrafts: 'off',

  // Fan-out is driven by the Agent tool and separate sessions. Gates only the
  // Workflow tool, /workflows, and the ultracode keyword; SendMessage and the
  // Agent tool are unaffected.
  disableWorkflows: true,

  // Submits only the options already selected; the timer pauses while the
  // terminal window is focused.
  askUserQuestionTimeout: '5m',

  // Every key is opt-out: unset means the attribution is attached.
  // https://code.claude.com/docs/en/settings-reference.md#attribution
  attribution: {
    // `Co-Authored-By` trailer.
    commit: '',
    // Footer in pull request bodies.
    pr: '',
    // `Claude-Session` trailer, a claude.ai session link that would otherwise
    // land in the history of every public repository committed to from here.
    sessionUrl: false,
  },

  permissions: {
    allow: [
      'Bash(runok exec:*)',

      'Edit(//tmp/**)',
      'Edit(//var/folders/**/T/**)',
      'Edit(~/.cache/armyknife/**)',

    ] + (if obsidianVaultPath == '' then [] else [
      // Obsidian vault: both symlink (~/Dropbox) and resolved (~/Library/CloudStorage/Dropbox)
      // paths are required. Claude Code checks both depending on context.
      // Also, the path must be NFC-normalized (done in Makefile via iconv) because
      // macOS returns NFD paths but Claude Code normalizes file_path to NFC internally,
      // while permission patterns are NOT normalized, causing a mismatch.
      'Edit(' + obsidianVaultPath + '/**)',
      'Edit(' + std.strReplace(obsidianVaultPath, '~/Dropbox', '~/Library/CloudStorage/Dropbox') + '/**)',
    ]) + [

      'Read(//tmp/**)',
      'Read(//var/folders/**/T/**)',
      'Read(~/.cache/armyknife/**)',
      'Read(~/.cache/runok/presets/**)',
      'Read(~/.cargo/registry)',
      'Read(~/.claude/**)',
      'Read(~/.crit/**)',
      'Read(~/.go/pkg/mod/**)',
      'Read(~/.opensrc/**)',
      'Read(~/.config/**)',
      'Read(~/.local/share/mise/installs/**)',
      'Read(~/.local/share/nvim/lazy)',
      'Read(~/Dropbox)',
      'Read(~/Library/Application Support/CleanShot)',
      'Read(~/Library/Application Support/gogcli)',
      'Read(~/Library/Application Support/rtk/**)',
      'Read(~/Library/CloudStorage/Dropbox)',
      'Read(~/ghq/**)',

      'Skill',
      'WebFetch',
      'WebSearch',

      // Google Analytics MCP
      'mcp__google-analytics',

      // Google Search Console MCP
      // read-only
      'mcp__gsc__list_sites',
      'mcp__gsc__search_analytics',
      'mcp__gsc__enhanced_search_analytics',
      'mcp__gsc__detect_quick_wins',
      'mcp__gsc__list_sitemaps',
      'mcp__gsc__get_sitemap',
      'mcp__gsc__index_inspect',

      'mcp__context7',

      // Only the tools that read the graph or refresh the local SQLite index.
      // manage_adr and ingest_traces write into the repo tree, so they are left
      // out and fall through to a prompt.
      'mcp__codebase-memory__index_repository',
      'mcp__codebase-memory__index_status',
      'mcp__codebase-memory__check_index_coverage',
      'mcp__codebase-memory__list_projects',
      'mcp__codebase-memory__search_graph',
      'mcp__codebase-memory__search_code',
      'mcp__codebase-memory__trace_path',
      'mcp__codebase-memory__detect_changes',
      'mcp__codebase-memory__query_graph',
      'mcp__codebase-memory__get_graph_schema',
      'mcp__codebase-memory__get_code_snippet',
      'mcp__codebase-memory__get_architecture',
    ],
    deny: [
      'NotebookEdit',

      // Fable is priced far above the other tiers and gets prohibitively
      // expensive once fanned out across subagents, so block explicit
      // model:"fable" requests here. The implicit-inherit path (no model
      // specified anywhere) is handled by the agent-guard hook instead,
      // since permission rules never match an omitted parameter.
      'Agent(model:fable)',

      // Wipes the indexed project from the local SQLite cache. Reversible only
      // by re-indexing, but accidental drops cost minutes of rebuild time.
      'mcp__codebase-memory__delete_project',

      // Block cron scheduling. Claude sometimes defers the current task by
      // scheduling itself ("I'll check this again later") instead of doing it
      // now, or schedules a "follow-up check" a day out when the right answer
      // is to act immediately. ScheduleWakeup is left allowed despite the same
      // risk because runok denies long `sleep` and points to it as the way to
      // wait.
      'CronCreate',
      'CronDelete',
      'CronList',

      // Omits paused sessions, so a related target silently drops out of the
      // list and `a agent peer notify` gets aimed at whichever session_id
      // looks closest instead.
      // `a agent peer list` returns paused sessions too.
      'ListAgents',

      // Both are busy-wait polling, which is fragile and wastes time.
      // TaskOutput is additionally marked deprecated in its own tool
      // description in favor of waiting for <task-notification> and reading
      // the output file directly. The Agent tool's return value serves the
      // same purpose when waiting in the foreground.
      'Monitor',
      'TaskOutput',
    ],
    defaultMode: 'auto',
  },

  // `$defaults` keeps the built-in rules; omitting it replaces them.
  // https://code.claude.com/docs/en/auto-mode-config.md#override-the-block-and-allow-rules
  autoMode: {
    // soft_deny, not hard_deny: hard_deny ignores user intent and `allow`, so it blocks even posts the user asked for.
    soft_deny: [
      '$defaults',
      'Posting, editing, or deleting a comment, review, or review reply on a GitHub pull request, issue, or discussion ' +
      '(by any route: gh CLI, REST or GraphQL API, curl, a script, an MCP tool) needs an explicit request that names the action. ' +
      'Submitting a review counts even with no body attached, so `--approve` and `--request-changes` are included. ' +
      'Otherwise, report the intended content in the conversation and let the user post it.',
    ],
    allow: [
      '$defaults',
      'Posting a comment or review reply with an armyknife command (`a ...`) is allowed when the command posts only ' +
      'content the user approved in an editor, such as `a gh pr-review reply push` and `a gh issue-agent push`. ' +
      'This does not cover `--no-review` or any other flag that skips editor approval.',
    ],
  },

  hooks: {
    SessionStart: [
      {
        hooks: [
          { type: 'command', command: 'a agent hook event session-start', timeout: 90 },
          { type: 'command', command: '~/.claude/hooks/agent-tmpdir' },
          { type: 'command', command: '~/.claude/hooks/tq-session-start' },
          { type: 'command', command: 'gen-claude-template context' },
        ],
      },
      {
        // Link role overlay skills into both engines' flat skill roots.
        hooks: [
          { type: 'command', command: '~/.claude/hooks/link-overlay-skills' },
        ],
      },
    ],
    WorktreeCreate: [
      {
        hooks: [
          { type: 'command', command: '~/.claude/hooks/worktree-create' },
        ],
      },
    ],
    PreCompact: [
      {
        hooks: [
          { type: 'command', command: 'a agent hook event pre-compact', timeout: 60 },
        ],
      },
    ],
    PostModelSwitch: [
      {
        hooks: [
          { type: 'command', command: 'a agent hook event post-model-switch', timeout: 30 },
        ],
      },
    ],
    UserPromptSubmit: [
      {
        hooks: [
          { type: 'command', command: 'a agent hook event user-prompt-submit', timeout: 30 },
          { type: 'command', command: '~/.claude/hooks/malformed-id-guard', timeout: 10 },
        ],
      },
    ],
    PreToolUse: [
      {
        // Keep exactly one PreToolUse entry. Claude Code #15897 silently
        // drops `updatedInput` when multiple entries match the same tool;
        // add new per-tool guards inside pre-tool-use-proxy.bash instead.
        hooks: [
          { type: 'command', command: '~/.claude/hooks/pre-tool-use-proxy.bash' },
        ],
      },
    ],
    PostToolUse: [
      {
        hooks: [
          { type: 'command', command: 'a agent hook event post-tool-use', timeout: 60 },
        ],
      },
      {
        matcher: 'Bash',
        hooks: [
          {
            type: 'command',
            command: 'a agent bg reminder-hook',
            asyncRewake: true,
            // Keep this above agent.bg_task_reminder.timeout in
            // config/armyknife/config.yaml, or Claude Code kills the hook
            // before it can send the reminder.
            timeout: 660,
          },
        ],
      },
    ],
    Notification: [
      {
        hooks: [
          { type: 'command', command: 'a agent hook event notification', timeout: 60 },
        ],
      },
    ],
    PermissionRequest: [
      {
        hooks: [
          { type: 'command', command: 'a agent hook event permission-request', timeout: 600 },
        ],
      },
    ],
    PermissionDenied: [
      {
        hooks: [
          { type: 'command', command: 'a agent hook event permission-denied', timeout: 60 },
        ],
      },
    ],
    Stop: [
      {
        hooks: [
          { type: 'command', command: 'a agent hook event stop', timeout: 60 },
          // config/bin/tq fetches a Cloudflare Access token via 1Password
          // before ever reaching the CLI's own never-fail guarantee
          // (cli/src/commands/hook.ts), so a locked vault or offline network
          // makes the wrapper itself exit non-zero under `set -e`. `|| true`
          // keeps that failure from surfacing on every session.
          { type: 'command', command: 'tq hook Stop || true' },
          { type: 'command', command: '~/.claude/hooks/malformed-id-guard', timeout: 10 },
        ],
      },
    ],
    StopFailure: [
      {
        hooks: [
          { type: 'command', command: 'a agent hook event stop-failure', timeout: 60 },
        ],
      },
    ],
    Interrupt: [
      {
        hooks: [
          { type: 'command', command: 'a agent hook event interrupt', timeout: 60 },
        ],
      },
    ],
    SessionEnd: [
      {
        hooks: [
          { type: 'command', command: 'a agent hook event session-end' },
          // See the `|| true` note on the Stop entry above.
          { type: 'command', command: 'tq hook SessionEnd || true' },
        ],
      },
    ],
  },
  statusLine: {
    type: 'command',
    command: '~/.claude/statusline.ts',
  },
  enabledPlugins: {
    'crit@crit': true,
    'frontend-design@claude-plugins-official': true,
    'gopls-lsp@claude-plugins-official': true,
    'ponytail@ponytail': true,
    'runok@runok-claude-code-plugin': true,
    'rust-analyzer-lsp@claude-plugins-official': true,
    'skill-creator@claude-plugins-official': true,
  },
  pluginConfigs: {
    // The ledger keeps writing per-turn CSVs even when the band is hidden.
    'ponytail@ponytail': { options: { ledger: false } },
  },
  extraKnownMarketplaces: {
    crit: {
      source: {
        repo: 'tomasz-tomczyk/crit',
        source: 'github',
      },
      autoUpdate: true,
    },
    ponytail: {
      source: {
        repo: 'DietrichGebert/ponytail',
        source: 'github',
      },
      autoUpdate: true,
    },
    'runok-claude-code-plugin': {
      source: {
        repo: 'fohte/runok-claude-code-plugin',
        source: 'github',
      },
      autoUpdate: true,
    },
  },
  alwaysThinkingEnabled: true,
  showThinkingSummaries: true,
  tui: 'fullscreen',
  promptSuggestionEnabled: false,
  agentPushNotifEnabled: false,
  preferredNotifChannel: 'notifications_disabled',
  editorMode: 'vim',

  // use skills and CLAUDE.md instead of memory
  autoMemoryEnabled: false,
  autoDreamEnabled: false,

  // Output quality degrades as context fills, long before the model's limit
  // (~967K for Sonnet 5), so compact earlier than the tuned window.
  autoCompactWindow: 300000,

  model: 'opus[1m]',
  // Opus 5.5, Sonnet 5.5, Fable 5.2 and later ignore the top-level effortLevel.
  modelSettings: {
    opus: { effortLevel: 'high' },
    sonnet: { effortLevel: 'xhigh' },
    fable: { effortLevel: 'xhigh' },
  },
}
