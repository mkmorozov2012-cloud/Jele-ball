import * as THREE from 'three';
import { makeRng } from '../core/rng.js';

// Textures are composed on canvases at startup from CC0 photo scans (public/assets/ph, see
// tools/fetch_assets.py) and the user's photos (public/textures); procedural fallback if missing.
let anisotropy = 4;

// Photo textures supplied by the user (public/textures). Loaded once before the city is built.
export const photos = {};
export function loadPhotos() {
  const load = (name, file) => new Promise((res) => {
    const img = new Image();
    img.onload = () => { photos[name] = img; res(); };
    img.onerror = () => res(); // missing file -> procedural fallback
    img.src = `${import.meta.env.BASE_URL}textures/${file}`;
  });
  const ph = (name, file) => new Promise((res) => {
    const img = new Image();
    img.onload = () => { photos[name] = img; res(); };
    img.onerror = () => res();
    img.src = `${import.meta.env.BASE_URL}assets/ph/tex/${file}.jpg`;
  });
  const scans = ['asphalt_05', 'concrete_pavement', 'concrete_tile_facade', 'box_profile_metal_sheet', 'white_stucco', 'brick_wall_001', 'beige_wall_001', 'concrete_floor_02', 'leafy_grass', 'coast_sand_01'];
  const jobs = [load('asphalt', 'asphalt.jpg'), load('facade', 'facade_glass.jpg')];
  jobs.push(new Promise((res) => { const img = new Image(); img.onload = () => { photos.waternormals = img; res(); }; img.onerror = () => res(); img.src = `${import.meta.env.BASE_URL}assets/water/waternormals.jpg`; }));
  for (const n of scans) for (const m of ['diff', 'nor_gl', 'arm']) if (!(m === 'diff' && n === 'asphalt_05') && !(m === 'arm' && (n === 'leafy_grass' || n === 'coast_sand_01'))) jobs.push(ph(`${n}_${m}`, `${n}_${m}`));
  jobs.push(ph('forest_ground_04_diff', 'forest_ground_04_diff'), ph('lichen_rock_diff', 'lichen_rock_diff'));
  jobs.push(new Promise((res) => { const img = new Image(); img.onload = () => { photos.forest = img; res(); }; img.onerror = () => res(); img.src = `${import.meta.env.BASE_URL}assets/trees/forest.png`; }));
  return Promise.all(jobs);
}

// A tileable scan as a texture: { map, normalMap, armMap } (missing maps are null).
export function scan(name, repeat = 1, color = true) {
  const make = (img, srgb) => {
    if (!img) return null;
    const t = new THREE.Texture(img);
    t.needsUpdate = true; t.wrapS = t.wrapT = THREE.RepeatWrapping; t.anisotropy = anisotropy;
    t.repeat.set(repeat, repeat);
    if (srgb) t.colorSpace = THREE.SRGBColorSpace;
    return t;
  };
  return { map: color ? make(photos[name + '_diff'], true) : null, normalMap: make(photos[name + '_nor_gl'], false), armMap: make(photos[name + '_arm'], false) };
}

// Photo facade covers FACADE_PHOTO metres per tile; null when not loaded.
export const FACADE_PHOTO = 20;
export function photoFacade() {
  if (!photos.facade) return null;
  const t = new THREE.Texture(photos.facade);
  t.needsUpdate = true;
  t.wrapS = t.wrapT = THREE.RepeatWrapping;
  t.colorSpace = THREE.SRGBColorSpace;
  t.anisotropy = anisotropy;
  return t;
}
export const setAnisotropy = (a) => (anisotropy = a);

function canvas(w, h) {
  const c = document.createElement('canvas');
  c.width = w; c.height = h;
  return [c, c.getContext('2d')];
}

function tex(c, srgb = true) {
  const t = new THREE.CanvasTexture(c);
  t.wrapS = t.wrapT = THREE.RepeatWrapping;
  t.anisotropy = anisotropy;
  if (srgb) t.colorSpace = THREE.SRGBColorSpace;
  return t;
}

function noise(ctx, w, h, amount, rng, alpha = 0.08) {
  for (let i = 0; i < amount; i++) {
    const v = rng() > 0.5 ? 255 : 0;
    ctx.fillStyle = `rgba(${v},${v},${v},${rng() * alpha})`;
    ctx.fillRect(rng() * w, rng() * h, 1 + rng() * 2, 1 + rng() * 2);
  }
}

