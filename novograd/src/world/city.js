import * as THREE from 'three';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';
import { BLOCK, ROAD, GRID, HALF_CITY, CURB, HIGHWAY, HIGHWAY_W, lineAt } from '../config.js';
import { makeRng } from '../core/rng.js';
import { CollisionWorld } from '../core/collision.js';
import { BuilderSet } from './meshBuilder.js';
import { createMaterials } from './materials.js';
import { signTexture, glowTexture } from './textures.js';
import { buildRegion, regionY, regionDistrict, terrainY } from './region.js';

const SIDEWALK = 4;
const SPECIAL = { '2,2': 'park', '7,7': 'park', '5,1': 'park', '1,5': 'gas', '8,4': 'gas', '4,7': 'parking', '6,2': 'parking', '3,4': 'bank' };
const SHOPS = [['ПРОДУКТЫ 24', '#1b5e20', '#fff'], ['АПТЕКА', '#ffffff', '#c62828'], ['КОФЕЙНЯ', '#3e2723', '#ffcc80'], ['ШАУРМА', '#e65100', '#fff'],
  ['ЦВЕТЫ', '#ad1457', '#fff'], ['ОПТИКА', '#0d47a1', '#fff'], ['БАР ЯКОРЬ', '#111', '#ffd54f'], ['ЛОМБАРД', '#fdd835', '#111'], ['ПЕКАРНЯ', '#f5e6c8', '#6d4c41']];

export function districtOf(bx, bz) {
  const s = SPECIAL[`${bx},${bz}`];
  if (s) return s;
  const d = Math.max(Math.abs(bx - 4.5), Math.abs(bz - 4.5));
  if (d <= 1.5) return 'downtown';
  if (bz <= 2 && bx >= 6) return 'rich';
  if (bz >= 7 && bx <= 3) return 'industrial';
  return 'residential';
}

export const DISTRICT_NAMES = { bank: 'Банк «Северный»', east: 'Восточный', islet: 'Маячный остров', island: 'Остров Лазурный', airport: 'Аэропорт Новоград', bridge: 'Морской мост', beach: 'Пляж', sea: 'Море', lake: 'Озеро', downtown: 'Деловой центр', residential: 'Старый город', rich: 'Серебряные холмы', industrial: 'Промзона', park: 'Парк', gas: 'Заправка', parking: 'Парковка', outskirts: 'Пригород', highway: 'Кольцевая трасса' };

// Ground height: sidewalks/blocks are raised by CURB, roads and countryside sit at 0.
export function groundY(x, z) {
  if (Math.abs(x) > HALF_CITY - ROAD / 2 || Math.abs(z) > HALF_CITY - ROAD / 2) return regionY(x, z);
  const fx = (((x + HALF_CITY) % BLOCK) + BLOCK) % BLOCK, fz = (((z + HALF_CITY) % BLOCK) + BLOCK) % BLOCK;
  const inRoad = (f) => f < ROAD / 2 || f > BLOCK - ROAD / 2;
  return inRoad(fx) || inRoad(fz) ? 0 : CURB;
}

export function districtAt(x, z) {
  if (Math.abs(x) > HALF_CITY || Math.abs(z) > HALF_CITY) {
    const r = regionDistrict(x, z);
    if (r) return r;
    const e = Math.max(Math.abs(x), Math.abs(z));
    return Math.abs(e - HIGHWAY) < HIGHWAY_W ? 'highway' : 'outskirts';
  }
  return districtOf(Math.min(GRID - 1, Math.floor((x + HALF_CITY) / BLOCK)), Math.min(GRID - 1, Math.floor((z + HALF_CITY) / BLOCK)));
}

class Instancer {
  constructor(geo, mat, max, shadow = true) {
    this.mesh = new THREE.InstancedMesh(geo, mat, max);
    this.mesh.castShadow = shadow; this.mesh.receiveShadow = true;
    this.n = 0; this.m = new THREE.Matrix4();
  }
  add(x, y, z, rotY = 0, s = 1, sy = s) {
    this.m.compose(new THREE.Vector3(x, y, z), new THREE.Quaternion().setFromAxisAngle(new THREE.Vector3(0, 1, 0), rotY), new THREE.Vector3(s, sy, s));
    this.mesh.setMatrixAt(this.n++, this.m);
    return this.n - 1;
  }
  done() { this.mesh.count = this.n; this.mesh.instanceMatrix.needsUpdate = true; if (this.mesh.instanceColor) this.mesh.instanceColor.needsUpdate = true; this.mesh.computeBoundingSphere(); return this.mesh; }
}

