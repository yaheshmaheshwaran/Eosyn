// The camera move. While it lasts, the desk is a handful of flat surfaces (wall, floor, desktop, drawers, mug ...) cut from the
// page's own pictures. When the camera's eye swings aside, each surface shifts by its own amount, so near and far things
// move against each other. Every move is worked out beforehand and handed to the browser's animation engine, which keeps it
// smooth even when the page itself is slowed down to save battery. At rest the page shows its still pictures.
const ARC = [-120, -50], EASE = u => u * u * u * (10 - 15 * u + 6 * u * u), soft = (a, b, x) => { const u = Math.max(0, Math.min(1, (x - a) / (b - a))); return u * u * (3 - 2 * u); };

export async function camera(mac, small) {
  if (!mac.animate) return null;
  const stage = mac.closest(".stage"), desk = mac.parentNode, photo = mac.querySelector(".photo"), scene = mac.querySelector(".scene"), css = n => parseFloat(getComputedStyle(mac).getPropertyValue(n));
  const turn = small ? 0 : 5, tail = small ? "-phone" : "", [farImg, midImg, nearImg] = [".far-view", ".mid-view", ".near-view"].map(n => photo.querySelector(n));
  // the page's own .scene: rotateZ, rotateX, rotateY as one matrix, because every moment below must be a single step for the animation engine
  const pose = new DOMMatrix().rotateAxisAngle(0, 0, 1, turn * .24).rotateAxisAngle(1, 0, 0, -28).rotateAxisAngle(0, 1, 0, turn), P = pose.toFloat64Array();
  const load = async name => { const i = new Image(); i.src = new URL(name, import.meta.url); await i.decode(); return i; }, beat = () => new Promise(r => setTimeout(r));
  const [all, room, bare] = await Promise.all([fetch(new URL("planes.json", import.meta.url)).then(r => r.json()), load(`desk-room${tail}.webp`), load(`desk-bare${tail}.webp`), farImg.decode(), midImg.decode()]);
  const em0 = parseFloat(getComputedStyle(photo).fontSize), box = img => { const s = getComputedStyle(img), w = parseFloat(s.width) / em0; return [parseFloat(s.left) / em0, parseFloat(s.top) / em0, w, w * img.naturalHeight / img.naturalWidth]; };
  const back = small ? [-184, -50, 468, 506] : [-300, -60, 760, 470], F = box(farImg), M = box(midImg), planes = all[turn], holder = document.createElement("div"), list = [];
  holder.className = "move";

  const path = (g, shape) => { for (const rings of shape) for (const r of rings) { for (let i = 0; i < r.length; i += 2) g[i ? "lineTo" : "moveTo"](r[i], r[i + 1]); g.closePath(); } };
  // One surface cut from a picture. "hidden" are the things in front of it: there, the picture of the empty room or desk is used, with a soft edge.
  const add = async (kind, [, k, shape], img, [bx, by, bw, bh], hidden, fine = 1) => {
    let x0 = 1e9, y0 = 1e9, x1 = -1e9, y1 = -1e9; for (const [r] of hidden ? hidden.flat() : shape) for (let i = 0; i < r.length; i += 2) { x0 = Math.min(x0, r[i]); x1 = Math.max(x1, r[i]); y0 = Math.min(y0, r[i + 1]); y1 = Math.max(y1, r[i + 1]); }
    const pad = hidden ? 5 : 0; x0 = Math.max(bx, x0 - pad); y0 = Math.max(by, y0 - pad); x1 = Math.min(bx + bw, x1 + pad); y1 = Math.min(by + bh, y1 + pad); if (x1 - x0 < 1 || y1 - y0 < 1) return;
    const c = document.createElement("canvas"), px = img.naturalWidth / bw * fine, g = c.getContext("2d"); c.width = Math.ceil((x1 - x0) * px); c.height = Math.ceil((y1 - y0) * px);
    g.scale(px, px); g.translate(-x0, -y0);
    if (hidden) { g.lineJoin = "round"; for (const [w, a] of [[8, .2], [7.2, .3], [6.4, .45], [5.6, .6], [5, 1]]) { g.strokeStyle = g.fillStyle = `rgba(0,0,0,${a})`; for (const s of hidden) { g.beginPath(); path(g, s); g.lineWidth = w; g.stroke(); if (a === 1) g.fill("evenodd"); } } g.globalCompositeOperation = "source-in"; }
    g.drawImage(img, bx, by, bw, bh); // cut to the surface; filled-in parts reach just past its edge
    const cut = document.createElement("canvas"), h = cut.getContext("2d"); cut.width = c.width; cut.height = c.height; h.setTransform(g.getTransform()); h.beginPath(); path(h, shape); h.fill("evenodd"); if (hidden) { h.lineWidth = .9; h.stroke(); }
    g.setTransform(1, 0, 0, 1, 0, 0); g.globalCompositeOperation = "destination-in"; g.drawImage(cut, 0, 0); cut.width = cut.height = 0;
    Object.assign(c.style, { left: `${x0}em`, top: `${y0}em`, width: `${c.width / px}em`, height: `${c.height / px}em`, transformOrigin: `${-x0}em ${-y0}em` });
    holder.append(c); list.push({ el: c, k, kind }); await beat();
  };
  const shapes = from => planes.slice(planes.findIndex(p => p[0] === from)).map(p => p[2]);
  await add("far", ["ground", [0, 0, 0], planes[1][2]], farImg, F, null, .25); // shows only where the floor's own edge would come into view
  for (const p of planes) {
    await add("far", p, farImg, F); if (["wall", "top", "papers", "mac", "mug", "lid"].includes(p[0])) await add("mid", p, midImg, M);
    if (p[0] === "wall" || p[0] === "floor") await add("fill", p, room, back, shapes("back")); if (p[0] === "top") await add("fill", p, bare, back, shapes("papers"));
  }
  if (nearImg) { await nearImg.decode(); const n = nearImg.cloneNode(), b = box(nearImg); n.className = ""; Object.assign(n.style, { left: `${b[0]}em`, top: `${b[1]}em`, width: `${b[2]}em`, transformOrigin: `${-b[0]}em ${-b[1]}em` }); holder.append(n); list.push({ el: n, k: planes.find(p => p[0] === "mac")[1], kind: "near" }); }
  photo.after(holder);

  // Where the camera is: x, y and size of the picture in the page, and how far the eye has left its usual place
  const unit = () => desk.offsetHeight / 114, steam = () => mac.querySelector(".steam"), mug = planes.find(p => p[0] === "mug")[1], cup = mug[0] + mug[1] * 113 + mug[2] * 44, away = css("--away");
  const place = v => { const m = unit(), wide = css("--wide"); return v === "far" ? [m * (-wide - 50 * css("--away")), m * 3, css("--away")] : v === "near" ? [m * (css("--close") - wide), 0, css("--z")] : [0, 0, 1]; };
  // What every part looks like at one moment
  const looks = ({ at: [x, y, s], off: [a, b], close }, m) => [
    [mac, { transform: `matrix(${s}, 0, 0, ${s}, ${x}, ${y})` }],
    [scene, { transform: `matrix3d(${[...P].map((v, i) => i % 4 === 0 ? v - a / 900 * P[i + 2] : i % 4 === 1 ? v - b / 900 * P[i + 1] : v).map(v => v.toFixed(8)).join()})` }],
    [steam(), { translate: `${a * cup * m}px ${b * cup * m}px` }],
    ...list.map(({ el, k, kind }) => { const f = { transform: `matrix(${1 + a * k[1]}, ${b * k[1]}, ${a * k[2]}, ${1 + b * k[2]}, ${a * k[0] * m}, ${b * k[0] * m})` };
      if (kind !== "far") f.opacity = kind === "mid" ? soft(away * 1.05, .62, s) : kind === "fill" ? Math.min(1, Math.hypot(a, b) / 6) : close; return [el, f]; })];
  let moving = [], path_ = null, length = 0, goal = "";
  const show = view => { mac.style.transition = "none"; mac.classList.remove("sharp"); mac.classList.add("moving"); mac.classList.toggle("far", view === "far"); mac.classList.toggle("near", view === "near"); };
  const rest = view => {
    mac.classList.toggle("sharp", view === "near"); for (const a of moving) a.cancel(); moving = []; path_ = null; if (nearImg) nearImg.style.transition = "none";
    mac.classList.remove("moving"); for (const el of [mac, scene]) el.style.transform = ""; mac.offsetWidth; mac.style.transition = ""; if (nearImg) nearImg.style.transition = "";
  };
  const go = (view, was) => {
    const m = unit(), t0 = path_ ? Math.min(length, moving[0]?.currentTime || 0) : 0, a = path_ ? path_(t0) : { at: place(was), off: [0, 0], close: was === "near" ? 1 : 0 };
    let v = [0, 0, 0]; if (path_) { const b = path_(Math.max(0, t0 - 8)); v = [Math.log(a.at[2] / b.at[2]) / 8, (a.off[0] - b.off[0]) / 8, (a.off[1] - b.off[1]) / 8]; }
    const to = place(view), [x0, y0, s0] = a.at, l0 = Math.log(s0), l1 = Math.log(to[2]), T = 700 + 850 * Math.min(1.6, Math.abs(l1 - l0)), wide = Math.min(1, Math.abs(l1 - l0) / 1.29), v0 = v.map(n => n * T);
    goal = view; length = T; path_ = t => {
      const u = Math.min(1, t / T), g = EASE(u), k = u - u ** 3 * (6 - 8 * u + 3 * u * u), bell = 64 * (u * (1 - u)) ** 3, s = Math.exp(l0 + (l1 - l0) * g + v0[0] * k), r = Math.abs(to[2] - s0) > .01 ? (s - s0) / (to[2] - s0) : g;
      return { at: [x0 + (to[0] - x0) * r, y0 + (to[1] - y0) * r, s], off: [0, 1].map(i => a.off[i] * (1 - g) + v0[i + 1] * k + ARC[i] * wide * bell), close: Math.max(a.close * (1 - soft(0, .08, u)), view === "near" ? soft(.92, 1, u) : 0) };
    };
    const n = Math.ceil(T / 16), frames = Array.from({ length: n + 1 }, (_, i) => looks(path_(T * i / n), m));
    const old = moving; show(view); moving = frames[0].flatMap(([el], j) => el ? [el.animate(frames.map(f => f[j][1]), { duration: T, fill: "both" })] : []); for (const o of old) o.cancel();
    const mine = moving; Promise.all(mine.map(o => o.finished)).then(() => { if (moving === mine) rest(view); }).catch(() => {});
  };
  // Holds the camera at one place, for the checks in studio/
  const peek = (view, off, close = view === "near" ? 1 : 0) => { show(view); for (const a of moving) a.cancel(); moving = looks({ at: place(view), off, close }, unit()).flatMap(([el, f]) => el ? [el.animate([f, f], { duration: 1e6, fill: "both" })] : []); };
  addEventListener("resize", () => { if (path_) rest(goal); });
  return { go, rest, peek };
}
