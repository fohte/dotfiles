import type { EngineInterface, Register, SessionAppendInput } from 'claude-code'

// All texts of a row go through one scanner run, so that the same value gets the
// same number in every block.
const SEPARATOR = '\n\u001emask-secrets\u001e\n'
const PLACEHOLDER = /\[MASKED_SECRET_\d+\]/

type Content = SessionAppendInput['message']['content']
type Block = { type: string; text?: string; content?: unknown }

const mapTexts = (content: unknown, f: (text: string) => string): Content =>
  (content as readonly Block[]).map((b) => {
    if (b.type === 'text') return { ...b, text: f(b.text ?? '') }
    if (b.type !== 'tool_result') return b
    if (typeof b.content === 'string') return { ...b, content: f(b.content) }
    return Array.isArray(b.content)
      ? { ...b, content: mapTexts(b.content, f) }
      : b
  }) as Content

const mask = async ($: EngineInterface, content: Content): Promise<Content> => {
  const texts: string[] = []
  mapTexts(content, (t) => (texts.push(t), t))
  const input = texts.join(SEPARATOR)
  if (input.trim() === '') return content
  const p = await $.process.run(
    [
      'mise',
      'x',
      'github:betterleaks/betterleaks@2.0.3',
      '--',
      'betterleaks',
      'redact',
      '--whole',
      '--config',
      `${$.plugin.root}/betterleaks.toml`,
      '--replacement',
      '[MASKED_SECRET_{n}]',
    ],
    // Keeps the mise config of the project being worked on out of the scan.
    { stdin: input, cwd: '/' },
  )
  const masked = p.stdout.split(SEPARATOR)
  if (p.exitCode !== 0 || p.isStdoutTruncated || masked.length !== texts.length)
    throw new Error(`betterleaks exited with ${p.exitCode}`)
  return p.stdout === input ? content : mapTexts(content, () => masked.shift()!)
}

const scrub = async (
  $: EngineInterface,
  e: SessionAppendInput,
): Promise<SessionAppendInput> => ({
  ...e,
  message: { ...e.message, content: await mask($, e.message.content) },
})

const withhold = (e: SessionAppendInput, kind: string): SessionAppendInput => ({
  ...e,
  message: {
    ...e.message,
    content: mapTexts(
      e.message.content,
      () => `Withheld: the secret scan failed (${kind}).`,
    ),
  },
})

export const register: Register = (on) => {
  on(
    'session.append',
    { door: ['tool-result', 'tool-message', 'command', 'delivery', 'note'] },
    async ($, e, next) => next(await scrub($, e)),
  ).catch(($, e, next) =>
    // Once `next` was called, calling it again only replays its result.
    next.called ? next(e) : next(withhold(e, next.error.kind)),
  )

  // Kept apart from the doors above: under managed settings, a user mod's hook
  // on these two doors does not run.
  on(
    'session.append',
    { door: ['attachment', 'hook-context'] },
    async ($, e, next) => next(await scrub($, e)),
  ).catch(($, e, next) =>
    next.called ? next(e) : next(withhold(e, next.error.kind)),
  )

  // Messages that reach an idle session come in by `prompt`, as does the user's
  // own input, which is kept as written. `claude -p` input arrives as
  // `unclassified`, not `sdk`, so it is scanned.
  on('session.append', { door: 'prompt' }, async ($, e, next) =>
    ['composer', 'bridge', 'sdk'].includes(e.origin.kind)
      ? next(e)
      : next(await scrub($, e)),
  ).catch(($, e, next) =>
    next.called ? next(e) : next(withhold(e, next.error.kind)),
  )

  // A masked file written back would replace the real values with placeholders.
  on('tool.call', { tool: ['Write', 'Edit'] }, async ($, e, next) =>
    PLACEHOLDER.test(JSON.stringify(e))
      ? {
          deny: 'The text holds a [MASKED_SECRET_n] placeholder. Writing it would replace the real value in the file.',
        }
      : next(e),
  )
}