// Facade tile = 16 m wide x 14 m tall (4 window columns x 4 floors). UVs are in those units.
export const FACADE_W = 16, FACADE_H = 14;

const FACADES = {
  glass:   { wall: '#4d5d6c', win: ['#7f97ad', '#5d7690', '#9db3c7'], frame: '#2d353d', ww: 0.92, wh: 0.86, ribbon: false },
  office:  { wall: '#b9b4aa', win: ['#3d4c5a', '#475a6b', '#33424f'], frame: '#8d887f', ww: 1.0, wh: 0.45, ribbon: true },
  brick:   { wall: '#8a4b3a', win: ['#2f3a44', '#3a4855', '#26313a'], frame: '#d8d0c0', ww: 0.42, wh: 0.5, brick: true },
  plaster: { wall: '#d3c3a3', win: ['#34414c', '#2d3943', '#3e4c58'], frame: '#f1ebe0', ww: 0.45, wh: 0.52 },
  pastel:  { wall: '#9fb7b0', win: ['#34414c', '#2d3943', '#3e4c58'], frame: '#eef2ee', ww: 0.45, wh: 0.52 },
  villa:   { wall: '#efece6', win: ['#40525f', '#506574'], frame: '#c9c2b5', ww: 0.7, wh: 0.62 },
  metal:   { wall: '#7f868a', win: ['#3b464e'], frame: '#5f666a', ww: 0.3, wh: 0.14, metal: true },
};

// Wall scan per facade kind: [scan name, metres per tile, tint].
const WALL_SCAN = {
  brick: ['brick_wall_001', 2.2], plaster: ['beige_wall_001', 3], pastel: ['white_stucco', 3], villa: ['white_stucco', 3],
  office: ['concrete_tile_facade', 4], metal: ['box_profile_metal_sheet', 3],
};

function tilePhoto(g, img, tilePx, W, H) {
  for (let x = 0; x < W; x += tilePx) for (let y = 0; y < H; y += tilePx) g.drawImage(img, x, y, tilePx, tilePx);
}

