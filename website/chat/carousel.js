// Screens carousel: endless cover-flow that moves by itself every 3 s.
// The centre phone is large and flat; the ones beside it shrink, turn and fade.
// Paused while the pointer is over it or a finger is on it; still with reduced motion.
(function () {
  const root = document.querySelector('[data-carousel]');
  if (!root) return;
  const track = root.querySelector('.shots');
  const originals = Array.from(track.querySelectorAll('figure'));
  const n = originals.length;
  const dots = root.querySelector('[data-dots]');
  const reduce = window.matchMedia('(prefers-reduced-motion: reduce)').matches;

  // Endless loop: a copy of the set before and after the real one.
  const before = document.createDocumentFragment(), after = document.createDocumentFragment();
  originals.forEach(f => {
    [before, after].forEach(frag => {
      const c = f.cloneNode(true);
      c.setAttribute('aria-hidden', 'true');
      c.querySelectorAll('img').forEach(img => { img.alt = ''; img.loading = 'eager'; });
      frag.appendChild(c);
    });
  });
  track.insertBefore(before, track.firstChild);
  track.appendChild(after);
  const items = Array.from(track.querySelectorAll('figure'));
  let index = n; // first real figure

  originals.forEach((_, i) => {
    const b = document.createElement('button');
    b.type = 'button'; b.setAttribute('role', 'tab'); b.setAttribute('aria-label', 'Screen ' + (i + 1));
    b.addEventListener('click', () => go(n + i));
    dots.appendChild(b);
  });

  const centreOf = f => f.offsetLeft + f.clientWidth / 2;
  function place(i, smooth) {
    track.scrollTo({ left: centreOf(items[i]) - track.clientWidth / 2, behavior: smooth && !reduce ? 'smooth' : 'instant' });
  }
  function go(i) { index = i; place(i, true); mark(); }
  function mark() {
    const real = ((index % n) + n) % n;
    Array.from(dots.children).forEach((d, i) => d.setAttribute('aria-selected', i === real ? 'true' : 'false'));
  }

  // Cover-flow look, worked out from each phone's distance to the centre.
  function shape() {
    const mid = track.scrollLeft + track.clientWidth / 2;
    const step = items[1].offsetLeft - items[0].offsetLeft;
    let best = 0, dist = Infinity;
    items.forEach((f, i) => {
      const d = (centreOf(f) - mid) / step;
      const a = Math.min(Math.abs(d), 2);
      if (Math.abs(d) < dist) { dist = Math.abs(d); best = i; }
      if (reduce) return;
      const turn = Math.max(-1, Math.min(1, d)) * -26;
      f.style.transform = 'perspective(1100px) rotateY(' + turn.toFixed(1) + 'deg) scale(' + (1 - a * 0.13).toFixed(3) + ')';
      f.style.opacity = (1 - a * 0.12).toFixed(2);
      f.style.zIndex = String(10 - Math.round(a * 4));
      // Thickness: the outer side of a turned phone shows its metal edge; turned screens are a little darker.
      f.style.setProperty('--ex', (Math.max(-1, Math.min(1, d)) * 7).toFixed(1) + 'px');
      f.style.setProperty('--dim', (1 - Math.min(a, 1) * 0.1).toFixed(3));
      f.classList.toggle('is-centre', Math.abs(d) < 0.5);
    });
    return best;
  }

  // When a copy reaches the centre, jump to the same phone in the real set (looks identical).
  let raf = 0, settle = 0;
  track.addEventListener('scroll', () => {
    cancelAnimationFrame(raf);
    raf = requestAnimationFrame(() => { index = shape(); mark(); });
    clearTimeout(settle);
    settle = setTimeout(() => {
      if (index < n || index >= 2 * n) { index = n + (((index % n) + n) % n); place(index, false); }
    }, 140);
  }, { passive: true });

  let paused = false, resume = 0;
  root.addEventListener('mouseenter', () => { paused = true; });
  root.addEventListener('mouseleave', () => { paused = false; });
  root.addEventListener('touchstart', () => { paused = true; clearTimeout(resume); }, { passive: true });
  root.addEventListener('touchend', () => { resume = setTimeout(() => { paused = false; }, 4000); }, { passive: true });
  root.addEventListener('focusin', () => { paused = true; });
  root.addEventListener('focusout', () => { paused = false; });

  window.addEventListener('resize', () => { place(index, false); shape(); });
  window.addEventListener('load', () => { place(index, false); shape(); });
  place(index, false); shape(); mark();
  if (!reduce) setInterval(() => { if (!paused && !document.hidden) go(index + 1); }, 3000);
})();