export function buildCity(scene) {
  const rng = makeRng(2026);
  const mats = createMaterials();
  const col = new CollisionWorld();
  const root = new THREE.Group();
  root.name = 'city';
  scene.add(root);
  const chunks = []; // per-block groups, distance-culled by the renderer settings
  const carSpots = [], pickupSpots = [], map = { blocks: [], buildings: [], water: [] };
  const props = { hydrant: [], trash: [], utility: [], planter: [], parkLamp: [], bench: [], cafe: [], plant: [], bag: [], barrier: [] };
  const prop = (kind, x, z, r, rot = 0) => { props[kind].push({ x, y: groundY(x, z), z, rot }); col.addCircle(x, z, r, 1.5); };
  const signs = new THREE.Group(); root.add(signs);

  // ---------- shared instanced street furniture ----------
  const trunkGeo = new THREE.CylinderGeometry(0.14, 0.24, 3, 6).translate(0, 1.5, 0);
  const crownGeo = new THREE.IcosahedronGeometry(1.9, 1).translate(0, 4.3, 0);
  const trunks = new Instancer(trunkGeo, new THREE.MeshStandardMaterial({ color: '#5a4030', roughness: 1 }), 6000);
  const crowns = new Instancer(crownGeo, new THREE.MeshStandardMaterial({ color: '#ffffff', roughness: 0.95, flatShading: true }), 6000);
  const tint = new THREE.Color();
  const tree = (x, z, collide = true, scale = rng.range(0.8, 1.35)) => {
    const y = groundY(x, z);
    trunks.add(x, y, z, 0, scale);
    const i = crowns.add(x, y, z, rng() * 6, scale * rng.range(0.85, 1.15), scale);
    crowns.mesh.setColorAt(i, tint.setHSL(rng.range(0.22, 0.32), rng.range(0.35, 0.55), rng.range(0.2, 0.3)));
    if (collide) col.addCircle(x, z, 0.35 * scale, 6);
  };

  const poleGeo = mergeGeometries([
    new THREE.CylinderGeometry(0.08, 0.13, 7.5, 6).translate(0, 3.75, 0),
    new THREE.BoxGeometry(0.1, 0.1, 2.2).translate(0, 7.4, 1.05),
  ]);
  const poleMat = new THREE.MeshStandardMaterial({ color: '#3b4044', roughness: 0.5, metalness: 0.7 });
  const lampMat = new THREE.MeshStandardMaterial({ color: '#ddd', emissive: '#ffd9a0', emissiveIntensity: 0 });
  const glowMat = new THREE.MeshBasicMaterial({ map: glowTexture(), transparent: true, opacity: 0, blending: THREE.AdditiveBlending, depthWrite: false, polygonOffset: true, polygonOffsetFactor: -2 });
  mats.night.push(lampMat);
  const poles = new Instancer(poleGeo, poleMat, 2000);
  const lamps = new Instancer(new THREE.BoxGeometry(0.45, 0.14, 0.8).translate(0, 7.3, 2.05), lampMat, 2000, false);
  const glows = new Instancer(new THREE.PlaneGeometry(10, 10).rotateX(-Math.PI / 2), glowMat, 2000, false);
  // Street light at (x,z) whose arm points towards angle `rot` (0 = +z).
  const streetLight = (x, z, rot) => {
    const y = groundY(x, z);
    poles.add(x, y, z, rot); lamps.add(x, y, z, rot);
    glows.add(x + Math.sin(rot) * 2.5, 0.2, z + Math.cos(rot) * 2.5, 0);
    col.addCircle(x, z, 0.15, 7);
  };

  // ---------- ground, roads, highway ----------
  // terrain (with beaches, sea, lake) is built by region.js

  const segLen = BLOCK - ROAD; // 74
  const segGeo = new THREE.PlaneGeometry(ROAD, segLen).rotateX(-Math.PI / 2);
  segGeo.attributes.uv.array.forEach((v, i, a) => { if (i % 2) a[i] = v * (segLen / 8); }); // one dash cycle per 8 m
  const segs = new Instancer(segGeo, mats.road, 400, false);
  const xings = new Instancer(new THREE.PlaneGeometry(ROAD, ROAD).rotateX(-Math.PI / 2), mats.intersection, 200, false);
  for (let i = 0; i <= GRID; i++) {
    for (let j = 0; j < GRID; j++) {
      const mid = lineAt(j) + BLOCK / 2;
      segs.add(lineAt(i), 0.01, mid, 0); // along z
      segs.add(mid, 0.01, lineAt(i), Math.PI / 2); // along x
    }
    for (let j = 0; j <= GRID; j++) xings.add(lineAt(i), 0.012, lineAt(j));
  }
  // Connectors from the central avenues out to the ring highway.
  const connLen = HIGHWAY - HIGHWAY_W / 2 - (HALF_CITY + ROAD / 2);
  for (const s of [-1, 1]) {
    for (const k of [0, 1]) {
      const c = s * (HALF_CITY + ROAD / 2 + connLen * (k + 0.5) / 2);
      segs.mesh.setMatrixAt(segs.n++, new THREE.Matrix4().compose(new THREE.Vector3(0, 0.01, c), new THREE.Quaternion(), new THREE.Vector3(1, 1, connLen / 2 / segLen)));
      segs.mesh.setMatrixAt(segs.n++, new THREE.Matrix4().compose(new THREE.Vector3(c, 0.01, 0), new THREE.Quaternion().setFromAxisAngle(new THREE.Vector3(0, 1, 0), Math.PI / 2), new THREE.Vector3(1, 1, connLen / 2 / segLen)));
    }
  }
  root.add(segs.done(), xings.done());

  const hwLen = 40;
  const hwGeo = new THREE.PlaneGeometry(HIGHWAY_W, hwLen).rotateX(-Math.PI / 2);
  hwGeo.attributes.uv.array.forEach((v, i, a) => { if (i % 2) a[i] = v * (hwLen / 10); });
  const hw = new Instancer(hwGeo, mats.highway, 200, false);
  const full = 2 * HIGHWAY + HIGHWAY_W, inner = 2 * HIGHWAY - HIGHWAY_W;
  const addHwSide = (len, fixed, alongX, y) => {
    const n = Math.round(len / hwLen), sc = len / (n * hwLen);
    for (let k = 0; k < n; k++) {
      const t = -len / 2 + (k + 0.5) * hwLen * sc;
      const p = alongX ? new THREE.Vector3(t, y, fixed) : new THREE.Vector3(fixed, y, t);
      hw.mesh.setMatrixAt(hw.n++, new THREE.Matrix4().compose(p, new THREE.Quaternion().setFromAxisAngle(new THREE.Vector3(0, 1, 0), alongX ? Math.PI / 2 : 0), new THREE.Vector3(1, 1, sc)));
    }
  };
  for (const s of [-1, 1]) { addHwSide(full, s * HIGHWAY, true, 0.015); addHwSide(inner, s * HIGHWAY, false, 0.016); }
  root.add(hw.done());
  for (let t = -HIGHWAY; t <= HIGHWAY; t += 60) for (const s of [-1, 1]) {
    const o = s * (HIGHWAY + HIGHWAY_W / 2 + 1);
    streetLight(t, o, s > 0 ? Math.PI : 0);
    streetLight(o, t, s > 0 ? -Math.PI / 2 : Math.PI / 2);
  }
  map.highway = { r: HIGHWAY, w: HIGHWAY_W };

  // ---------- blocks ----------
  for (let bx = 0; bx < GRID; bx++) for (let bz = 0; bz < GRID; bz++) {
    const x0 = lineAt(bx) + ROAD / 2, x1 = lineAt(bx + 1) - ROAD / 2;
    const z0 = lineAt(bz) + ROAD / 2, z1 = lineAt(bz + 1) - ROAD / 2;
    const B = new BuilderSet();
    const chunk = new THREE.Group();
    chunk.position.set(0, 0, 0);
    chunk.userData.center = new THREE.Vector3((x0 + x1) / 2, 0, (z0 + z1) / 2);
    const kind = districtOf(bx, bz);
    map.blocks.push({ x0, z0, x1, z1, kind });

    // Raised sidewalk slab with curb.
    B.get('sidewalk').top(x0, x1, CURB, z0, z1, 8);
    B.get('concrete').walls(x0, x1, 0, CURB, z0, z1, 4, 4);
    const ix0 = x0 + SIDEWALK, ix1 = x1 - SIDEWALK, iz0 = z0 + SIDEWALK, iz1 = z1 - SIDEWALK;
    const ctx = { B, rng, col, mats, chunk, signs, tree, map, carSpots, pickupSpots, prop, ix0, ix1, iz0, iz1, bx, bz };
    DISTRICTS[kind](ctx);

    // Street lights and sidewalk trees around the block.
    for (const t of [0.22, 0.72]) {
      streetLight(x0 + 0.6, z0 + (z1 - z0) * t, -Math.PI / 2);
      streetLight(x1 - 0.6, z0 + (z1 - z0) * (1 - t), Math.PI / 2);
      streetLight(x0 + (x1 - x0) * (1 - t), z0 + 0.6, Math.PI);
      streetLight(x0 + (x1 - x0) * t, z1 - 0.6, 0);
    }
    if (kind === 'residential' || kind === 'rich' || kind === 'park') {
      for (const t of [0.47, 0.97]) {
        tree(x0 + 1.8, z0 + (z1 - z0) * t - 0.03 * (z1 - z0)); tree(x1 - 1.8, z0 + (z1 - z0) * t - 0.03 * (z1 - z0));
        tree(x0 + (x1 - x0) * t - 0.03 * (x1 - x0), z0 + 1.8); tree(x0 + (x1 - x0) * t - 0.03 * (x1 - x0), z1 - 1.8);
      }
    }
    // Sidewalk furniture: bins at corners, a hydrant, a utility cabinet.
    if (kind !== 'park') {
      for (const [cx, cz] of [[x0 + 1.1, z0 + 5], [x1 - 1.1, z1 - 5]]) prop('trash', cx, cz, 0.35, rng() * 6);
      const hx = rng() < 0.5 ? x0 + 1 : x1 - 1;
      prop('hydrant', hx, z0 + (z1 - z0) * rng.range(0.35, 0.6), 0.25, hx < x0 + 2 ? -Math.PI / 2 : Math.PI / 2);
      if (rng() < 0.6) prop('utility', x0 + (x1 - x0) * rng.range(0.3, 0.4), z1 - 0.9, 0.45, 0);
      // kerbside benches (facing the road) and rubbish bags by the bins
      if (rng() < 0.7) prop('bench', x0 + (x1 - x0) * 0.5, z0 + 0.9, 0.6, Math.PI);
      if (rng() < 0.7) prop('bench', x0 + (x1 - x0) * 0.5, z1 - 0.9, 0.6, 0);
      if (rng() < 0.5) prop('bench', x0 + 0.9, z0 + (z1 - z0) * 0.5, 0.6, -Math.PI / 2);
      if (rng() < 0.5) prop('bench', x1 - 0.9, z0 + (z1 - z0) * 0.5, 0.6, Math.PI / 2);
      for (const [cx, cz] of [[x0 + 1.1, z0 + 5.8], [x1 - 1.1, z1 - 5.8]]) if (rng() < 0.6) prop('bag', cx, cz + rng.range(-0.2, 0.2), 0.3, rng() * 6);
      if (kind === 'industrial') for (let k = 0; k < 3; k++) prop('barrier', x0 + (x1 - x0) * (0.3 + k * 0.03), z1 - 1.0, 0.5, 0);
    }
    // Kerbside parked cars on the outer lane (right-hand traffic).
    const lx = lineAt(bx), lz = lineAt(bz);
    const curbCars = kind === 'downtown' ? 0.16 : 0.1;
    for (const t of [0.3, 0.7]) {
      const zz = z0 + (z1 - z0) * t, xx = x0 + (x1 - x0) * t;
      if (rng() < curbCars) carSpots.push({ x: lx + 5.6, z: zz, h: Math.PI });
      if (rng() < curbCars) carSpots.push({ x: xx, z: lz + 5.6, h: Math.PI / 2 });
    }
    B.flush(mats, chunk);
    root.add(chunk);
    chunks.push(chunk);
  }

  // ---------- countryside ----------
  for (let i = 0; i < 2200; i++) {
    const x = rng.range(-1400, 1400), z = rng.range(-1400, 1400);
    const e = Math.max(Math.abs(x), Math.abs(z));
    if (e < HALF_CITY + 25 || Math.abs(e - HIGHWAY) < HIGHWAY_W / 2 + 6) continue;
    if (Math.abs(x) < 14 || Math.abs(z) < 14) continue; // connector roads
    if (regionDistrict(x, z) || terrainY(x, z) < 0 || (Math.abs(x - 450) < 14 && z > 0)) continue; // water, beach, airport, island road
    tree(x, z, e < HIGHWAY + 200, rng.range(0.9, 1.8));
  }
  // Distant hills: unaffected by fog-of-draw-distance culling, give the city a horizon.
  const hillMat = new THREE.MeshStandardMaterial({ color: '#56704a', roughness: 1, flatShading: true });
  for (let i = 0; i < 36; i++) {
    const a = (i / 36) * Math.PI * 2 + rng() * 0.1, r = rng.range(1500, 1900);
    const h = rng.range(80, 220), w = rng.range(220, 420);
    if (Math.sin(a) * r > 500 || (Math.cos(a) * r < -900 && Math.abs(Math.sin(a) * r) < 1300) || (Math.cos(a) * r > 900 && Math.abs(Math.sin(a) * r) < 700)) continue; // sea, airport, east town
    const hill = new THREE.Mesh(new THREE.ConeGeometry(w, h, 7, 2), hillMat);
    hill.position.set(Math.cos(a) * r, h / 2 - 5, Math.sin(a) * r);
    hill.rotation.y = rng() * 6;
    root.add(hill);
  }
  // Rural pickup spots and a few cars parked by the highway.
  for (let i = 0; i < 8; i++) {
    const s = i % 2 ? 1 : -1, t = rng.range(-500, 500);
    if (i < 4) carSpots.push({ x: t, z: s * (HIGHWAY + HIGHWAY_W / 2 + 4), h: Math.PI / 2 });
    pickupSpots.push(new THREE.Vector3(s * (HIGHWAY + 30), 0, t));
  }

  const region = buildRegion({ root, mats, col, rng, tree, streetLight, building, BuilderSet, map, carSpots, pickupSpots, bctx: (B) => ({ B, col, map, rng, mats }) });

  root.add(trunks.done(), crowns.done(), poles.done(), lamps.done(), glows.done());

  return { root, chunks, col, mats, carSpots, pickupSpots, map, glowMat, lampMat, props, region };
}

