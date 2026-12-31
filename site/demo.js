// The demo: one picture per caption of LODE's demo mode. z is the part of the picture to look at: x, y, width.
{
const $ = id => document.getElementById(id)
const W = 1920, H = 1010, HOLD = 5500
let at = 0, timer = 0, near = true
const name = i => 'd' + String(i).padStart(2, '0') + '.webp'
const scenes = STEPS.map((s, i) => [s[0], i]).filter(([t, i]) => !i || STEPS[i - 1][3] !== STEPS[i][3])
$('scenes').innerHTML = scenes.map(([, i], n) => `<button data-i="${i}">${n + 1}. ${STEPS[i][3]}</button>`).join('')
function frame() {
  const z = near && STEPS[at][2], box = $('stage'), img = $('shot')
  if (!z) { img.style.transform = innerWidth <= 700 ? `translateY(${(box.clientHeight - box.clientWidth * H / W) / 2}px)` : 'none'; return }
  const base = box.clientWidth / W, view = box.clientHeight / box.clientWidth
  const k = W / z[2], h = z[2] * view
  const x = Math.min(Math.max(z[0], 0), W - z[2])
  const y = h >= H ? (H - h) / 2 : Math.min(Math.max(z[1], 0), H - h)
  img.style.transform = `translate(${-x * k * base}px,${-y * k * base}px) scale(${k})`
}
function show(i) {
  at = (i + STEPS.length) % STEPS.length
  const [title, text, , scene] = STEPS[at], n = scenes.findLastIndex(([, k]) => k <= at)
  $('shot').src = $('full').href = name(at)
  $('shot').alt = 'LODE window, scene ' + (n + 1) + '. The caption below tells what it shows.'
  $('ct').textContent = title; $('cx').textContent = text
  $('cs').textContent = `Scene ${n + 1} of ${scenes.length}`
  document.querySelector('#bar i').style.width = (at + 1) / STEPS.length * 100 + '%'
  document.querySelectorAll('#scenes button').forEach((b, k) => b.setAttribute('aria-pressed', k === n))
  new Image().src = name((at + 1) % STEPS.length)
  frame()
}
function stop() { clearInterval(timer); timer = 0; $('play').textContent = 'Play'; $('cx').setAttribute('aria-live', 'polite') }
$('play').onclick = () => {
  if (timer) return stop()
  $('cx').setAttribute('aria-live', 'off') // not read over you while it plays
  timer = setInterval(() => show(at + 1), HOLD); $('play').textContent = 'Pause'; show(at + 1)
}
$('next').onclick = () => { stop(); show(at + 1) }
$('prev').onclick = () => { stop(); show(at - 1) }
$('near').onclick = () => { near = !near; $('near').setAttribute('aria-pressed', near); frame() }
$('scenes').onclick = e => { const b = e.target.closest('button'); if (b) { stop(); show(+b.dataset.i) } }
const watch = new ResizeObserver(frame); watch.observe($('stage'))
$('shot').style.height = 'auto'
show(0)
}
