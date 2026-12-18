import { drawRegion } from '../world/region.js';

const EXTENT = 5000;         // map image covers -EXTENT..EXTENT metres
const PPM = 0.32;            // image pixels per metre
const VIEW = 260;            // metres visible across the minimap
const COLORS = { downtown: '#6b6f78', residential: '#7a6f64', rich: '#6f8a5e', industrial: '#76716a', park: '#4f7d3c', gas: '#6a6a6a', parking: '#5a5a5a' };

// Pre-renders the city once, then draws a rotated window around the player each frame.
export class Minimap {
  constructor(canvas, cityMap) {
    this.ctx = canvas.getContext('2d');
    this.size = canvas.width;
    const img = document.createElement('canvas');
    img.width = img.height = EXTENT * 2 * PPM;
    const g = img.getContext('2d');
    const X = (x) => (x + EXTENT) * PPM;
    g.fillStyle = '#3d5233'; g.fillRect(0, 0, img.width, img.height);
    drawRegion(g, X, PPM);
    const hw = cityMap.highway;
    g.strokeStyle = '#8b8f94'; g.lineWidth = hw.w * PPM;
    g.strokeRect(X(-hw.r), X(-hw.r), hw.r * 2 * PPM, hw.r * 2 * PPM);
    g.fillStyle = '#8b8f94';
    g.fillRect(X(-8), X(-hw.r), 16 * PPM, hw.r * 2 * PPM);
    g.fillRect(X(-hw.r), X(-8), hw.r * 2 * PPM, 16 * PPM);
    g.fillStyle = '#8b8f94'; g.fillRect(X(-458), X(-458), 916 * PPM, 916 * PPM);
    for (const b of cityMap.blocks) { g.fillStyle = COLORS[b.kind]; g.fillRect(X(b.x0), X(b.z0), (b.x1 - b.x0) * PPM, (b.z1 - b.z0) * PPM); }
    for (const w of cityMap.water) { g.fillStyle = '#3c7ea6'; g.beginPath(); g.arc(X(w.x), X(w.z), w.r * PPM, 0, 7); g.fill(); }
    for (const b of cityMap.buildings) {
      g.fillStyle = b.h > 60 ? '#c9ccd2' : '#a7a29a';
      g.fillRect(X(b.x0), X(b.z0), (b.x1 - b.x0) * PPM, (b.z1 - b.z0) * PPM);
    }
    this.img = img;
    this.X = X;
  }

  // yaw: camera yaw (forward = (sin, cos) in world x,z). Map is drawn so the view direction points up.
  draw(px, pz, yaw, facing, markers, route = null) {
    const c = this.ctx, S = this.size, k = S / VIEW;
    const rot = -Math.PI / 2 - Math.atan2(Math.cos(yaw), Math.sin(yaw));
    c.save();
    c.fillStyle = '#3d5233'; c.fillRect(0, 0, S, S);
    c.translate(S / 2, S / 2 + S * 0.12);
    c.rotate(rot);
    c.scale(k / PPM, k / PPM);
    c.drawImage(this.img, -this.X(px), -this.X(pz));
    c.restore();
    // markers: {x, z, color}
    c.save();
    c.translate(S / 2, S / 2 + S * 0.12);
    c.rotate(rot);
    if (route) { // GPS line
      c.strokeStyle = '#000'; c.lineWidth = 10; c.lineJoin = 'round'; c.lineCap = 'round';
      const path = () => { c.beginPath(); route.forEach((p, i) => (i ? c.lineTo : c.moveTo).call(c, (p.x - px) * k, (p.z - pz) * k)); };
      path(); c.globalAlpha = 0.5; c.stroke(); c.globalAlpha = 1;
      c.strokeStyle = route.color || '#ffcc00'; c.lineWidth = 6; path(); c.stroke();
    }
    for (const m of markers) {
      let dx = (m.x - px) * k, dz = (m.z - pz) * k;
      const d = Math.hypot(dx, dz), lim = S * 0.46;
      if (d > lim) { if (!m.edge) continue; dx *= lim / d; dz *= lim / d; } // pin important markers to the rim
      c.fillStyle = m.color; c.beginPath(); c.arc(dx, dz, m.r || 5, 0, 7); c.fill();
      c.strokeStyle = '#000'; c.lineWidth = 1.5; c.stroke();
      if (m.label) { // upright letter icon
        c.save(); c.translate(dx, dz); c.rotate(-rot);
        c.fillStyle = '#000'; c.font = `bold ${Math.round((m.r || 5) * 1.3)}px Arial`; c.textAlign = 'center'; c.textBaseline = 'middle';
        c.fillText(m.label, 0, 1); c.restore();
      }
    }
    // Player arrow, pointing along `facing`.
    c.rotate(Math.PI - facing);
    c.fillStyle = '#fff'; c.strokeStyle = '#000'; c.lineWidth = 2;
    c.beginPath(); c.moveTo(0, -11); c.lineTo(8, 9); c.lineTo(0, 4); c.lineTo(-8, 9); c.closePath(); c.fill(); c.stroke();
    c.restore();
    // North marker on the rim.
    // World north (-z) after the map rotation.
    const nx = S / 2 + Math.sin(rot) * S * 0.42, ny = S / 2 + S * 0.12 - Math.cos(rot) * S * 0.42;
    c.fillStyle = 'rgba(0,0,0,.7)'; c.beginPath(); c.arc(Math.min(S - 16, Math.max(16, nx)), Math.min(S - 16, Math.max(16, ny)), 14, 0, 7); c.fill();
    c.fillStyle = '#fff'; c.font = 'bold 18px Arial'; c.textAlign = 'center'; c.textBaseline = 'middle';
    c.fillText('N', Math.min(S - 16, Math.max(16, nx)), Math.min(S - 16, Math.max(16, ny)));
  }
}