// ---------- district generators ----------
const fac = (rng, kinds) => rng.pick(kinds) + rng.int(0, 2);

function building(ctx, x0, x1, z0, z1, h, mat, opts = {}) {
  const { B, col, map } = ctx;
  const y0 = CURB, y1 = CURB + h;
  B.get(mat).walls(x0, x1, y0, y1, z0, z1);
  B.get('roof').top(x0, x1, y1, z0, z1);
  if (opts.cornice !== false) { // cornice / parapet strip
    B.get('trim').walls(x0 - 0.25, x1 + 0.25, y1 - 0.2, y1 + 0.6, z0 - 0.25, z1 + 0.25, 4, 4);
    B.get('trim').top(x0 - 0.25, x1 + 0.25, y1 + 0.6, z0 - 0.25, z0 + 0.3, 4);
    B.get('trim').top(x0 - 0.25, x1 + 0.25, y1 + 0.6, z1 - 0.3, z1 + 0.25, 4);
  }
  // rooftop clutter: AC units, a stair hut, sometimes a water tank on legs
  const r = ctx.rng, w = x1 - x0, d = z1 - z0;
  if (w > 7 && d > 7 && opts.roofJunk !== false) {
    for (let k = r.int(1, 4); k > 0; k--) {
      const ax = r.range(x0 + 1.2, x1 - 2.4), az = r.range(z0 + 1.2, z1 - 2.2);
      B.get('tank').box(ax, ax + 1.1, y1, y1 + 0.9, az, az + 0.8, 4);
    }
    if (r() < 0.55) { const hx = r.range(x0 + 1, x1 - 4), hz = r.range(z0 + 1, z1 - 3.5); B.get('concrete').box(hx, hx + 3, y1, y1 + 2.6, hz, hz + 2.4, 4); }
    if (r() < 0.22 && h < 45) {
      const tx = r.range(x0 + 2.5, x1 - 2.5), tz = r.range(z0 + 2.5, z1 - 2.5);
      for (const [lx, lz] of [[-1, -1], [1, -1], [-1, 1], [1, 1]]) B.get('rust').box(tx + lx * 1.1 - 0.08, tx + lx * 1.1 + 0.08, y1, y1 + 3, tz + lz * 1.1 - 0.08, tz + lz * 1.1 + 0.08, 4);
      B.get('rust').geometry(ROOF_TANK, new THREE.Matrix4().makeTranslation(tx, y1 + 4.4, tz));
    }
  }
  col.addBox(x0, x1, z0, z1, y1);
  map.buildings.push({ x0, z0, x1, z1, h });
}
const ROOF_TANK = new THREE.CylinderGeometry(1.6, 1.6, 2.8, 14);

