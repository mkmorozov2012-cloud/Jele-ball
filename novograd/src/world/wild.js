import * as THREE from 'three';
import { photos } from './textures.js';

// The wild lands around the city: forested hills to the north, west and east, mountains towards the map
// edge, one long forest road. Heights live in a grid that matches the terrain mesh vertex for vertex.
export const WORLD = 10000;          // terrain side, metres
export const SEG = 500;              // terrain segments per side (20 m)
const STEP = WORLD / SEG, H0 = -WORLD / 2, NV = SEG + 1;

const clamp = (v, a, b) => Math.max(a, Math.min(b, v));
const ss = (e0, e1, v) => { const t = clamp((v - e0) / (e1 - e0), 0, 1); return t * t * (3 - 2 * t); };
const hash = (i, j) => { let h = Math.imul(i, 374761393) + Math.imul(j, 668265263) | 0; h = Math.imul(h ^ (h >>> 13), 1274126177); return ((h ^ (h >>> 16)) >>> 0) / 4294967296; };
function vnoise(x, z) {
  const i = Math.floor(x), j = Math.floor(z), fx = x - i, fz = z - j, u = fx * fx * (3 - 2 * fx), v = fz * fz * (3 - 2 * fz);
  const a = hash(i, j), b = hash(i + 1, j), c = hash(i, j + 1), d = hash(i + 1, j + 1);
  return a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v;
}
export function fbm(x, z, f = 1 / 700, oct = 5) {
  let s = 0, a = 1, n = 0;
  for (let k = 0; k < oct; k++) { s += a * vnoise(x * f + k * 17.3, z * f - k * 31.7); n += a; a *= 0.5; f *= 2.07; }
  return s / n;
}

// 0 near the city / coast, 1 in the wild.
export function wildMask(x, z) {
  const side = ss(700, 400, z);
  return Math.max(ss(-1320, -1600, z), ss(-1330, -1600, x) * side, ss(1420, 1650, x) * side);
}

// Forest road: from the ring highway's north side up the valleys to a lodge at the far north.
const ROAD_PTS = [[0, -634], [0, -700], [70, -900], [95, -1250], [40, -1600], [-180, -2100], [-60, -2600], [250, -3100], [150, -3600], [-200, -4100], [-160, -4420]];
export const ROAD_W = 12;
export const LODGE = { x: -160, z: -4470 };
const curve = new THREE.CatmullRomCurve3(ROAD_PTS.map(([x, z]) => new THREE.Vector3(x, 0, z)));
export const ROAD = curve.getSpacedPoints(Math.round(curve.getLength() / 6)).map((p) => ({ x: p.x, z: p.z }));

const RCELL = 200, rgrid = new Map();
ROAD.forEach((p, i) => { const k = `${Math.floor(p.x / RCELL)},${Math.floor(p.z / RCELL)}`; (rgrid.get(k) || rgrid.set(k, []).get(k)).push(i); });
export function roadDist(x, z) {
  let best = 1e9;
  const cx = Math.floor(x / RCELL), cz = Math.floor(z / RCELL);
  for (let i = -1; i <= 1; i++) for (let j = -1; j <= 1; j++) {
    const l = rgrid.get(`${cx + i},${cz + j}`);
    if (l) for (const k of l) { const p = ROAD[k], d = (p.x - x) ** 2 + (p.z - z) ** 2; if (d < best) best = d; }
  }
  return Math.sqrt(best);
}

// Raw hill height (before the road valley), metres.
function hillRaw(x, z) {
  const m = wildMask(x, z);
  if (m <= 0) return 0;
  let h = 4 + Math.pow(fbm(x, z), 1.7) * 150;
  const mount = Math.max(ss(-2600, -4300, z), ss(2500, 4300, Math.abs(x)) * 0.9);
  if (mount > 0) h += mount * Math.pow(fbm(x + 913, z - 377, 1 / 450, 5), 1.4) * 420;
  return h * m;
}

// Height grid, built once at load: identical to the terrain mesh vertices.
const HILL = new Float32Array(NV * NV);
for (let iz = 0; iz < NV; iz++) for (let ix = 0; ix < NV; ix++) {
  const x = H0 + ix * STEP, z = H0 + iz * STEP;
  const raw = hillRaw(x, z);
  HILL[iz * NV + ix] = raw > 0 ? raw * ss(30, 320, roadDist(x, z)) : 0;
}

// Hill height at any point, interpolated on the same triangles as the mesh.
export function hillY(x, z) {
  const gx = (x - H0) / STEP, gz = (z - H0) / STEP;
  if (gx < 0 || gz < 0 || gx >= SEG || gz >= SEG) return 0;
  const ix = Math.floor(gx), iz = Math.floor(gz), fx = gx - ix, fz = gz - iz, i = iz * NV + ix;
  const a = HILL[i], b = HILL[i + NV], c = HILL[i + NV + 1], d = HILL[i + 1];
  if (a === 0 && b === 0 && c === 0 && d === 0) return 0;
  return fx + fz < 1 ? a + (d - a) * fx + (b - a) * fz : c + (b - c) * (1 - fx) + (d - c) * (1 - fz);
}

