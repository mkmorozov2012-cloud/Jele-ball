import * as THREE from 'three';
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';

// Blender-made models (tools/blender/make_cars.py). Falls back to the extruded models below if missing.
const gltfCache = {}, lodCache = {};
export async function loadCarModels() {
  const loader = new GLTFLoader();
  await Promise.all(Object.keys(CAR_TYPES).map(async (k) => {
    try { gltfCache[k] = (await loader.loadAsync(`${import.meta.env.BASE_URL}assets/cars/${k}.glb`)).scene; } catch { /* fallback */ }
    try { lodCache[k] = (await loader.loadAsync(`${import.meta.env.BASE_URL}assets/cars/${k}_lod.glb`)).scene; } catch { /* no LOD */ }
  }));
}
const gltfPaint = new Map();

function createFromGltf(src, typeKey, color) {
  const group = new THREE.Group(), body = new THREE.Group();
  group.add(body);
  const head = findMat(src, 'Head').clone();
  const tail = findMat(src, 'Tail').clone();
  const key = typeKey + color;
  if (!gltfPaint.has(key)) { // clear-coated paint: sharp env reflections over a softer base
    const b = findMat(src, 'Paint');
    gltfPaint.set(key, new THREE.MeshPhysicalMaterial({ name: 'Paint', color, metalness: Math.min(0.6, b.metalness ?? 0.4), roughness: Math.max(0.3, b.roughness ?? 0.35), clearcoat: 1, clearcoatRoughness: 0.04 }));
  }
  const paintMat = gltfPaint.get(key);
  let bar = null;
  const wheels = [];
  const remap = (o) => o.traverse((m) => {
    if (!m.isMesh) return;
    m.castShadow = m.receiveShadow = true;
    const n = m.material.name;
    if (n === 'Paint') m.material = paintMat;
    else if (n === 'Head') m.material = head;
    else if (n === 'Tail') m.material = tail;
    else if (n === 'Siren_Red' || n === 'Siren_Blue') {
      bar = bar || {};
      const k = n === 'Siren_Red' ? 'red' : 'blue';
      if (!bar[k]) { bar[k] = m.material.clone(); bar[k].emissiveIntensity = 0; }
      m.material = bar[k];
    }
  });
  for (const child of src.children) {
    if (child.name.startsWith('Wheel_')) {
      const pivot = new THREE.Group(); pivot.position.copy(child.position);
      const spin = child.clone(); spin.position.set(0, 0, 0);
      remap(spin); pivot.add(spin); group.add(pivot);
      wheels.push({ pivot, spin, front: child.name[6] === 'F' });
    } else {
      const c = child.clone(); remap(c); body.add(c);
    }
  }
  // Decimated single-mesh copy shown at distance (tools/blender/make_car_lods.py).
  let lod = null;
  if (lodCache[typeKey]) { lod = lodCache[typeKey].clone(); remap(lod); lod.traverse((m) => { m.castShadow = false; }); lod.visible = false; group.add(lod); }
  return { group, body, wheels, lod, lights: { head, tail, bar } };
}

function findMat(root, name) {
  let found = null;
  root.traverse((m) => { if (!found && m.isMesh && m.material.name === name) found = m.material; });
  return found || new THREE.MeshStandardMaterial({ name });
}

