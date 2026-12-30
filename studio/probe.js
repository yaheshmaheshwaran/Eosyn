(() => { // marks points in the 3D scene and reads back where the browser puts them, in em of .mac
  const m = document.getElementById('mac'), res = {};
  m.style.transition = 'none'; m.classList.remove('far', 'near', 'sharp');
  const em = parseFloat(getComputedStyle(m).fontSize), o = m.getBoundingClientRect();
  const dot = (host, x, y, z, name) => { const d = document.createElement('b'); d.style.cssText = `position:absolute;inset:auto;left:${x}em;top:${y}em;width:.02em;height:.02em;margin:0;padding:0;font-size:${em}px;transform:translateZ(${z}em)`; host.append(d); const r = d.getBoundingClientRect(); res[name] = [((r.left + r.right) / 2 - o.left) / em, ((r.top + r.bottom) / 2 - o.top) / em]; d.remove(); };
  const s = document.querySelector('.screen'), b = document.querySelector('.base'), l = document.querySelector('.lid');
  dot(l, 1.5, 1.5, 0, 'screen_tl'); dot(l, 98.5, 1.5, 0, 'screen_tr'); dot(l, 1.5, 62.125, 0, 'screen_bl'); dot(l, 98.5, 62.125, 0, 'screen_br');
  if (b) { dot(b, 0, 70.7, 0, 'base_fl'); dot(b, 100, 70.7, 0, 'base_fr'); dot(b, 0, 0, 0, 'base_bl');
  dot(b, -140, -45, -1.8, 'table_bl'); dot(b, 240, -45, -1.8, 'table_br'); dot(b, -140, 145, -1.8, 'table_fl'); dot(b, 240, 145, -1.8, 'table_fr');
  dot(b, -134, 139, -231.8, 'leg_fl'); dot(b, 234, 139, -231.8, 'leg_fr'); dot(b, 113, 6, -1.8, 'mug'); dot(b, 104, 133, -225.8, 'drawer_bl'); }
  return res; })()
