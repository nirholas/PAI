// Sidebar search for the docs app. Fetches /search-index.json on first focus
// and ranks entries by where the query matches (title, section, excerpt).

interface DocIndexEntry {
  id: string
  title: string
  section: string
  excerpt: string
}

export function initDocsSearch(): void {
  const input = document.getElementById(
    'docs-search',
  ) as HTMLInputElement | null
  const results = document.getElementById('docs-results') as HTMLElement | null
  if (!input || !results) return

  let index: DocIndexEntry[] = []

  async function loadIndex() {
    if (index.length) return
    try {
      const res = await fetch('/search-index.json')
      index = await res.json()
    } catch {}
  }

  function search(q: string) {
    const lq = q.toLowerCase().trim()
    if (!lq) return []
    return index
      .map((d) => ({
        ...d,
        score:
          (d.title.toLowerCase().includes(lq) ? 4 : 0) +
          (d.section.toLowerCase().includes(lq) ? 2 : 0) +
          (d.excerpt.toLowerCase().includes(lq) ? 1 : 0),
      }))
      .filter((d) => d.score > 0)
      .sort((a, b) => b.score - a.score)
      .slice(0, 7)
  }

  input.addEventListener('focus', loadIndex)
  input.addEventListener('input', async () => {
    await loadIndex()
    const q = input.value
    if (!q.trim()) {
      results.hidden = true
      return
    }
    const hits = search(q)
    if (!hits.length) {
      results.innerHTML = '<p class="sb-no-results">No results</p>'
    } else {
      results.innerHTML = hits
        .map(
          (h) =>
            `<a href="/apps/docs/${h.id}" class="sb-result">` +
            `<span class="sb-result-title">${h.title}</span> ` +
            `<span class="sb-result-section">${h.section}</span></a>`,
        )
        .join('')
    }
    results.hidden = false
  })

  document.addEventListener('click', (e) => {
    if (
      !input.contains(e.target as Node) &&
      !results.contains(e.target as Node)
    ) {
      results.hidden = true
    }
  })
}