// 10 original vehicles. Units: metres, m/s, m/s^2, kg. Price null = not for sale.
export const CAR_TYPES = {
  vesta:  { name: 'Vesta Compact', style: 'hatch',  L: 3.9, W: 1.72, H: 1.48, wheelR: 0.31, maxSpeed: 44, accel: 7,   brake: 11, grip: 7,   steer: 0.62, mass: 1000, price: 8000,   colors: ['#c0392b', '#ecf0f1', '#2c3e50', '#16a085', '#7f8c8d'] },
  orion:  { name: 'Orion Sedan',   style: 'sedan',  L: 4.7, W: 1.82, H: 1.45, wheelR: 0.33, maxSpeed: 52, accel: 8,   brake: 12, grip: 7.5, steer: 0.56, mass: 1400, price: 18000,  colors: ['#1f2a36', '#bdc3c7', '#7b2d26', '#f4f4f0', '#2e4a62'] },
  taxi:   { name: 'Taxi Novograd', style: 'sedan',  L: 4.7, W: 1.82, H: 1.45, wheelR: 0.33, maxSpeed: 48, accel: 7.5, brake: 12, grip: 7.5, steer: 0.56, mass: 1400, price: 16000,  colors: ['#f2c200'], taxi: true },
  strela: { name: 'Strela GT',     style: 'sport',  L: 4.4, W: 1.88, H: 1.3,  wheelR: 0.33, maxSpeed: 68, accel: 12,  brake: 15, grip: 9,   steer: 0.5,  mass: 1300, price: 65000,  colors: ['#d35400', '#1a1a1a', '#e6e6e6', '#27ae60', '#2980b9'] },
  bizon:  { name: 'Bizon Muscle',  style: 'muscle', L: 4.9, W: 1.92, H: 1.32, wheelR: 0.35, maxSpeed: 64, accel: 11.5,brake: 12, grip: 6,   steer: 0.52, mass: 1650, price: 42000,  colors: ['#111111', '#8e1b1b', '#e5b80b', '#1b3d8e'] },
  taiga:  { name: 'Taiga SUV',     style: 'suv',    L: 4.8, W: 1.96, H: 1.8,  wheelR: 0.39, maxSpeed: 50, accel: 7.5, brake: 11, grip: 7,   steer: 0.55, mass: 2100, price: 35000,  colors: ['#2f3e2e', '#ecf0f1', '#34495e', '#5d4037'] },
  gruz:   { name: 'Gruz Pickup',   style: 'pickup', L: 5.3, W: 1.96, H: 1.85, wheelR: 0.4,  maxSpeed: 46, accel: 7,   brake: 10, grip: 6.5, steer: 0.52, mass: 2200, price: 22000,  colors: ['#a04000', '#566573', '#f0f3f4', '#1e8449'] },
  volna:  { name: 'Volna Van',     style: 'van',    L: 5.0, W: 1.96, H: 2.15, wheelR: 0.35, maxSpeed: 40, accel: 5.5, brake: 9,  grip: 6,   steer: 0.55, mass: 2400, price: 15000,  colors: ['#f4f6f6', '#2471a3', '#7d6608'] },
  komet:  { name: 'Komet Hyper',   style: 'hyper',  L: 4.6, W: 2.0,  H: 1.18, wheelR: 0.33, maxSpeed: 85, accel: 16,  brake: 18, grip: 10.5,steer: 0.48, mass: 1350, price: 250000, colors: ['#8e44ad', '#f1c40f', '#c0392b', '#ecf0f1', '#00a8a8'] },
  patrol: { name: 'Patrol NPD',    style: 'sedan',  L: 4.8, W: 1.86, H: 1.47, wheelR: 0.34, maxSpeed: 60, accel: 10,  brake: 14, grip: 8,   steer: 0.55, mass: 1500, price: null,   colors: ['#f4f4f4'], police: true },
};

// Side-profile key points as fractions of length (from the rear, 0..1).
const PROFILE = {
  hatch:  { belt: 0.62, wind: 0.62, roofF: 0.46, roofB: 0.08, rear: 0.0,  clear: 0.17 },
  sedan:  { belt: 0.6,  wind: 0.66, roofF: 0.52, roofB: 0.27, rear: 0.17, clear: 0.17 },
  sport:  { belt: 0.58, wind: 0.62, roofF: 0.48, roofB: 0.3,  rear: 0.12, clear: 0.12 },
  muscle: { belt: 0.6,  wind: 0.6,  roofF: 0.48, roofB: 0.3,  rear: 0.18, clear: 0.15 },
  suv:    { belt: 0.58, wind: 0.7,  roofF: 0.6,  roofB: 0.05, rear: 0.0,  clear: 0.24 },
  pickup: { belt: 0.58, wind: 0.68, roofF: 0.6,  roofB: 0.42, rear: 0.4,  clear: 0.26 },
  van:    { belt: 0.5,  wind: 0.82, roofF: 0.74, roofB: 0.02, rear: 0.0,  clear: 0.2  },
  hyper:  { belt: 0.62, wind: 0.6,  roofF: 0.45, roofB: 0.3,  rear: 0.08, clear: 0.1  },
};

const geoCache = new Map();
const glassMat = new THREE.MeshStandardMaterial({ color: '#141a22', roughness: 0.05, metalness: 0.9 });
const tireMat = new THREE.MeshStandardMaterial({ color: '#1a1a1a', roughness: 0.9 });
const rimMat = new THREE.MeshStandardMaterial({ color: '#c8cdd2', roughness: 0.25, metalness: 0.9 });
const darkMat = new THREE.MeshStandardMaterial({ color: '#202224', roughness: 0.7 });
const chromeMat = new THREE.MeshStandardMaterial({ color: '#dddddd', roughness: 0.15, metalness: 1 });
const paintCache = new Map();