function shopSign(ctx, x, z, len, face) { // face: 'n','s','e','w' (street side)
  const [text, bg, fg] = ctx.rng.pick(SHOPS);
  const w = Math.min(len * 0.75, 9);
  const sign = new THREE.Mesh(new THREE.PlaneGeometry(w, w * 96 / 512), new THREE.MeshStandardMaterial({ map: signTexture(text, bg, fg), emissive: '#ffffff', emissiveMap: null, emissiveIntensity: 0.15 }));
  sign.material.emissiveMap = sign.material.map;
  ctx.mats.night.push(sign.material);
  const rot = { n: Math.PI, s: 0, e: Math.PI / 2, w: -Math.PI / 2 }[face];
  const off = 0.08;
  const dx = { e: off, w: -off }[face] || 0, dz = { s: off, n: -off }[face] || 0;
  sign.position.set(x + dx, CURB + 3.9, z + dz);
  sign.rotation.y = rot;
  ctx.signs.add(sign);
  // Awning below the sign.
  const a = new THREE.Mesh(new THREE.BoxGeometry(w, 0.12, 1.4), ctx.rng.pick(ctx.mats.awning));
  a.position.set(x + dx * 9, CURB + 3.1, z + dz * 9);
  a.rotation.y = rot; a.rotation.x = 0;
  a.castShadow = true;
  ctx.signs.add(a);
}

