import { getCollection } from 'astro:content'

// llms-full.txt: the facts about PAI that an answer engine needs, inlined as
// plain text. Built from the same content collections the site renders, so it
// cannot drift from the pages. Served as text/plain.
const DOC_IDS = [
  'overview',
  'getting-started',
  'troubleshooting',
  'security-policy',
]

export async function GET() {
  const faq = (await getCollection('faq')).sort(
    (a, b) => a.data.order - b.data.order,
  )
  const docs = await getCollection('docs')

  const sections: string[] = [
    '# PAI',
    '',
    '> PAI is a bootable Debian 12 live USB operating system that runs Ollama and Open WebUI locally, so you can chat with open-source AI models privately and offline. It boots into a Sway desktop on x86_64 PCs (and ARM64 machines with the separate ARM64 image), blocks inbound connections, randomizes the MAC address, offers opt-in Tor routing, and by default keeps nothing on the host machine after shutdown.',
    '',
    'Website: https://pai.direct',
    'Documentation: https://docs.pai.direct',
    'Repository: https://github.com/nirholas/PAI',
    'License: all rights reserved (https://github.com/nirholas/PAI/blob/main/LICENSE)',
    'Short index: https://pai.direct/llms.txt',
    '',
    '## Frequently asked questions',
    '',
  ]

  for (const entry of faq) {
    sections.push(
      `### ${entry.data.question}`,
      '',
      (entry.body ?? '').trim(),
      '',
    )
  }

  for (const id of DOC_IDS) {
    const entry = docs.find((d) => d.id === id)
    if (!entry) continue
    sections.push(`## ${entry.data.title}`, '', (entry.body ?? '').trim(), '')
  }

  return new Response(sections.join('\n'), {
    headers: { 'Content-Type': 'text/plain; charset=utf-8' },
  })
}