function paint(color) {
  if (!paintCache.has(color)) paintCache.set(color, new THREE.MeshPhysicalMaterial({ color, metalness: 0.45, roughness: 0.32, clearcoat: 1, clearcoatRoughness: 0.08 }));
  return paintCache.get(color);
}

function extrudeProfile(points, width, bevel = 0.06) {
  const s = new THREE.Shape();
  points.forEach(([x, y, arc], i) => {
    if (arc) s.absarc(arc[0], arc[1], arc[2], Math.PI, 0, true);
    else if (i === 0) s.moveTo(x, y); else s.lineTo(x, y);
  });
  const g = new THREE.ExtrudeGeometry(s, { depth: width - bevel * 2, bevelEnabled: true, bevelThickness: bevel, bevelSize: bevel * 0.8, bevelSegments: 3, curveSegments: 10 });
  g.translate(0, 0, -(width - bevel * 2) / 2);
  g.rotateY(-Math.PI / 2); // profile x (length) -> world +z (forward)
  g.computeVertexNormals();
  return g;
}

function buildGeometries(key, t) {
  const p = PROFILE[t.style];
  const L = t.L, H = t.H, r = t.wheelR;
  const X = (f) => -L / 2 + f * L; // fraction from rear -> local coordinate
  const belt = Math.max(H * p.belt, 2 * r + 0.2), clear = p.clear + 0.1;
  const wb = L * 0.3; // half wheelbase
  const wf = wb + L * 0.02, wr = -wb + L * 0.01;
  const arc = r + 0.07;
  const lowerPts = [
    [X(0), clear + 0.12], [X(0.02), clear],
    [wr - arc, clear], [0, 0, [wr, r, arc]],
    [wf - arc, clear], [0, 0, [wf, r, arc]],
    [X(0.97), clear], [X(1), clear + 0.15],
    [X(1), belt - 0.18], [X(0.96), belt - 0.06], [X(p.wind), belt + 0.04],
    [X(Math.max(p.rear, 0.01)), belt + (t.style === 'muscle' ? 0.05 : 0.02)], [X(0), belt - 0.05],
  ];
  // Pickups: the body behind the cab forms the bed walls (cut down by a separate floor).
  const body = extrudeProfile(lowerPts, t.W);
  const glassW = t.W - 0.16;
  const cab = extrudeProfile([[X(p.wind), belt], [X(p.roofF), H - 0.04], [X(p.roofB), H - 0.04], [X(p.rear) + (t.style === 'van' || t.style === 'suv' || t.style === 'hatch' ? 0.03 : 0), belt]], glassW, 0.04);
  const roof = extrudeProfile([[X(p.roofF) + 0.04, H - 0.06], [X(p.roofF) - 0.02, H + 0.02], [X(p.roofB) + 0.02, H + 0.02], [X(p.roofB) - 0.04, H - 0.06]], glassW + 0.04, 0.03);
  // Round off the extrusions: tumblehome on the sides, narrower nose/tail, sloped greenhouse.
  const ss = THREE.MathUtils.smoothstep;
  const shape = (g, fn) => { const a = g.attributes.position; for (let i = 0; i < a.count; i++) a.setX(i, a.getX(i) * fn(a.getY(i), a.getZ(i))); g.computeVertexNormals(); };
  const ends = (z) => 1 - 0.07 * ss(Math.abs(z), L / 2 - 0.6, L / 2);
  shape(body, (y, z) => (1 - 0.05 * ss(y, belt - 0.35, belt + 0.05)) * ends(z));
  const glassTaper = (y, z) => (1 - 0.16 * ss(y, belt, H)) * ends(z);
  shape(cab, glassTaper); shape(roof, glassTaper);
  return { body, cab, roof, belt, wf, wr, clear };
}