const DISTRICTS = {
  // Bank: a walk-in marble hall with a columned portico facing the north street, an office tower behind.
  bank(ctx) {
    const { B, col, ix0, ix1, iz0, iz1 } = ctx;
    B.get('plaza').top(ix0, ix1, CURB + 0.005, iz0, iz1, 8);
    const cx = (ix0 + ix1) / 2, H = 8, t = 0.5, y0 = CURB, y1 = CURB + H;
    const hx0 = cx - 14, hx1 = cx + 14, hz0 = iz0 + 8, hz1 = iz0 + 28;
    const wall = (a0, a1, b0, b1, ya = y0, yb = y1) => { B.get('stone').box(a0, a1, ya, yb, b0, b1, 4); if (ya < CURB + 2) col.addBox(a0, a1, b0, b1, yb); };
    wall(hx0, hx0 + t, hz0, hz1); wall(hx1 - t, hx1, hz0, hz1); wall(hx0, hx1, hz1 - t, hz1);
    wall(hx0, cx - 2.5, hz0, hz0 + t); wall(cx + 2.5, hx1, hz0, hz0 + t); wall(cx - 2.5, cx + 2.5, hz0, hz0 + t, y0 + 4.2, y1);
    // ceiling (faces down, also casts the roof shadow) and roof
    B.get('stone').quad([hx0, y1, hz0], [hx1, y1, hz0], [hx1, y1, hz1], [hx0, y1, hz1], [0, -1, 0], [[0, 0], [7, 0], [7, 5], [0, 5]]);
    B.get('roof').top(hx0, hx1, y1 + 0.02, hz0, hz1);
    B.get('marble').top(hx0 + t, hx1 - t, CURB + 0.012, hz0 + t, hz1 - t, 3);
    for (let x = hx0 + 4; x < hx1 - 2; x += 6) B.get('ceilLight').box(x - 1.2, x + 1.2, y1 - 0.12, y1 - 0.02, hz0 + 4, hz1 - 4, 4);
    // counter with brass trim, tellers stand behind it
    const cz = hz1 - 7;
    B.get('wood').box(hx0 + 3, hx1 - 3, y0, y0 + 1.1, cz, cz + 0.9, 2);
    B.get('brass').box(hx0 + 3, hx1 - 3, y0 + 1.1, y0 + 1.16, cz - 0.05, cz + 0.95, 2);
    col.addBox(hx0 + 3, hx1 - 3, cz, cz + 0.9, 1.1);
    // vault door on the back wall
    const vault = new THREE.CylinderGeometry(1.9, 1.9, 0.35, 28).rotateX(Math.PI / 2);
    B.get('tank').geometry(vault, new THREE.Matrix4().makeTranslation(cx, y0 + 2.4, hz1 - t - 0.17));
    B.get('brass').geometry(new THREE.CylinderGeometry(0.5, 0.5, 0.2, 16).rotateX(Math.PI / 2), new THREE.Matrix4().makeTranslation(cx, y0 + 2.4, hz1 - t - 0.4));
    // portico: steps, columns, entablature
    B.get('stone').box(cx - 11, cx + 11, CURB, CURB + 0.06, hz0 - 4.5, hz0, 3);
    for (let k = 0; k < 6; k++) {
      const x = cx - 10 + k * 4;
      B.get('stone').geometry(new THREE.CylinderGeometry(0.45, 0.52, H, 16), new THREE.Matrix4().makeTranslation(x, y0 + H / 2, hz0 - 3));
      col.addCircle(x, hz0 - 3, 0.52, H);
    }
    B.get('stone').box(cx - 11.5, cx + 11.5, y1, y1 + 1.4, hz0 - 4, hz0 + t, 4);
    for (const x of [-8, -4, 4, 8, -12.2, 12.2]) B.get('win').box(cx + x - 1.1, cx + x + 1.1, y0 + 1.2, y1 - 1.2, hz0 - 0.04, hz0 + 0.02, 2); // tall front windows
    B.get('stone').quad([cx - 11.5, y1, hz0 - 4], [cx + 11.5, y1, hz0 - 4], [cx + 11.5, y1, hz0], [cx - 11.5, y1, hz0], [0, -1, 0], [[0, 0], [6, 0], [6, 1], [0, 1]]);
    const sign = new THREE.Mesh(new THREE.PlaneGeometry(11, 11 * 96 / 512), new THREE.MeshStandardMaterial({ map: signTexture('БАНК', '#d9d2c3', '#2a2418'), roughness: 0.7 }));
    sign.position.set(cx, y1 + 0.7, hz0 - 4.02); sign.rotation.y = Math.PI;
    ctx.signs.add(sign);
    building(ctx, ix0 + 3, ix1 - 3, hz1 + 4, iz1 - 3, 46, 'office1');
    ctx.map.bank = { x0: hx0 + t, x1: hx1 - t, z0: hz0 + t, z1: hz1 - t, door: { x: cx, z: hz0 - 2 }, counterZ: cz,
      tellers: [-8, 0, 8].map((dx) => ({ x: cx + dx, z: cz + 2.2 })), guard: { x: hx0 + 3, z: hz0 + 3 } };
    ctx.pickupSpots.push(new THREE.Vector3(ix0 + 6, CURB, iz0 + 3));
  },

  downtown(ctx) {
    const { B, rng, ix0, ix1, iz0, iz1, bx, bz } = ctx;
    B.get('plaza').top(ix0, ix1, CURB + 0.005, iz0, iz1, 8);
    for (const t of [0.2, 0.8]) { ctx.prop('planter', ix0 + (ix1 - ix0) * t, iz0 - 0.6, 0.5); ctx.prop('planter', ix0 + (ix1 - ix0) * t, iz1 + 0.6, 0.5); }
    for (const t of [0.35, 0.65]) { ctx.prop('plant', ix0 + (ix1 - ix0) * t, iz0 - 0.5, 0.35); ctx.prop('plant', ix0 + (ix1 - ix0) * t, iz1 + 0.5, 0.35); }
    const centerBoost = 1.5 - Math.max(Math.abs(bx - 4.5), Math.abs(bz - 4.5)); // 0 or 1
    const split = rng() < 0.65;
    const subs = split
      ? [[ix0, (ix0 + ix1) / 2 - 2, iz0, (iz0 + iz1) / 2 - 2], [(ix0 + ix1) / 2 + 2, ix1, iz0, (iz0 + iz1) / 2 - 2],
        [ix0, (ix0 + ix1) / 2 - 2, (iz0 + iz1) / 2 + 2, iz1], [(ix0 + ix1) / 2 + 2, ix1, (iz0 + iz1) / 2 + 2, iz1]]
      : [[ix0 + 3, ix1 - 3, iz0 + 3, iz1 - 3]];
    for (const [a0, a1, b0, b1] of subs) {
      if (split && rng() < 0.15) { // small plaza with trees instead of a tower
        ctx.tree((a0 + a1) / 2 - 4, (b0 + b1) / 2); ctx.tree((a0 + a1) / 2 + 4, (b0 + b1) / 2);
        ctx.pickupSpots.push(new THREE.Vector3((a0 + a1) / 2, CURB, (b0 + b1) / 2 + 5));
        continue;
      }
      const w = a1 - a0, d = b1 - b0;
      const sw = w * rng.range(0.75, 0.95), sd = d * rng.range(0.75, 0.95);
      const cx = (a0 + a1) / 2, cz = (b0 + b1) / 2;
      let h = rng.range(35, 80) + centerBoost * rng.range(30, 110) + (split ? 0 : 30);
      const mat = fac(rng, ['glass', 'glass', 'office']);
      if (h > 70 && rng() < 0.6) { // podium + tower
        const ph = rng.range(10, 18);
        building(ctx, a0, a1, b0, b1, ph, fac(rng, ['office']));
        const tw = sw * 0.7, td = sd * 0.7;
        towerPart(ctx, cx - tw / 2, cx + tw / 2, cz - td / 2, cz + td / 2, ph, h, mat);
      } else {
        building(ctx, cx - sw / 2, cx + sw / 2, cz - sd / 2, cz + sd / 2, h, mat, { cornice: mat.startsWith('office') });
      }
    }
  },

  residential(ctx) {
    const { B, rng, ix0, ix1, iz0, iz1 } = ctx;
    const depth = rng.range(11, 14);
    B.get('lawn').top(ix0 + depth, ix1 - depth, CURB + 0.005, iz0 + depth, iz1 - depth, 6);
    const sides = [
      { face: 'n', a: ix0, b: ix1, fixed: [iz0, iz0 + depth], alongX: true },
      { face: 's', a: ix0, b: ix1, fixed: [iz1 - depth, iz1], alongX: true },
      { face: 'w', a: iz0 + depth, b: iz1 - depth, fixed: [ix0, ix0 + depth], alongX: false },
      { face: 'e', a: iz0 + depth, b: iz1 - depth, fixed: [ix1 - depth, ix1], alongX: false },
    ];
    for (const s of sides) {
      const gapAt = rng() < 0.6 ? rng.range(s.a + 12, s.b - 16) : null; // courtyard entrance / alley
      let p = s.a;
      while (s.b - p > 6) {
        let len = Math.min(rng.range(12, 24), s.b - p);
        if (s.b - p - len < 10) len = s.b - p;
        let q = p + len;
        if (gapAt !== null && p <= gapAt && q > gapAt) { q = gapAt; len = q - p; if (len < 4) { p = gapAt + 5; continue; } }
        const h = rng.int(3, 9) * 3.4 + 1;
        const mat = fac(rng, ['brick', 'plaster', 'pastel']);
        const [f0, f1] = s.fixed;
        if (s.alongX) building(ctx, p, q, f0, f1, h, mat); else building(ctx, f0, f1, p, q, h, mat);
        if (rng() < 0.4 && len > 8) {
          const mid = (p + q) / 2;
          if (s.face === 'n') shopSign(ctx, mid, f0, len, 'n');
          if (s.face === 's') shopSign(ctx, mid, f1, len, 's');
          if (s.face === 'w') shopSign(ctx, f0, mid, len, 'w');
          if (s.face === 'e') shopSign(ctx, f1, mid, len, 'e');
        }
        p = q === gapAt ? gapAt + 5 : q;
      }
    }
    const cx = (ix0 + ix1) / 2, cz = (iz0 + iz1) / 2;
    for (let i = 0; i < 4; i++) ctx.tree(cx + rng.range(-12, 12), cz + rng.range(-12, 12));
    ctx.pickupSpots.push(new THREE.Vector3(cx + rng.range(-8, 8), CURB, cz + rng.range(-8, 8)));
  },

  rich(ctx) {
    const { B, rng, ix0, ix1, iz0, iz1, col } = ctx;
    B.get('lawn').top(ix0, ix1, CURB + 0.005, iz0, iz1, 6);
    const mx = (ix0 + ix1) / 2, mz = (iz0 + iz1) / 2;
    for (const [a0, a1, b0, b1, front] of [[ix0, mx, iz0, mz, -1], [mx, ix1, iz0, mz, -1], [ix0, mx, mz, iz1, 1], [mx, ix1, mz, iz1, 1]]) {
      const cx = (a0 + a1) / 2, cz = (b0 + b1) / 2;
      const w = rng.range(13, 17), d = rng.range(9, 12);
      const vx = cx + rng.range(-2, 2), vz = cz - front * 3;
      building(ctx, vx - w / 2, vx + w / 2, vz - d / 2, vz + d / 2, rng.range(6.5, 8), 'villa' + rng.int(0, 2));
      const wx = vx + (rng() < 0.5 ? -1 : 1) * (w / 2 + 3.5);
      building(ctx, wx - 3.5, wx + 3.5, vz - d / 2, vz - d / 2 + 7, 3.8, 'villa' + rng.int(0, 2));
      // pool in the front garden
      const pz = vz + front * (d / 2 + 4.5);
      B.get('plaza').top(vx - 5.5, vx + 5.5, CURB + 0.01, pz - 2.8, pz + 2.8, 4);
      B.get('pool').top(vx - 4.5, vx + 4.5, CURB + 0.02, pz - 2, pz + 2, 4);
      // hedges along the lot's street edge, with a driveway gap
      const hz = front < 0 ? b0 + 0.6 : b1 - 0.6;
      for (const [h0, h1] of [[a0 + 0.5, cx - 3], [cx + 3, a1 - 0.5]]) {
        B.get('hedge').box(h0, h1, CURB, CURB + 1.3, hz - 0.5, hz + 0.5, 2);
        col.addBox(h0, h1, hz - 0.5, hz + 0.5, CURB + 1.3);
      }
      ctx.tree(a0 + 3, b0 + 3); ctx.tree(a1 - 3, b1 - 3);
      if (rng() < 0.5) ctx.carSpots.push({ x: cx, z: hz - front * 3.5, h: front < 0 ? 0 : Math.PI, rich: true });
    }
    ctx.pickupSpots.push(new THREE.Vector3(mx, CURB, mz));
  },

  industrial(ctx) {
    const { B, rng, ix0, ix1, iz0, iz1, col } = ctx;
    B.get('concrete').top(ix0, ix1, CURB + 0.005, iz0, iz1, 8);
    // Warehouse along the back half.
    const wz1 = iz0 + rng.range(30, 38);
    building(ctx, ix0 + 2, ix1 - rng.range(2, 18), iz0 + 2, wz1, rng.range(9, 14), 'metal' + rng.int(0, 2), { cornice: false });
    // Tanks.
    const tankGeo = new THREE.CylinderGeometry(1, 1, 1, 20);
    const m = new THREE.Matrix4();
    const nT = rng.int(1, 3);
    for (let i = 0; i < nT; i++) {
      const r = rng.range(3.5, 5.5), h = rng.range(8, 14), x = ix0 + 8 + i * 13, z = iz1 - 9;
      B.get('tank').geometry(tankGeo, m.compose(new THREE.Vector3(x, CURB + h / 2, z), new THREE.Quaternion(), new THREE.Vector3(r, h, r)));
      col.addCircle(x, z, r, h);
      ctx.map.buildings.push({ x0: x - r, z0: z - r, x1: x + r, z1: z + r, h });
    }
    if (rng() < 0.6) { // chimney
      const x = ix1 - 6, z = iz1 - 6;
      B.get('rust').geometry(new THREE.CylinderGeometry(1, 1.6, 42, 12), m.compose(new THREE.Vector3(x, CURB + 21, z), new THREE.Quaternion(), new THREE.Vector3(1, 1, 1)));
      col.addCircle(x, z, 1.6, 42);
    }
    // Container stacks.
    const cMats = ['contRed', 'contBlue', 'contGreen'];
    for (let i = 0; i < 5; i++) {
      const x = ix1 - 24 + (i % 2) * 3, z = wz1 + 6 + i * 3;
      const levels = rng.int(1, 2);
      for (let l = 0; l < levels; l++) B.get(rng.pick(cMats)).box(x - 3, x + 3, CURB + l * 2.6, CURB + (l + 1) * 2.6, z - 1.2, z + 1.2, 3);
      col.addBox(x - 3, x + 3, z - 1.2, z + 1.2, CURB + levels * 2.6);
    }
    ctx.pickupSpots.push(new THREE.Vector3(ix0 + 6, CURB, wz1 + 6));
    ctx.carSpots.push({ x: (ix0 + ix1) / 2 - 8, z: wz1 + 10, h: Math.PI / 2 });
  },

  park(ctx) {
    const { B, rng, ix0, ix1, iz0, iz1 } = ctx;
    const x0 = ix0 - 4, x1 = ix1 + 4, z0 = iz0 - 4, z1 = iz1 + 4;
    B.get('grass').top(x0 + 2, x1 - 2, CURB + 0.005, z0 + 2, z1 - 2, 6);
    const cx = (x0 + x1) / 2, cz = (z0 + z1) / 2;
    B.get('path').top(x0 + 2, x1 - 2, CURB + 0.01, cz - 2, cz + 2, 4);
    B.get('path').top(cx - 2, cx + 2, CURB + 0.011, z0 + 2, z1 - 2, 4);
    for (let t = x0 + 8; t < x1 - 6; t += 14) { ctx.prop('parkLamp', t, cz + 2.6, 0.15); ctx.prop('parkLamp', cx + 2.6, t - x0 + z0, 0.15); }
    for (let t = x0 + 15; t < x1 - 10; t += 14) { ctx.prop('bench', t, cz - 2.8, 0.6, 0); ctx.prop('bench', cx - 2.8, t - x0 + z0, 0.6, Math.PI / 2); }
    for (const [dx, dz] of [[-6, -6], [-9, -9], [6, 6], [9, 9]]) ctx.prop('cafe', cx + dx, cz + dz, 1.1, rng() * 6);
    const px = cx + 17, pz = cz - 17;
    const pond = new THREE.CircleGeometry(11, 32).rotateX(-Math.PI / 2);
    B.get('water').geometry(pond, new THREE.Matrix4().makeTranslation(px, CURB + 0.02, pz));
    ctx.map.water.push({ x: px, z: pz, r: 11 });
    for (let i = 0; i < 34; i++) {
      const x = rng.range(x0 + 5, x1 - 5), z = rng.range(z0 + 5, z1 - 5);
      if (Math.abs(x - cx) < 4 || Math.abs(z - cz) < 4 || Math.hypot(x - px, z - pz) < 13) continue;
      ctx.tree(x, z);
    }
    ctx.pickupSpots.push(new THREE.Vector3(cx - 15, CURB, cz + 15), new THREE.Vector3(cx + 6, CURB, cz + 20));
  },

  gas(ctx) {
    const { B, rng, ix0, ix1, iz0, iz1, col } = ctx;
    B.get('asphalt').top(ix0 - 4, ix1 + 4, CURB + 0.005, iz0 - 4, iz1 + 4, 8);
    const cx = (ix0 + ix1) / 2, cz = (iz0 + iz1) / 2 - 4;
    B.get('canopy').box(cx - 12, cx + 12, CURB + 5.2, CURB + 6, cz - 7, cz + 7, 4);
    B.get('red').walls(cx - 12.05, cx + 12.05, CURB + 5.5, CURB + 6.05, cz - 7.05, cz + 7.05, 4, 4);
    for (const [x, z] of [[-9, -4], [9, -4], [-9, 4], [9, 4]]) {
      B.get('trim').box(cx + x - 0.3, cx + x + 0.3, CURB, CURB + 5.2, cz + z - 0.3, cz + z + 0.3, 2);
      col.addBox(cx + x - 0.3, cx + x + 0.3, cz + z - 0.3, cz + z + 0.3, 5);
    }
    for (const x of [-4.5, 0, 4.5]) {
      B.get('red').box(cx + x - 0.5, cx + x + 0.5, CURB, CURB + 1.7, cz - 0.4, cz + 0.4, 2);
      col.addBox(cx + x - 0.5, cx + x + 0.5, cz - 0.4, cz + 0.4, 1.7);
    }
    building(ctx, cx - 9, cx + 9, iz1 - 11, iz1 - 1, 4.5, 'plaster' + rng.int(0, 2));
    shopSign(ctx, cx, iz1 - 11, 14, 'n');
    ctx.carSpots.push({ x: cx - 2.2, z: cz, h: Math.PI / 2 }, { x: cx + 14, z: iz1 - 6, h: 0 });
    ctx.pickupSpots.push(new THREE.Vector3(cx - 12, CURB, iz1 - 4));
  },

  parking(ctx) {
    const { B, rng, ix0, ix1, iz0, iz1, col } = ctx;
    B.get('asphalt').top(ix0 - 2, ix1 + 2, CURB + 0.005, iz0 - 2, iz1 + 2, 8);
    const rows = [iz0 + 6, iz0 + 22, iz1 - 22, iz1 - 6];
    rows.forEach((rz, ri) => {
      for (let x = ix0 + 4; x < ix1 - 3; x += 3.2) {
        B.get('paint').top(x - 0.06, x + 0.06, CURB + 0.012, rz - 2.6, rz + 2.6, 1);
        if (rng() < 0.2 && x + 1.6 < ix1 - 3) ctx.carSpots.push({ x: x + 1.6, z: rz, h: ri % 2 ? Math.PI : 0, lot: true });
      }
    });
    B.get('plaster0').walls(ix1 - 6, ix1 - 2, CURB, CURB + 3, iz0 + 12, iz0 + 15);
    B.get('roof').top(ix1 - 6, ix1 - 2, CURB + 3, iz0 + 12, iz0 + 15);
    col.addBox(ix1 - 6, ix1 - 2, iz0 + 12, iz0 + 15, 3);
    ctx.pickupSpots.push(new THREE.Vector3((ix0 + ix1) / 2, CURB, (iz0 + iz1) / 2));
  },
};