export function wildDistrict(x, z) {
  if (wildMask(x, z) < 0.5) return null;
  if (roadDist(x, z) < 10) return 'forestroad';
  if (Math.hypot(x - LODGE.x, z - LODGE.z) < 90) return 'lodge';
  return hillY(x, z) > 170 ? 'mountains' : 'forest';
}

// ------------------------------------------------------------------------------------------------
const TILE = 250;
// atlas variants: [u index, width, height] (three firs and a broadleaf, see tools/blender/tree_impostors.py)
const VARIANTS = [[0, 9.47, 18.94], [1, 9.47, 18.94], [2, 9.47, 18.94], [3, 6.8, 13.6]];

function forestMaterials() {
  const tex = photos.forest ? new THREE.Texture(photos.forest) : null;
  if (tex) { tex.colorSpace = THREE.SRGBColorSpace; tex.anisotropy = 4; tex.needsUpdate = true; }
  const patch = (sh) => {
    sh.vertexShader = sh.vertexShader.replace('#include <common>', '#include <common>\nattribute float aVar;')
      .replace('#include <uv_vertex>', '#include <uv_vertex>\n#ifdef USE_MAP\nvMapUv.x = (vMapUv.x + aVar) * 0.25;\n#endif');
  };
  const mat = new THREE.MeshStandardMaterial({ map: tex, alphaTest: 0.42, roughness: 1, color: '#d8e0d0' });
  mat.onBeforeCompile = patch; mat.customProgramCacheKey = () => 'forest-impostor';
  const depth = new THREE.MeshDepthMaterial({ depthPacking: THREE.RGBADepthPacking, map: tex, alphaTest: 0.42 });
  depth.onBeforeCompile = patch; depth.customProgramCacheKey = () => 'forest-impostor-depth';
  return { mat, depth };
}

// Two crossed unit quads standing on y = 0, each face drawn both ways, normals up so every side lights like foliage.
function crossGeo() {
  const g = new THREE.BufferGeometry();
  const p = [], uv = [], idx = [];
  for (const [ax, az] of [[1, 0], [0, 1]]) {
    const b = p.length / 3;
    p.push(-0.5 * ax, 0, -0.5 * az, 0.5 * ax, 0, 0.5 * az, 0.5 * ax, 1, 0.5 * az, -0.5 * ax, 1, -0.5 * az);
    uv.push(0, 0, 1, 0, 1, 1, 0, 1);
    idx.push(b, b + 1, b + 2, b, b + 2, b + 3, b, b + 2, b + 1, b, b + 3, b + 2); // both windings: no flipped (dark) back faces
  }
  g.setAttribute('position', new THREE.Float32BufferAttribute(p, 3));
  g.setAttribute('normal', new THREE.Float32BufferAttribute(new Array(p.length / 3).fill([0, 1, 0]).flat(), 3));
  g.setAttribute('uv', new THREE.Float32BufferAttribute(uv, 2));
  g.setIndex(idx);
  return g;
}

