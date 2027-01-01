// The maps in full: each opens over the page, with an address of its own (maps.html#its-name).
{
const $ = id => document.getElementById(id), view = $('view'), pane = $('pane')
let img, W, H, scale, from, pushed
const fitted = () => Math.min(pane.clientWidth / W, pane.clientHeight / H, 1)
const least = () => Math.min(fitted(), .1)
// Zoom to s, keeping the map's point under (x, y) of the pane where it is.
const zoom = (s, x = pane.clientWidth / 2, y = pane.clientHeight / 2) => {
  s = Math.min(3, Math.max(least(), s))
  const a = img.getBoundingClientRect(), p = pane.getBoundingClientRect(), mx = (p.left + x - a.left) / scale, my = (p.top + y - a.top) / scale
  scale = s; img.style.width = W * s + 'px'; img.style.height = H * s + 'px'; $('pct').textContent = Math.round(s * 100) + '%'
  const b = img.getBoundingClientRect(); pane.scrollLeft += b.left + mx * s - p.left - x; pane.scrollTop += b.top + my * s - p.top - y
}
const open = a => {
  from = a; W = +a.dataset.w; H = +a.dataset.h
  const of = a.closest('section').dataset.of, own = a.querySelector('.name').textContent, name = of && !a.closest('.wide') && !own.includes(of) ? own + ', ' + of : own
  $('vname').textContent = name; $('file').href = a.href; document.title = name + ': LODE maps for GemStone IV'
  img = new Image(W, H); img.alt = 'Map of ' + name; img.draggable = false
  img.onerror = () => { pane.innerHTML = '<p id="said">This map could not be loaded. Close it and try again.</p>' }
  img.src = a.href; pane.replaceChildren(img)
  if (!view.open) view.showModal()
  scale = 1; zoom(Math.max(fitted(), Math.min(1, pane.clientWidth / W)))
  pane.scrollTop = 0; pane.focus()
}
const title = document.title
const look = () => {
  const a = document.getElementById(decodeURIComponent(location.hash.slice(1)))
  if (a && a.matches('a.map')) open(a); else if (view.open) view.close()
}
document.addEventListener('click', e => {
  const a = e.target.closest('a.map'); if (!a || e.ctrlKey || e.metaKey || e.shiftKey || e.button) return
  e.preventDefault(); pushed = true; history.pushState(null, '', '#' + a.id); look()
})
addEventListener('popstate', () => { pushed = false; look() }); addEventListener('hashchange', look)
$('shut').onclick = () => view.close()
view.addEventListener('close', () => {
  document.title = title; pane.replaceChildren()
  const a = document.getElementById(decodeURIComponent(location.hash.slice(1)))
  if (a && a.matches('a.map')) { if (pushed) { pushed = false; history.back() } else history.replaceState(null, '', location.pathname + location.search) }
  if (from) from.focus({ preventScroll: pushed }); from = null
})
$('in').onclick = () => zoom(scale * 1.3); $('out').onclick = () => zoom(scale / 1.3); $('fit').onclick = () => zoom(fitted())
pane.addEventListener('wheel', e => { e.preventDefault(); const p = pane.getBoundingClientRect(); zoom(scale * Math.exp(-Math.max(-120, Math.min(120, e.deltaMode ? e.deltaY * 30 : e.deltaY)) / 500), e.clientX - p.left, e.clientY - p.top) }, { passive: false })
view.addEventListener('keydown', e => {
  if (e.ctrlKey || e.metaKey || e.altKey) return
  if (e.key === '+' || e.key === '=') zoom(scale * 1.3); else if (e.key === '-') zoom(scale / 1.3); else if (e.key === '0') zoom(fitted()); else return
  e.preventDefault()
})
// Drag with the mouse; a finger scrolls by itself, and two zoom.
let held, apart
pane.addEventListener('pointerdown', e => {
  if (e.pointerType !== 'mouse' || e.button) return
  held = [e.clientX + pane.scrollLeft, e.clientY + pane.scrollTop]; pane.setPointerCapture(e.pointerId); pane.classList.add('held')
})
pane.addEventListener('pointermove', e => { if (held) { pane.scrollLeft = held[0] - e.clientX; pane.scrollTop = held[1] - e.clientY } })
for (const t of ['pointerup', 'pointercancel']) pane.addEventListener(t, () => { held = null; pane.classList.remove('held') })
pane.addEventListener('touchmove', e => {
  if (e.touches.length !== 2) return
  e.preventDefault(); const [a, b] = e.touches, d = Math.hypot(a.clientX - b.clientX, a.clientY - b.clientY), p = pane.getBoundingClientRect()
  if (apart) zoom(scale * d / apart, (a.clientX + b.clientX) / 2 - p.left, (a.clientY + b.clientY) / 2 - p.top)
  apart = d
}, { passive: false })
pane.addEventListener('touchend', () => { apart = null })
look()
// Opening the page on a map's own address moves the focus to the page behind it.
addEventListener('load', () => setTimeout(() => { if (view.open) pane.focus() }))
}