// Returns { group, body, wheels: [{pivot, spin, front}], lights: {head, tail, bar} }.
export function createCarMesh(typeKey, color) {
  if (gltfCache[typeKey]) return createFromGltf(gltfCache[typeKey], typeKey, color);
  const t = CAR_TYPES[typeKey];
  if (!geoCache.has(typeKey)) geoCache.set(typeKey, buildGeometries(typeKey, t));
  const G = geoCache.get(typeKey);
  const group = new THREE.Group();
  const body = new THREE.Group();
  group.add(body);
  const pm = paint(color);
  const add = (geo, mat, parent = body) => { const m = new THREE.Mesh(geo, mat); m.castShadow = true; m.receiveShadow = true; parent.add(m); return m; };
  add(G.body, pm);
  add(G.cab, glassMat);
  add(G.roof, t.police ? paint('#111111') : pm);

  const L = t.L, W = t.W, belt = G.belt;
  // Grille, bumpers, lights.
  const box = (w, h, d, mat, x, y, z) => { const m = add(new THREE.BoxGeometry(w, h, d), mat); m.position.set(x, y, z); return m; };
  box(W * 0.5, 0.18, 0.06, darkMat, 0, belt - 0.32, L / 2 + 0.01);
  box(W - 0.1, 0.12, 0.1, t.style === 'muscle' ? chromeMat : darkMat, 0, G.clear + 0.12, L / 2 - 0.02);
  box(W - 0.1, 0.12, 0.1, darkMat, 0, G.clear + 0.12, -L / 2 + 0.02);
  const headMat = new THREE.MeshStandardMaterial({ color: '#ffffff', emissive: '#fff6dd', emissiveIntensity: 0.3 });
  const tailMat = new THREE.MeshStandardMaterial({ color: '#550000', emissive: '#ff1a1a', emissiveIntensity: 0.4 });
  for (const s of [-1, 1]) {
    box(0.36, 0.11, 0.06, headMat, s * (W / 2 - 0.3), belt - 0.22, L / 2 - 0.01);
    box(0.34, 0.1, 0.06, tailMat, s * (W / 2 - 0.25), belt - 0.15, -L / 2 + 0.01);
    box(0.06, 0.1, 0.18, darkMat, s * (W / 2 + 0.02), belt + 0.05, L * 0.12); // mirrors
  }
  if (t.style === 'pickup') { // open bed: dark floor covering the body top behind the cab
    box(W - 0.3, 0.05, L * 0.36, darkMat, 0, belt - 0.02, -L * 0.3);
  }
  let bar = null;
  if (t.police) {
    box(W * 1.002, 0.32, L * 0.36, paint('#111111'), 0, belt - 0.33, 0); // two-tone doors
    bar = { red: new THREE.MeshStandardMaterial({ color: '#600', emissive: '#ff0000', emissiveIntensity: 0 }), blue: new THREE.MeshStandardMaterial({ color: '#006', emissive: '#0040ff', emissiveIntensity: 0 }) };
    box(0.5, 0.12, 0.25, bar.red, 0.28, t.H + 0.08, -0.1);
    box(0.5, 0.12, 0.25, bar.blue, -0.28, t.H + 0.08, -0.1);
  }
  if (t.taxi) {
    const sign = box(0.7, 0.2, 0.25, new THREE.MeshStandardMaterial({ color: '#fff', emissive: '#ffd54f', emissiveIntensity: 0.6 }), 0, t.H + 0.12, -0.1);
    sign.castShadow = false;
  }
  // Interior visible in first person: dashboard and steering wheel (left-hand drive).
  box(W - 0.3, 0.2, 0.5, darkMat, 0, belt - 0.05, L * 0.16);
  const wheel = add(new THREE.TorusGeometry(0.17, 0.022, 6, 16), darkMat);
  wheel.position.set(0.38, belt - 0.02, L * 0.13); wheel.rotation.x = -0.45;

  const wheels = [];
  const tireGeo = new THREE.CylinderGeometry(t.wheelR, t.wheelR, 0.26, 18).rotateZ(Math.PI / 2);
  const rimGeo = new THREE.CylinderGeometry(t.wheelR * 0.62, t.wheelR * 0.62, 0.27, 10).rotateZ(Math.PI / 2);
  for (const [z, front] of [[G.wf, true], [G.wr, false]]) for (const s of [-1, 1]) {
    const pivot = new THREE.Group();
    pivot.position.set(s * (W / 2 - 0.16), t.wheelR, z);
    const spin = new THREE.Group();
    pivot.add(spin);
    add(tireGeo, tireMat, spin);
    add(rimGeo, rimMat, spin);
    group.add(pivot);
    wheels.push({ pivot, spin, front });
  }
  return { group, body, wheels, lights: { head: headMat, tail: tailMat, bar } };
}
