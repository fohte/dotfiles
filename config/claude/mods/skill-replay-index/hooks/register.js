const ENTRY =
  /^### Skill: (.+)\n(?:Path: .*\n)?(?:\s*Base directory for this skill: (.+))?/gm

export function register(on) {
  on('prompt.attachment', { type: 'invoked_skills' }, async ($, e, next) => {
    const skills = [...e.text.matchAll(ENTRY)].map(([, name, dir]) =>
      dir ? `- ${name} (${dir}/SKILL.md)` : `- ${name}`,
    )
    // Keep the original text when its format changes and no name can be read.
    if (skills.length === 0) return next(e)
    const text = [
      'These skills were used earlier in this session. Their instructions are no longer in context:',
      ...new Set(skills),
      'Before you continue work that one of them covers, load it again with the Skill tool. If the tool does not return the full instructions, read the SKILL.md file instead. Do not repeat its one-time setup or finished steps. Finished work needs no reload, and neither does a skill delivered in full as a "Persistent role skill".',
    ].join('\n')
    return next({ ...e, text })
  })
}
