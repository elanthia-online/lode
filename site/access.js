// Words for the status bar drawing, kept current as it is redrawn.
{
const panel = document.getElementById('panel')
const say = () => {
  const svg = panel.querySelector('svg'); if (!svg) return
  const rows = [...svg.querySelectorAll('g')].map(g => [...g.children].filter(e => e.tagName === 'text').map(t => t.textContent.trim()).filter(Boolean)).filter(t => t.length)
  const text = 'LODE status bars. ' + rows.map(t => t.join(': ')).join(', ')
  if (svg.getAttribute('aria-label') !== text) svg.setAttribute('aria-label', text)
}
const watch = new MutationObserver(say); watch.observe(panel, { childList: true }); say()
}