export function facade(kind, seed = 1, tint = null) {
  const s = FACADES[kind];
  const rng = makeRng(seed);
  const W = 1024, H = 896, cols = 4, rows = 4, PPM = W / FACADE_W; // 64 px per metre
  const [c, g] = canvas(W, H);
  const [ec, eg] = canvas(W, H);
  const [nc, ng] = canvas(W, H);
  const [rc, rg] = canvas(W, H); // AO / roughness / metalness packed like glTF ARM
  const sc = WALL_SCAN[kind];
  const wallDiff = sc && photos[sc[0] + '_diff'];
  if (wallDiff) {
    const tp = sc[1] * PPM;
    tilePhoto(g, wallDiff, tp, W, H);
    if (tint) { g.globalCompositeOperation = 'multiply'; g.fillStyle = tint; g.fillRect(0, 0, W, H); g.globalCompositeOperation = 'source-over'; }
    if (photos[sc[0] + '_nor_gl']) tilePhoto(ng, photos[sc[0] + '_nor_gl'], tp, W, H); else { ng.fillStyle = '#8080ff'; ng.fillRect(0, 0, W, H); }
    if (photos[sc[0] + '_arm']) tilePhoto(rg, photos[sc[0] + '_arm'], tp, W, H); else { rg.fillStyle = '#ffd000'; rg.fillRect(0, 0, W, H); }
  } else {
    g.fillStyle = tint || s.wall; g.fillRect(0, 0, W, H);
    ng.fillStyle = '#8080ff'; ng.fillRect(0, 0, W, H);
    rg.fillStyle = '#ffd000'; rg.fillRect(0, 0, W, H);
  }
  eg.fillStyle = '#000'; eg.fillRect(0, 0, W, H);
  const cw = W / cols, rh = H / rows;
  for (let r = 0; r < rows; r++) {
    for (let col = 0; col < cols; col++) {
      if (s.metal && r !== 0) continue; // industrial: only one high band of windows
      const ww = s.ribbon ? cw : cw * s.ww, wh = rh * s.wh;
      const x = col * cw + (cw - ww) / 2, y = r * rh + (s.ribbon ? rh * 0.3 : (rh - wh) / 2);
      // frame + sill
      g.fillStyle = s.frame; g.fillRect(x - 6, y - 6, ww + 12, wh + 12);
      if (!s.ribbon && !s.metal) { g.fillStyle = 'rgba(230,225,215,0.95)'; g.fillRect(x - 12, y + wh + 6, ww + 24, 10); }
      // glass: sky reflection gradient, interior shadow at the top (reveal depth)
      const glass = g.createLinearGradient(x, y, x + ww * 0.6, y + wh);
      const base = rng.pick(s.win);
      glass.addColorStop(0, '#9fb3c4'); glass.addColorStop(0.35, base); glass.addColorStop(1, base);
      g.fillStyle = glass; g.fillRect(x, y, ww, wh);
      const rev = g.createLinearGradient(0, y, 0, y + wh * 0.25);
      rev.addColorStop(0, 'rgba(0,0,0,0.45)'); rev.addColorStop(1, 'rgba(0,0,0,0)');
      g.fillStyle = rev; g.fillRect(x, y, ww, wh * 0.25);
      if (rng() < 0.25) { g.fillStyle = 'rgba(235,230,215,0.55)'; g.fillRect(x, y, ww, wh * rng.range(0.2, 0.7)); } // blinds/curtains
      if (!s.ribbon) { g.fillStyle = s.frame; g.fillRect(x + ww / 2 - 3, y, 6, wh); g.fillRect(x, y + wh * 0.32, ww, 5); }
      // normals: flat glass, raised frame edges
      ng.fillStyle = '#8080ff'; ng.fillRect(x - 6, y - 6, ww + 12, wh + 12);
      ng.fillStyle = '#80a0f0'; ng.fillRect(x - 6, y + wh, ww + 12, 6);
      ng.fillStyle = '#8060f0'; ng.fillRect(x - 6, y - 6, ww + 12, 6);
      // glass: AO 1, roughness low, metallic-ish so it mirrors the environment
      rg.fillStyle = 'rgb(255,25,170)'; rg.fillRect(x, y, ww, wh);
      // Night: ~40% of windows lit, warm or cool, some with blinds.
      if (rng() < 0.42) {
        const warm = rng() < 0.75;
        eg.fillStyle = warm ? `hsl(${35 + rng() * 15},${70 + rng() * 25}%,${55 + rng() * 20}%)` : `hsl(200,${30 + rng() * 30}%,${65 + rng() * 15}%)`;
        eg.fillRect(x, y, ww, wh);
        if (rng() < 0.3) { eg.fillStyle = 'rgba(0,0,0,0.45)'; for (let b = y; b < y + wh; b += 10) eg.fillRect(x, b, ww, 4); }
      }
    }
  }
  if (s.ribbon) { // floor slabs
    g.fillStyle = 'rgba(0,0,0,0.25)';
    for (let r = 0; r < rows; r++) g.fillRect(0, r * rh, W, 6);
  }
  if (!wallDiff) noise(g, W, H, 3000, rng);
  return { map: tex(c), emissiveMap: tex(ec), normalMap: tex(nc, false), armMap: tex(rc, false) };
}

// Road segment: u spans the 16 m width, v spans 1 dash cycle (repeat along length).
export function roadTexture(lanesPerSide = 2, width = 16, seed = 7) {
  const rng = makeRng(seed);
  const W = 1024, H = 512, lw = Math.round(W * 0.14 / width); // 14 cm lines
  const [c, g] = canvas(W, H);
  asphalt(g, W, H, rng, W * 4 / width);
  const px = (m) => (m / width + 0.5) * W;
  const paint = (x, y, w, h, color) => { // worn paint: solid stroke with speckled gaps
    g.fillStyle = color; g.globalAlpha = 0.85; g.fillRect(x, y, w, h); g.globalAlpha = 1;
    g.fillStyle = 'rgba(40,40,40,0.5)';
    for (let i = 0; i < h * w / 40; i++) g.fillRect(x + rng() * w, y + rng() * h, 2, 2);
  };
  paint(px(-0.2) - lw / 2, 0, lw, H, '#d8b43a'); paint(px(0.2) - lw / 2, 0, lw, H, '#d8b43a');
  const lane = (width / 2 - 0.8) / lanesPerSide;
  for (let i = 1; i < lanesPerSide; i++) for (const sgn of [-1, 1]) paint(px(sgn * lane * i) - lw / 2, 0, lw, H * 0.4, '#e9e9e2');
  paint(px(-width / 2 + 0.6), 0, lw, H, '#e9e9e2'); paint(px(width / 2 - 0.6) - lw, 0, lw, H, '#e9e9e2');
  if (!photos.asphalt) noise(g, W, H, 4000, rng, 0.1);
  return tex(c);
}

