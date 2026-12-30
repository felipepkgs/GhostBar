const preview = document.querySelector('#touchbar-preview')
const viewport = document.querySelector('.viewport')
const bar = document.querySelector('.bar')
const apps = document.querySelectorAll('[data-app]')
const follow = document.querySelector('#follow')
let position = 24

function indicate(percent) {
  position = Math.max(1, Math.min(99, percent))
  bar.style.setProperty('--x', position + '%')
}

apps.forEach((button, index) => {
  button.addEventListener('click', () => {
    apps.forEach(item => item.setAttribute('aria-pressed', item === button))
    bar.querySelectorAll('img').forEach((img, i) => img.hidden = i !== index)
    indicate([24, 28, 34, 24][index])
    viewport.scrollLeft = 0
  })
})

const scene = document.querySelector('.scene')
scene.addEventListener('pointermove', event => {
  const rect = bar.getBoundingClientRect()
  indicate(100 * (event.clientX - rect.left) / rect.width)
  if (follow.getAttribute('aria-pressed') === 'true' && event.pointerType === 'mouse') {
    const area = scene.getBoundingClientRect()
    const dy = (event.clientY - area.top - area.height / 2) * 0.65
    viewport.style.transform = 'translateY(' + dy + 'px)'
  }
})
scene.addEventListener('pointerleave', () => viewport.style.transform = '')
viewport.addEventListener('keydown', event => {
  if (!['ArrowLeft','ArrowRight'].includes(event.key)) return
  event.preventDefault()
  indicate(position + (event.key === 'ArrowRight' ? 3 : -3))
  viewport.scrollLeft = position / 100 * bar.offsetWidth - viewport.clientWidth / 2
})
follow.addEventListener('click', () => {
  const active = follow.getAttribute('aria-pressed') !== 'true'
  follow.setAttribute('aria-pressed', active)
  follow.textContent = active ? 'Stop following' : 'Try cursor tracking'
  document.querySelector('.hint span').textContent = active
    ? 'Move over the bar to see it follow your mouse.'
    : 'Move your pointer or use the arrow keys to try finger tracking.'
  if (active) {
    preview.scrollIntoView({block:'center'})
    viewport.focus({preventScroll:true})
  }
})

const code = document.querySelector('code')
const statusLine = document.querySelector('[role=status]')
document.querySelector('#copy').addEventListener('click', async () => {
  try {
    await navigator.clipboard.writeText(code.textContent)
    statusLine.textContent = 'Copied'
  } catch {
    window.getSelection().selectAllChildren(code)
    statusLine.textContent = 'Select and copy the commands above.'
  }
})