function towerPart(ctx, x0, x1, z0, z1, base, top, mat) {
  const { B, col, map, rng } = ctx;
  B.get(mat).walls(x0, x1, CURB + base, CURB + top, z0, z1);
  B.get('roof').top(x0, x1, CURB + top, z0, z1);
  // rooftop mechanical block and an antenna on the tallest ones
  const mx = (x0 + x1) / 2, mz = (z0 + z1) / 2, mw = (x1 - x0) * 0.3, md = (z1 - z0) * 0.3;
  B.get('concrete').box(mx - mw, mx + mw, CURB + top, CURB + top + 4, mz - md, mz + md, 4);
  if (top > 130) {
    const ah = CURB + top + 4 + rng.range(10, 25);
    B.get('tank').box(mx - 0.3, mx + 0.3, CURB + top + 4, ah, mz - 0.3, mz + 0.3, 2);
    B.get('beacon').box(mx - 0.4, mx + 0.4, ah, ah + 0.6, mz - 0.4, mz + 0.4, 1);
  }
  for (const [cx, cz] of [[x0, z0], [x1, z0], [x0, z1], [x1, z1]]) if (top > 60) B.get('beacon').box(cx - 0.3, cx + 0.3, CURB + top, CURB + top + 0.5, cz - 0.3, cz + 0.3, 1);
  col.addBox(x0, x1, z0, z1, CURB + top);
  map.buildings.push({ x0, z0, x1, z1, h: top });
}