function asphalt(g, W, H, rng, tile = W / 4) {
  if (photos.asphalt) { // tiled photo, ~4 m per tile
    for (let x = 0; x < W; x += tile) for (let y = 0; y < H; y += tile) g.drawImage(photos.asphalt, x, y, tile, tile);
    return;
  }
  g.fillStyle = '#3a3c3f'; g.fillRect(0, 0, W, H);
  for (let i = 0; i < 9000; i++) {
    const v = 40 + rng() * 50;
    g.fillStyle = `rgba(${v},${v},${v + 3},0.5)`;
    g.fillRect(rng() * W, rng() * H, 1.5, 1.5);
  }
  for (let i = 0; i < 6; i++) { // tar patches
    g.fillStyle = 'rgba(20,20,22,0.25)';
    g.beginPath(); g.ellipse(rng() * W, rng() * H, 10 + rng() * 40, 5 + rng() * 20, rng() * 3, 0, 7); g.fill();
  }
}

export function intersectionTexture() {
  const rng = makeRng(11);
  const W = 1024, H = 1024;
  const [c, g] = canvas(W, H);
  asphalt(g, W, H, rng);
  g.fillStyle = 'rgba(235,235,230,0.9)';
  const band = W * 0.12;
  for (let i = 0.08; i < 0.92; i += 0.08) {
    const p = i * W;
    g.fillRect(p, 4, W * 0.04, band); g.fillRect(p, H - band - 4, W * 0.04, band);
    g.fillRect(4, p, band, H * 0.04); g.fillRect(W - band - 4, p, band, H * 0.04);
  }
  return tex(c);
}

export function concreteTiles(seed = 3, color = '#9c9a95') {
  const rng = makeRng(seed);
  const [c, g] = canvas(256, 256);
  g.fillStyle = color; g.fillRect(0, 0, 256, 256);
  noise(g, 256, 256, 5000, rng, 0.12);
  g.strokeStyle = 'rgba(0,0,0,0.25)'; g.lineWidth = 2;
  for (let i = 0; i <= 256; i += 64) { g.beginPath(); g.moveTo(i, 0); g.lineTo(i, 256); g.moveTo(0, i); g.lineTo(256, i); g.stroke(); }
  return tex(c);
}

export function grassTexture(seed = 5) {
  const rng = makeRng(seed);
  const [c, g] = canvas(256, 256);
  g.fillStyle = '#4c6b30'; g.fillRect(0, 0, 256, 256);
  for (let i = 0; i < 12000; i++) {
    g.fillStyle = `hsla(${80 + rng() * 30},${35 + rng() * 25}%,${20 + rng() * 22}%,0.6)`;
    g.fillRect(rng() * 256, rng() * 256, 1, 2 + rng() * 3);
  }
  return tex(c);
}

export function roofTexture() {
  const rng = makeRng(9);
  const [c, g] = canvas(256, 256);
  g.fillStyle = '#56585a'; g.fillRect(0, 0, 256, 256);
  noise(g, 256, 256, 12000, rng, 0.2);
  return tex(c);
}

export function glowTexture() {
  const [c, g] = canvas(128, 128);
  const gr = g.createRadialGradient(64, 64, 0, 64, 64, 64);
  gr.addColorStop(0, 'rgba(255,210,150,1)'); gr.addColorStop(0.4, 'rgba(255,190,120,0.45)'); gr.addColorStop(1, 'rgba(255,170,100,0)');
  g.fillStyle = gr; g.fillRect(0, 0, 128, 128);
  return tex(c);
}

// Shop sign with text, used on ground floors.
export function signTexture(text, bg, fg) {
  const [c, g] = canvas(512, 96);
  g.fillStyle = bg; g.fillRect(0, 0, 512, 96);
  g.fillStyle = fg; g.font = 'bold 56px Arial, sans-serif'; g.textAlign = 'center'; g.textBaseline = 'middle';
  g.fillText(text, 256, 50);
  const t = tex(c); t.wrapS = t.wrapT = THREE.ClampToEdgeWrapping;
  return t;
}

export function asphaltTexture(seed = 13) {
  const rng = makeRng(seed);
  const [c, g] = canvas(512, 512);
  asphalt(g, 512, 512, rng, 256);
  return tex(c);
}
