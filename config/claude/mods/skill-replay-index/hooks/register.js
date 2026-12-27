export function register(on) {
  on('prompt.attachment', { type: 'invoked_skills' }, async ($, e, next) => {
    const names = [...e.text.matchAll(/^### Skill: (.+)$/gm)].map((m) => m[1])
    // Keep the original text when its format changes and no name can be read.
    if (names.length === 0) return next(e)
    const text = [
      'These skills were used earlier in this session. Their instructions are no longer in context:',
      ...new Set(names.map((name) => `- ${name}`)),
      'Before you continue work that one of them covers, load it again with the Skill tool. Do not repeat its one-time setup. Finished work needs no reload, and neither does a skill delivered in full as a "Persistent role skill".',
    ].join('\n')
    return next({ ...e, text })
  })
}