// Full-screen north-up map (M). Click sets a waypoint, right click clears it.
export class BigMap {
  constructor(canvas, mini, onPick) {
    this.cv = canvas; this.mini = mini; this.open = false;
    canvas.addEventListener('mousedown', (e) => {
      if (!this.open) return;
      const r = canvas.getBoundingClientRect(), x = (e.clientX - r.left) * canvas.width / r.width, y = (e.clientY - r.top) * canvas.height / r.height;
      onPick(e.button === 2 ? null : { x: (x - this.ox) / this.scale - EXTENT, z: (y - this.oy) / this.scale - EXTENT });
    });
    canvas.addEventListener('contextmenu', (e) => e.preventDefault());
  }
  show(on) { this.open = on; this.cv.classList.toggle('hidden', !on); }
  draw(px, pz, facing, markers, route, legend) {
    const cv = this.cv;
    cv.width = innerWidth; cv.height = innerHeight;
    const c = cv.getContext('2d'), size = Math.min(cv.width, cv.height) * 0.92;
    this.scale = size / (EXTENT * 2); this.ox = (cv.width - size) / 2; this.oy = (cv.height - size) / 2;
    const W = (x) => (x + EXTENT) * this.scale;
    c.fillStyle = 'rgba(8,12,16,.92)'; c.fillRect(0, 0, cv.width, cv.height);
    c.save(); c.translate(this.ox, this.oy);
    c.drawImage(this.mini.img, 0, 0, size, size);
    if (route) {
      c.strokeStyle = route.color || '#ffcc00'; c.lineWidth = 4; c.lineJoin = 'round';
      c.beginPath(); route.forEach((p, i) => (i ? c.lineTo : c.moveTo).call(c, W(p.x), W(p.z))); c.stroke();
    }
    c.textAlign = 'center'; c.textBaseline = 'middle';
    for (const m of markers) {
      const r = (m.r || 5) * 1.2;
      c.fillStyle = m.color; c.beginPath(); c.arc(W(m.x), W(m.z), r, 0, 7); c.fill();
      c.strokeStyle = '#000'; c.lineWidth = 1.5; c.stroke();
      if (m.label) { c.fillStyle = '#000'; c.font = `bold ${Math.round(r * 1.3)}px Arial`; c.fillText(m.label, W(m.x), W(m.z) + 1); }
    }
    c.translate(W(px), W(pz)); c.rotate(Math.PI - facing);
    c.fillStyle = '#fff'; c.strokeStyle = '#000'; c.lineWidth = 2;
    c.beginPath(); c.moveTo(0, -12); c.lineTo(9, 10); c.lineTo(0, 5); c.lineTo(-9, 10); c.closePath(); c.fill(); c.stroke();
    c.restore();
    c.fillStyle = '#fff'; c.font = '600 15px Arial'; c.textAlign = 'left';
    legend.forEach((l, i) => { c.fillStyle = l[0]; c.beginPath(); c.arc(28, 40 + i * 26, 8, 0, 7); c.fill(); c.fillStyle = '#fff'; c.fillText(l[1], 44, 41 + i * 26); });
    c.textAlign = 'center'; c.fillText('ЛКМ — поставить метку · ПКМ — убрать · M / Esc — закрыть', cv.width / 2, cv.height - 14);
  }
}
