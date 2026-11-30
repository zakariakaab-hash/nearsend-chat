// Screens carousel: arrows, dots and a gentle auto-advance (every 5 s; paused on hover, focus or reduced motion).
(function () {
  const root = document.querySelector('[data-carousel]');
  if (!root) return;
  const track = root.querySelector('.shots');
  const items = Array.from(track.querySelectorAll('figure'));
  const dots = root.querySelector('[data-dots]');
  const reduce = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  let index = 0, timer = null, paused = false;

  items.forEach((_, i) => {
    const b = document.createElement('button');
    b.type = 'button'; b.setAttribute('role', 'tab'); b.setAttribute('aria-label', 'Screen ' + (i + 1));
    b.addEventListener('click', () => go(i));
    dots.appendChild(b);
  });

  function go(i) {
    index = (i + items.length) % items.length;
    const f = items[index];
    track.scrollTo({ left: f.offsetLeft - (track.clientWidth - f.clientWidth) / 2, behavior: reduce ? 'auto' : 'smooth' });
    mark();
  }
  function mark() {
    Array.from(dots.children).forEach((d, i) => d.setAttribute('aria-selected', i === index ? 'true' : 'false'));
  }
  // Follow manual swipes: the figure nearest the centre becomes the current one.
  let raf = 0;
  track.addEventListener('scroll', () => {
    cancelAnimationFrame(raf);
    raf = requestAnimationFrame(() => {
      const mid = track.scrollLeft + track.clientWidth / 2;
      let best = 0, dist = Infinity;
      items.forEach((f, i) => { const d = Math.abs(f.offsetLeft + f.clientWidth / 2 - mid); if (d < dist) { dist = d; best = i; } });
      index = best; mark();
    });
  });
  root.querySelector('[data-prev]').addEventListener('click', () => go(index - 1));
  root.querySelector('[data-next]').addEventListener('click', () => go(index + 1));
  ['mouseenter', 'focusin', 'touchstart'].forEach(e => root.addEventListener(e, () => { paused = true; }, { passive: true }));
  ['mouseleave', 'focusout'].forEach(e => root.addEventListener(e, () => { paused = false; }));
  if (!reduce) timer = setInterval(() => { if (!paused && !document.hidden) go(index + 1); }, 5000);
  mark();
})();
