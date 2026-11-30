// "Made for when the network isn't": a scroll story over six scenes.
// Each .stage gets a mesh of phones (dots). As the scene scrolls in, a message bubble hops along the route,
// lighting each phone it passes, and "Delivered" shows at the last one. The sticky iPhone shows the matching screen.
// With Reduce Motion the routes are drawn complete and nothing moves.
(function () {
  const stages = Array.from(document.querySelectorAll('.stage'));
  if (!stages.length) return;
  const reduce = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  const NS = 'http://www.w3.org/2000/svg';
  const el = (name, attrs, parent) => {
    const n = document.createElementNS(NS, name);
    for (const k in attrs) n.setAttribute(k, attrs[k]);
    if (parent) parent.appendChild(n);
    return n;
  };
  // Small repeatable random numbers, so every visit draws the same mesh.
  const rng = seed => () => ((seed = (seed * 16807) % 2147483647) - 1) / 2147483646;

  const scenes = stages.map((stage, si) => {
    const svg = stage.querySelector('.mesh');
    const design = stage.dataset.route.split(' ').map(p => p.split(',').map(Number));
    return { stage, svg, design, msg: stage.dataset.msg, si, p: -1 };
  });

  // The visible part of the 1000 x 600 viewBox (the SVG is cropped to fill the scene).
  function visibleBox(svg) {
    const w = svg.clientWidth || 1, h = svg.clientHeight || 1;
    const s = Math.max(w / 1000, h / 600);
    const vw = w / s, vh = h / s;
    return { x0: 500 - vw / 2, y0: 300 - vh / 2, vw, vh, narrow: w < 860 };
  }

  function build(sc) {
    const { svg, si } = sc;
    svg.textContent = '';
    const box = visibleBox(svg);
    // Fit the route into the free space: between the text card and the iPhone on wide screens,
    // above the card (which sits at the bottom) on phones.
    const sr = svg.getBoundingClientRect(), s = sr.width / box.vw;
    const toVX = px => box.x0 + (px - sr.left) / s;
    const phone = document.querySelector('.story-phone');
    const pr = phone && phone.offsetParent ? phone.getBoundingClientRect() : null;
    const cr = sc.stage.querySelector('.stage-card').getBoundingClientRect();
    let L, R, T, B;
    if (box.narrow || !pr) { L = box.x0 + box.vw * 0.12; R = box.x0 + box.vw * 0.74; T = 0.14; B = 0.52; }
    else { L = toVX(cr.right) + 50; R = toVX(pr.left) - 95; T = 0.2; B = 0.8; }
    if (R - L < 120) { L = box.x0 + box.vw * 0.5; R = box.x0 + box.vw * 0.7; }
    const pts = sc.design.map(([x, y]) => [L + (R - L) * (x - 440) / 370, box.y0 + box.vh * (T + (B - T) * (y - 190) / 340)]);
    const id = 'glow-' + si;
    const f = el('filter', { id, x: '-50%', y: '-50%', width: '200%', height: '200%' }, el('defs', {}, svg));
    el('feGaussianBlur', { stdDeviation: '4', result: 'b' }, f);
    const m = el('feMerge', {}, f); el('feMergeNode', { in: 'b' }, m); el('feMergeNode', { in: 'SourceGraphic' }, m);

    // Other phones in the crowd: faint dots, a few faint links between near ones.
    const rand = rng(97 + si * 131);
    const dots = [];
    for (let i = 0; i < 46; i++) dots.push([box.x0 + rand() * box.vw, box.y0 + rand() * box.vh]);
    const links = el('g', {}, svg);
    dots.forEach((a, i) => dots.slice(i + 1).forEach(b => {
      if (Math.hypot(a[0] - b[0], a[1] - b[1]) < 95 && rand() < 0.5) el('line', { class: 'mesh-link', x1: a[0], y1: a[1], x2: b[0], y2: b[1] }, links);
    }));
    const dg = el('g', {}, svg);
    dots.forEach(([x, y]) => el('circle', { class: 'mesh-dot', cx: x, cy: y, r: (2 + rand() * 2.2).toFixed(1) }, dg));

    // The route the message takes.
    const d = 'M' + pts.map(p => p.join(',')).join(' L');
    const route = el('path', { class: 'mesh-route', d, filter: `url(#${id})` }, svg);
    const len = route.getTotalLength();
    route.setAttribute('stroke-dasharray', len);
    route.setAttribute('stroke-dashoffset', len);
    // Distance along the route at which each phone is reached.
    const at = [0]; for (let i = 1; i < pts.length; i++) at.push(at[i - 1] + Math.hypot(pts[i][0] - pts[i - 1][0], pts[i][1] - pts[i - 1][1]));
    const hops = pts.map(([x, y], i) => el('circle', { class: 'mesh-hop' + (i === pts.length - 1 ? ' end' : ''), cx: x, cy: y, r: 9 }, svg));
    const pulse = el('circle', { class: 'mesh-pulse', r: 6, cx: pts[0][0], cy: pts[0][1], filter: `url(#${id})` }, svg);

    // Message bubble that rides with the pulse, and the "Delivered" label at the end.
    const bubble = el('g', { class: 'mesh-bubble' }, svg);
    const tw = Math.max(120, sc.msg.length * 8.4 + 26);
    el('rect', { x: -tw / 2, y: -52, width: tw, height: 34, rx: 16 }, bubble);
    const t = el('text', { x: 0, y: -30, 'text-anchor': 'middle' }, bubble); t.textContent = sc.msg;
    const last = pts[pts.length - 1];
    const done = el('g', { class: 'mesh-done', transform: `translate(${last[0]},${last[1] + 34})` }, svg);
    const dt = el('text', { 'text-anchor': 'middle' }, done); dt.textContent = 'Delivered ✓';

    Object.assign(sc, { route, len, at, hops, pulse, bubble, done, tw, p: -1 });
  }

  function draw(sc, p) {
    if (Math.abs(p - sc.p) < 0.002) return;
    sc.p = p;
    sc.stage.style.setProperty('--p', p.toFixed(3));
    const dist = sc.len * p;
    sc.route.setAttribute('stroke-dashoffset', (sc.len - dist).toFixed(1));
    const pt = sc.route.getPointAtLength(dist);
    sc.pulse.setAttribute('cx', pt.x.toFixed(1)); sc.pulse.setAttribute('cy', pt.y.toFixed(1));
    // The bubble leans left as it travels, so it never slides under the iPhone; it fades out on delivery.
    sc.bubble.setAttribute('transform', `translate(${(pt.x - sc.tw * 0.5 * p).toFixed(1)},${pt.y.toFixed(1)})`);
    sc.bubble.setAttribute('opacity', p > 0.97 ? '0' : '1');
    sc.hops.forEach((h, i) => h.classList.toggle('lit', dist >= sc.at[i] - 1));
    sc.done.classList.toggle('show', p > 0.98);
  }

  // Progress: 0 when the scene's top is low in the window, 1 when it nears the top.
  const progress = r => Math.min(1, Math.max(0, (innerHeight * 0.92 - r.top) / (innerHeight * 0.72)));

  const shots = Array.from(document.querySelectorAll('.story-phone .shot'));
  let current = '';
  function frame() {
    let active = '';
    scenes.forEach(sc => {
      const r = sc.stage.getBoundingClientRect();
      if (r.top < innerHeight / 2 && r.bottom > innerHeight / 2) active = sc.stage.id;
      if (r.bottom < -50 || r.top > innerHeight + 50) return;
      draw(sc, reduce ? 1 : progress(r));
    });
    if (active && active !== current) {
      current = active;
      shots.forEach(s => s.classList.toggle('on', s.dataset.for === active));
    }
  }
  let raf = 0;
  const schedule = () => { cancelAnimationFrame(raf); raf = requestAnimationFrame(frame); };
  function rebuild() { scenes.forEach(build); frame(); }
  window.addEventListener('scroll', schedule, { passive: true });
  let rt = 0;
  window.addEventListener('resize', () => { clearTimeout(rt); rt = setTimeout(rebuild, 150); });
  rebuild();

  // Scene videos play only while on screen (not with Reduce Motion or Data Saver).
  const saveData = navigator.connection && navigator.connection.saveData;
  if (reduce || saveData || !('IntersectionObserver' in window)) return;
  const io = new IntersectionObserver(entries => entries.forEach(e => {
    const v = e.target;
    if (e.isIntersecting) {
      if (!v.src) { v.src = v.dataset.src; v.addEventListener('playing', () => v.classList.add('playing'), { once: true }); }
      const pr = v.play(); if (pr && pr.catch) pr.catch(() => {});
    } else if (v.src) v.pause();
  }), { threshold: 0.25 });
  document.querySelectorAll('.stage-video[data-src]').forEach(v => io.observe(v));
})();