// ctx: { root, mats, col, rng, groundY, map, carSpots, pickupSpots, building, BuilderSet, bctx }
export function buildWild(ctx) {
  const { root, mats, col, rng, groundY } = ctx;
  // ----- forest: impostor trees in 250 m tiles, culled by distance -----
  const { mat, depth } = forestMaterials();
  const base = crossGeo();
  const tiles = [];
  const m4 = new THREE.Matrix4(), q = new THREE.Quaternion(), up = new THREE.Vector3(0, 1, 0), s = new THREE.Vector3(), t = new THREE.Vector3();
  for (let tz = H0; tz < -H0; tz += TILE) for (let tx = H0; tx < -H0; tx += TILE) {
    const cm = Math.max(wildMask(tx, tz), wildMask(tx + TILE, tz), wildMask(tx, tz + TILE), wildMask(tx + TILE, tz + TILE));
    if (cm < 0.02) continue;
    const mats4 = [], vars = [];
    for (let k = 0; k < 520; k++) {
      const x = tx + rng() * TILE, z = tz + rng() * TILE, m = wildMask(x, z);
      if (rng() > m || fbm(x + 55, z - 77, 1 / 260, 3) < 0.33) continue;   // meadows and clearings
      const h = hillY(x, z);
      if (h > 330 || roadDist(x, z) < 13 || Math.hypot(x - LODGE.x, z - LODGE.z) < 70) continue;
      const v = rng() < 0.75 ? rng.int(0, 2) : 3, [, w, hh] = VARIANTS[v], sc = rng.range(0.7, 1.25) * (h > 220 ? 0.7 : 1);
      m4.compose(t.set(x, groundY(x, z) - 0.25, z), q.setFromAxisAngle(up, rng() * 6.28), s.set(w * sc, hh * sc, w * sc));
      mats4.push(m4.clone()); vars.push(v);
      col.addCircle(x, z, 0.35 * sc, 8);
    }
    if (!mats4.length) continue;
    const g = base.clone();
    g.setAttribute('aVar', new THREE.InstancedBufferAttribute(new Float32Array(vars), 1));
    const mesh = new THREE.InstancedMesh(g, mat, mats4.length);
    mats4.forEach((m, i) => mesh.setMatrixAt(i, m));
    mesh.customDepthMaterial = depth;
    mesh.castShadow = true; mesh.receiveShadow = true;
    mesh.computeBoundingSphere();
    mesh.visible = false; mesh.userData.noAO = true;
    root.add(mesh);
    tiles.push({ mesh, x: tx + TILE / 2, z: tz + TILE / 2 });
  }

  // ----- forest road: a ribbon on the valley floor -----
  {
    const p = [], uv = [], idx = [];
    let dist = 0;
    for (let i = 0; i < ROAD.length; i++) {
      const a = ROAD[Math.max(0, i - 1)], b = ROAD[Math.min(ROAD.length - 1, i + 1)];
      const dx = b.x - a.x, dz = b.z - a.z, l = Math.hypot(dx, dz) || 1, nx = -dz / l, nz = dx / l;
      if (i) dist += Math.hypot(ROAD[i].x - ROAD[i - 1].x, ROAD[i].z - ROAD[i - 1].z);
      const c = ROAD[i];
      for (const sd of [-1, 1]) { const x = c.x + nx * sd * ROAD_W / 2, z = c.z + nz * sd * ROAD_W / 2; p.push(x, groundY(x, z) + 0.012, z); uv.push(sd < 0 ? 0 : 1, dist / 8); }
      if (i) { const k = i * 2; idx.push(k - 2, k, k - 1, k - 1, k, k + 1); }
    }
    const g = new THREE.BufferGeometry();
    g.setAttribute('position', new THREE.Float32BufferAttribute(p, 3));
    g.setAttribute('uv', new THREE.Float32BufferAttribute(uv, 2));
    g.setIndex(idx); g.computeVertexNormals();
    const road = new THREE.Mesh(g, mats.road); road.receiveShadow = true; root.add(road);
  }

  // ----- lodge at the road's end: wooden cabins around a clearing -----
  {
    const B = new ctx.BuilderSet(), bc = ctx.bctx(B);
    for (let k = 0; k < 6; k++) {
      const a = (k / 6) * Math.PI * 2 + 0.4, r = 42, x = LODGE.x + Math.cos(a) * r, z = LODGE.z + Math.sin(a) * r;
      const y = groundY(x, z);
      B.get('wood').box(x - 4, x + 4, y, y + 3.2, z - 3, z + 3, 3);
      B.get('roof').geometry(new THREE.ConeGeometry(6, 2.4, 4).rotateY(Math.PI / 4).scale(1, 1, 0.78), new THREE.Matrix4().makeTranslation(x, y + 4.4, z));
      col.addBox(x - 4, x + 4, z - 3, z + 3, y + 3.2);
      bc.map.buildings.push({ x0: x - 4, z0: z - 3, x1: x + 4, z1: z + 3, h: 4 });
    }
    B.flush(mats, root);
    ctx.carSpots.push({ x: LODGE.x + 8, z: LODGE.z + 4, h: 0 });
    ctx.pickupSpots.push(new THREE.Vector3(LODGE.x, groundY(LODGE.x, LODGE.z), LODGE.z));
  }

  // keep the player inside the map
  const E = -H0 - 40;
  col.addBox(-E - 20, -E, -E, E, 1e4); col.addBox(E, E + 20, -E, E, 1e4);
  col.addBox(-E, E, -E - 20, -E, 1e4); col.addBox(-E, E, E, E + 20, 1e4);

  let far = 900;
  return {
    tiles,
    setFar(f) { far = f; },
    update(cam) {
      const r = far + TILE * 0.71;
      for (const T of tiles) T.mesh.visible = (T.x - cam.x) ** 2 + (T.z - cam.z) ** 2 < r * r;
    },
  };
}

// Minimap: forest tint, mountains shading and the road.
export function drawWild(g, X, PPM) {
  const c = 50;
  for (let z = H0; z < -H0; z += c) for (let x = H0; x < -H0; x += c) {
    const m = wildMask(x + c / 2, z + c / 2);
    if (m < 0.3) continue;
    const h = hillY(x + c / 2, z + c / 2), k = clamp(h / 400, 0, 1);
    g.fillStyle = h > 330 ? '#8d8f86' : `rgb(${Math.round(38 + k * 70)},${Math.round(66 + k * 40)},${Math.round(36 + k * 50)})`;
    g.fillRect(X(x), X(z), c * PPM + 1, c * PPM + 1);
  }
  g.strokeStyle = '#a49a86'; g.lineWidth = Math.max(2, ROAD_W * PPM); g.beginPath();
  ROAD.forEach((p, i) => (i ? g.lineTo(X(p.x), X(p.z)) : g.moveTo(X(p.x), X(p.z))));
  g.stroke();
}
