import * as THREE from 'three';
import { CURB, HALF_CITY, HIGHWAY, HIGHWAY_W } from '../config.js';
import { photos } from './textures.js';

// Land around the city: the sea to the south with beaches, an island town joined by a bridge,
// the airport to the west and a lake to the north. Heights are analytic so physics (groundY)
// and the terrain mesh agree.
export const WATER_Y = -0.9;
export const coastZ = (x) => 1080 + 40 * Math.sin(x / 260) + 25 * Math.sin(x / 97 + 1);
export const ISLAND = { x: 450, z: 1800, r: 420 };
const islandR = (a) => ISLAND.r + 30 * Math.sin(3 * a) + 18 * Math.sin(5 * a + 1);
export const LAKE = { x: -150, z: -1080, r: 170 };
export const BRIDGE = { x: 450, w: 14, z0: 990, z1: 1450, up: 1100, down: 1340, deck: 8 };
export const AIRPORT = { x: -1060, w: 45, z0: -800, z1: 800, apron: [-1037, -905, -260, 260] };
const TOWN = { x: ISLAND.x, z: ISLAND.z, half: 160, block: 80, road: 14 };
const SEA_ROAD = { x: BRIDGE.x, z0: HIGHWAY + HIGHWAY_W / 2, z1: BRIDGE.z0 };   // highway -> bridge
const ISLE_ROAD = { x: BRIDGE.x, z0: BRIDGE.z1, z1: TOWN.z - TOWN.half };       // bridge -> town
const AIR_ROAD = { z: 0, x0: AIRPORT.apron[1] + 45, x1: -HIGHWAY - HIGHWAY_W / 2 }; // terminal -> highway

const clamp = (v, a, b) => Math.max(a, Math.min(b, v));
// signed distance inland from a shoreline (>0 on land)
const mainInland = (x, z) => coastZ(x) - z;
const islandInland = (x, z) => { const dx = x - ISLAND.x, dz = z - ISLAND.z; return islandR(Math.atan2(dz, dx)) - Math.hypot(dx, dz); };
// beach profile: flat land, 40 m of sand sloping into the water, then deeper water
const shore = (e) => (e > 40 ? 0 : e > 0 ? -(40 - e) * 0.02 : -0.8 + Math.max(-7.2, e * 0.06));

export function terrainY(x, z) {
  let h = 0;
  if (z > 850) h = Math.max(shore(mainInland(x, z)), shore(islandInland(x, z)));
  const ld = Math.hypot(x - LAKE.x, z - LAKE.z) - LAKE.r;
  if (ld < 30) h = Math.min(h, ld > 0 ? -0.3 * (1 - ld / 30) : -0.3 + Math.max(-3, ld * 0.05));
  return h;
}

// Bridge deck height (ramps at both ends) or null when (x, z) is not on it.
export function bridgeY(x, z) {
  const B = BRIDGE;
  if (Math.abs(x - B.x) > B.w / 2 + 0.6 || z < B.z0 || z > B.z1) return null;
  if (z < B.up) return B.deck * smooth((z - B.z0) / (B.up - B.z0));
  if (z > B.down) return B.deck * smooth((B.z1 - z) / (B.z1 - B.down));
  return B.deck;
}
const smooth = (t) => { t = clamp(t, 0, 1); return t * t * (3 - 2 * t); };

const inTown = (x, z) => Math.abs(x - TOWN.x) < TOWN.half + TOWN.road / 2 && Math.abs(z - TOWN.z) < TOWN.half + TOWN.road / 2;
function townY(x, z) { // blocks are raised sidewalks, roads at 0
  const f = (v) => (((v + TOWN.half) % TOWN.block) + TOWN.block) % TOWN.block;
  const road = (v) => v < TOWN.road / 2 || v > TOWN.block - TOWN.road / 2;
  return road(f(x - TOWN.x)) || road(f(z - TOWN.z)) ? 0 : CURB;
}

// Ground height outside the city grid.
export function regionY(x, z) {
  const b = bridgeY(x, z);
  if (b !== null) return b;
  if (inTown(x, z)) return townY(x, z);
  return terrainY(x, z);
}
export const inDeepWater = (x, z) => regionY(x, z) < WATER_Y - 1.1;

export function regionDistrict(x, z) {
  if (bridgeY(x, z) !== null) return 'bridge';
  if (Math.abs(x - AIRPORT.x) < 200 && Math.abs(z) < 900) return 'airport';
  if (inTown(x, z) || islandInland(x, z) > 0) return 'island';
  const h = terrainY(x, z);
  if (h < WATER_Y) return Math.hypot(x - LAKE.x, z - LAKE.z) < LAKE.r + 10 ? 'lake' : 'sea';
  if (z > 850 && h < 0) return 'beach';
  return null;
}

// Sand vs grass on the terrain (0..1).
const sandAt = (x, z) => {
  const m = z > 700 ? mainInland(x, z) : 1e3, i = z > 850 ? islandInland(x, z) : 1e3;
  const l = Math.hypot(x - LAKE.x, z - LAKE.z) - LAKE.r;
  return clamp(Math.max(1 - (m - 40) / 15, 1 - (i - 40) / 15, 1 - (l - 6) / 8), 0, 1);
};

// ---------------------------------------------------------------------------------------------
// ctx: { root, mats, col, rng, tree, streetLight, building, BuilderSet, map, carSpots, pickupSpots }
export function buildRegion(ctx) {
  const { root, mats, col, rng } = ctx;
  const updaters = [];

  // ----- terrain with beaches -----
  const S = 6000, N = 300;
  const geo = new THREE.PlaneGeometry(S, S, N, N).rotateX(-Math.PI / 2);
  const pos = geo.attributes.position, sand = new Float32Array(pos.count);
  for (let i = 0; i < pos.count; i++) {
    const x = pos.getX(i), z = pos.getZ(i);
    const city = Math.abs(x) < HALF_CITY && Math.abs(z) < HALF_CITY;
    pos.setY(i, city ? -0.03 : terrainY(x, z) - 0.03);
    sand[i] = city ? 0 : sandAt(x, z);
  }
  geo.setAttribute('sand', new THREE.BufferAttribute(sand, 1));
  geo.computeVertexNormals();
  geo.attributes.uv.array.forEach((v, i, a) => (a[i] = v * S / 8)); // one texture tile per 8 m
  const groundMat = mats.grass.clone();
  for (const k of ['map', 'normalMap']) if (groundMat[k]) { groundMat[k] = groundMat[k].clone(); groundMat[k].repeat.set(1, 1); }
  const sandTex = photos.coast_sand_01_diff ? new THREE.Texture(photos.coast_sand_01_diff) : null;
  if (sandTex) { sandTex.wrapS = sandTex.wrapT = THREE.RepeatWrapping; sandTex.colorSpace = THREE.SRGBColorSpace; sandTex.needsUpdate = true; }
  groundMat.onBeforeCompile = (sh) => {
    sh.uniforms.sandMap = { value: sandTex };
    sh.vertexShader = sh.vertexShader.replace('#include <common>', '#include <common>\nattribute float sand;\nvarying float vSand;\nvarying vec2 vSandUv;')
      .replace('#include <uv_vertex>', '#include <uv_vertex>\nvSand = sand;\nvSandUv = uv * 0.5;');
    sh.fragmentShader = sh.fragmentShader.replace('#include <common>', '#include <common>\nuniform sampler2D sandMap;\nvarying float vSand;\nvarying vec2 vSandUv;')
      .replace('#include <map_fragment>', `#include <map_fragment>
        vec3 sandC = ${sandTex ? 'texture2D(sandMap, vSandUv).rgb' : 'vec3(0.76, 0.68, 0.52)'};
        diffuseColor.rgb = mix(diffuseColor.rgb, sandC, smoothstep(0.0, 1.0, vSand));`);
  };
  groundMat.customProgramCacheKey = () => 'terrain-sand';
  const ground = new THREE.Mesh(geo, groundMat);
  ground.receiveShadow = true;
  root.add(ground);

  // ----- water (sea + lake) with scrolling normals -----
  const wn = photos.waternormals ? new THREE.Texture(photos.waternormals) : null;
  if (wn) { wn.wrapS = wn.wrapT = THREE.RepeatWrapping; wn.needsUpdate = true; wn.repeat.set(60, 40); }
  const waterMat = new THREE.MeshStandardMaterial({ color: '#1b4f63', roughness: 0.08, metalness: 0.2, normalMap: wn, normalScale: new THREE.Vector2(0.35, 0.35), transparent: true, opacity: 0.9 });
  const sea = new THREE.Mesh(new THREE.PlaneGeometry(9000, 6000).rotateX(-Math.PI / 2), waterMat);
  sea.position.set(0, WATER_Y, 900 + 3000);
  const lakeMat = waterMat.clone(); if (wn) { lakeMat.normalMap = wn.clone(); lakeMat.normalMap.repeat.set(3, 3); lakeMat.normalMap.needsUpdate = true; }
  lakeMat.color.set('#244f45');
  const lake = new THREE.Mesh(new THREE.CircleGeometry(LAKE.r + 6, 64).rotateX(-Math.PI / 2), lakeMat);
  lake.position.set(LAKE.x, -0.45, LAKE.z);
  root.add(sea, lake);
  ctx.map.water.push({ x: LAKE.x, z: LAKE.z, r: LAKE.r });
  updaters.push((dt, t) => { if (wn) { wn.offset.set(t * 0.004, t * 0.0025); lakeMat.normalMap?.offset.set(t * 0.01, -t * 0.006); } });

  const B = new ctx.BuilderSet();
  const grp = new THREE.Group(); root.add(grp);
  // Roads use the city road texture (one dash cycle per 8 m along the length).
  const roadMesh = (cx, cz, w, len, alongX) => {
    const g = new THREE.PlaneGeometry(w, len).rotateX(-Math.PI / 2);
    g.attributes.uv.array.forEach((v, i, a) => { if (i % 2) a[i] = v * (len / 8); });
    const m = new THREE.Mesh(g, mats.road);
    m.position.set(cx, 0.012, cz); if (alongX) m.rotation.y = Math.PI / 2;
    m.receiveShadow = true; grp.add(m);
  };
  roadMesh(SEA_ROAD.x, (SEA_ROAD.z0 + SEA_ROAD.z1) / 2, 14, SEA_ROAD.z1 - SEA_ROAD.z0, false);
  roadMesh(ISLE_ROAD.x, (ISLE_ROAD.z0 + ISLE_ROAD.z1) / 2, 14, ISLE_ROAD.z1 - ISLE_ROAD.z0, false);
  roadMesh((AIR_ROAD.x0 + AIR_ROAD.x1) / 2, AIR_ROAD.z, 14, AIR_ROAD.x1 - AIR_ROAD.x0, true);
  for (let z = SEA_ROAD.z0 + 30; z < SEA_ROAD.z1; z += 45) { ctx.streetLight(SEA_ROAD.x + 8, z, -Math.PI / 2); }
  for (let x = AIR_ROAD.x1 - 30; x > AIR_ROAD.x0; x -= 45) ctx.streetLight(x, AIR_ROAD.z - 8, 0);

  // ----- bridge -----
  {
    const b = BRIDGE, hw = b.w / 2, step = 5;
    const road = B.get('roadDeck'), side = B.get('bridgeSide'), rail = B.get('tank');
    for (let z = b.z0; z < b.z1; z += step) {
      const z1 = Math.min(b.z1, z + step), y0 = bridgeY(b.x, z), y1 = bridgeY(b.x, z1);
      road.quad([b.x - hw, y0 + 0.02, z], [b.x - hw, y1 + 0.02, z1], [b.x + hw, y1 + 0.02, z1], [b.x + hw, y0 + 0.02, z], [0, 1, 0],
        [[0, z / 8], [0, z1 / 8], [1, z1 / 8], [1, z / 8]]);
      const lo0 = Math.max(0, y0 - 1.6), lo1 = Math.max(0, y1 - 1.6);
      for (const s of [-1, 1]) { // deck edge girders and the parapet
        const x = b.x + s * hw;
        side.quad(s < 0 ? [x, lo0, z] : [x, lo1, z1], s < 0 ? [x, lo1, z1] : [x, lo0, z], s < 0 ? [x, y1 + 0.9, z1] : [x, y0 + 0.9, z], s < 0 ? [x, y0 + 0.9, z] : [x, y1 + 0.9, z1],
          [s, 0, 0], [[0, 0], [1, 0], [1, 0.3], [0, 0.3]]);
        rail.box(x - 0.12, x + 0.12, (y0 + y1) / 2 + 0.9, (y0 + y1) / 2 + 1.15, z, z1, 4);
      }
      side.quad([b.x + hw, lo0, z], [b.x + hw, lo1, z1], [b.x - hw, lo1, z1], [b.x - hw, lo0, z], [0, -1, 0], [[0, 0], [0, 1], [1, 1], [1, 0]]);
    }
    for (let z = b.up; z <= b.down; z += 30) for (const s of [-1, 1]) side.box(b.x + s * 4 - 1, b.x + s * 4 + 1, -9, b.deck - 1.6, z - 1, z + 1, 4);
    for (const s of [-1, 1]) col.addBox(b.x + s * (hw + 0.1) - 0.3, b.x + s * (hw + 0.1) + 0.3, b.z0 + 10, b.z1 - 10, 30);
    for (let z = b.z0 + 20; z < b.z1; z += 40) { ctx.streetLight(b.x - hw + 0.6, z, Math.PI / 2); ctx.streetLight(b.x + hw - 0.6, z + 20, -Math.PI / 2); }
  }

  // ----- island town: 4x4 blocks of low-rise houses -----
  {
    const T = TOWN, lines = [-2, -1, 0, 1, 2].map((k) => k * T.block);
    for (const a of lines) {
      roadMesh(T.x + a, T.z, T.road, T.half * 2 + T.road, false);
      roadMesh(T.x, T.z + a, T.road, T.half * 2 + T.road, true);
    }
    const kinds = ['pastel0', 'pastel1', 'pastel2', 'villa1', 'villa2', 'plaster1', 'plaster2', 'brick0'];
    for (let i = 0; i < 4; i++) for (let j = 0; j < 4; j++) {
      const x0 = T.x + lines[i] + T.road / 2, x1 = T.x + lines[i + 1] - T.road / 2;
      const z0 = T.z + lines[j] + T.road / 2, z1 = T.z + lines[j + 1] - T.road / 2;
      B.get('sidewalk').top(x0, x1, CURB, z0, z1, 8);
      B.get('concrete').walls(x0, x1, 0, CURB, z0, z1, 4, 4);
      const ix0 = x0 + 4, ix1 = x1 - 4, iz0 = z0 + 4, iz1 = z1 - 4;
      B.get('lawn').top(ix0, ix1, CURB + 0.004, iz0, iz1, 8);
      // houses along the four edges, lawn and trees inside
      const lots = [[ix0 + 1, ix0 + 13, iz0 + 1, iz0 + 15], [ix1 - 13, ix1 - 1, iz0 + 1, iz0 + 15], [ix0 + 1, ix0 + 13, iz1 - 15, iz1 - 1], [ix1 - 13, ix1 - 1, iz1 - 15, iz1 - 1],
        [(ix0 + ix1) / 2 - 7, (ix0 + ix1) / 2 + 7, iz0 + 1, iz0 + 13], [(ix0 + ix1) / 2 - 7, (ix0 + ix1) / 2 + 7, iz1 - 13, iz1 - 1]];
      for (const [a0, a1, b0, b1] of lots) if (rng() < 0.85) ctx.building(ctx.bctx(B), a0, a1, b0, b1, rng.range(5, 13), rng.pick(kinds));
      for (let k = 0; k < 4; k++) ctx.tree(rng.range(ix0 + 16, ix1 - 16), rng.range(iz0 + 16, iz1 - 16));
      for (const t of [0.25, 0.75]) { ctx.streetLight(x0 + 0.6, z0 + (z1 - z0) * t, -Math.PI / 2); ctx.streetLight(x1 - 0.6, z0 + (z1 - z0) * t, Math.PI / 2); }
      ctx.carSpots.push({ x: T.x + lines[i] + 5.6, z: (z0 + z1) / 2, h: Math.PI });
      ctx.map.blocks.push({ x0, z0, x1, z1, kind: 'residential' });
    }
    ctx.pickupSpots.push(new THREE.Vector3(T.x + 40, CURB, T.z + 40));
  }
  // palms-ish trees on the island and the mainland beach edge
  for (let k = 0; k < 260; k++) {
    const a = rng() * Math.PI * 2, r = rng.range(60, ISLAND.r - 50);
    const x = ISLAND.x + Math.cos(a) * r, z = ISLAND.z + Math.sin(a) * r;
    if (inTown(x, z) || islandInland(x, z) < 45 || Math.abs(x - ISLAND.x) < 10) continue;
    ctx.tree(x, z, true, rng.range(0.9, 1.4));
  }

  // ----- airport -----
  {
    const A = AIRPORT, hw = A.w / 2;
    B.get('runway').top(A.x - hw, A.x + hw, 0.02, A.z0, A.z1, 8);
    const [ax0, ax1, az0, az1] = A.apron;
    B.get('apron').top(ax0, ax1, 0.018, az0, az1, 8);
    for (const z of [-180, 180]) B.get('runway').top(A.x + hw - 2, ax0 + 2, 0.019, z - 12, z + 12, 8); // taxiways
    const paint = B.get('paint');
    for (let z = A.z0 + 60; z < A.z1 - 80; z += 50) paint.top(A.x - 0.45, A.x + 0.45, 0.07, z, z + 30, 8); // centre line
    for (const s of [-1, 1]) paint.top(A.x + s * (hw - 1.2) - 0.45, A.x + s * (hw - 1.2) + 0.45, 0.07, A.z0 + 5, A.z1 - 5, 8);
    for (const end of [A.z0 + 8, A.z1 - 38]) for (let k = 0; k < 12; k++) { // threshold bars
      const x = A.x - hw + 3 + k * 3.5 + (k >= 6 ? 3 : 0);
      paint.top(x, x + 1.8, 0.07, end, end + 30, 8);
    }
    const bctx = ctx.bctx(B);
    ctx.building(bctx, ax1, ax1 + 42, -150, 150, 16, 'glass0', { roofJunk: true }); // terminal
    ctx.building(bctx, ax1 + 2, ax1 + 40, -200, -152, 9, 'office1');
    ctx.building(bctx, ax0 + 30, ax0 + 85, 300, 352, 14, 'metal1', { roofJunk: false }); // hangars
    ctx.building(bctx, ax0 + 30, ax0 + 85, 372, 424, 14, 'metal2', { roofJunk: false });
    // control tower
    const tw = new THREE.Mesh(new THREE.CylinderGeometry(3, 3.6, 36, 16), mats.concrete);
    tw.position.set(ax1 + 25, 18, 230); tw.castShadow = true;
    const cab = new THREE.Mesh(new THREE.CylinderGeometry(6.5, 5, 6, 12), mats.glass1);
    cab.position.set(ax1 + 25, 39, 230);
    const cap = new THREE.Mesh(new THREE.CylinderGeometry(7, 7, 0.8, 12), mats.trim); cap.position.set(ax1 + 25, 42.4, 230);
    grp.add(tw, cab, cap); col.addCircle(ax1 + 25, 230, 3.6, 50);
    // runway edge lights glow at night
    const edge = new THREE.InstancedMesh(new THREE.BoxGeometry(0.4, 0.3, 0.4), mats.beacon, 2 * Math.ceil((A.z1 - A.z0) / 60) + 2);
    let n = 0; const M = new THREE.Matrix4();
    for (let z = A.z0; z <= A.z1; z += 60) for (const s of [-1, 1]) edge.setMatrixAt(n++, M.makeTranslation(A.x + s * (hw + 1.5), 0.15, z));
    edge.count = n; grp.add(edge);
    // parked airliners at the apron
    for (const [z, h] of [[-90, Math.PI / 2], [-10, Math.PI / 2], [70, Math.PI / 2]]) {
      const p = airliner(rng);
      p.position.set(ax1 - 30, 0, z); p.rotation.y = h + Math.PI; grp.add(p);
      col.addBox(ax1 - 50, ax1 - 10, z - 2.2, z + 2.2, 8); col.addBox(ax1 - 33, ax1 - 27, z - 16, z + 16, 4);
    }
    ctx.carSpots.push({ x: AIR_ROAD.x0 + 20, z: AIR_ROAD.z + 5.6, h: Math.PI / 2 }, { x: AIR_ROAD.x0 + 40, z: AIR_ROAD.z - 5.6, h: -Math.PI / 2 });
    ctx.pickupSpots.push(new THREE.Vector3(ax1 - 10, 0, 180));
    // one airliner that lands, rolls out and takes off again
    const plane = airliner(rng); grp.add(plane);
    const CYC = 150, TD = A.z0 + 100;
    updaters.push((dt, t) => {
      const u = t % CYC;
      let z, y = 0, pitch = 0;
      if (u < 40) { const k = u / 40; z = -3200 + k * (TD + 3200); y = 160 * (1 - k); pitch = -0.05; } // approach from the north
      else if (u < 62) { const k = (u - 40) / 22; z = TD + 500 * (1 - (1 - k) * (1 - k)); } // roll-out
      else if (u < 75) z = TD + 500; // hold
      else { const d = 1.5 * (u - 75) ** 2; z = TD + 500 + d; if (d > 600) { y = (d - 600) * 0.2; pitch = -0.15; } } // take-off run, climb out over the sea
      plane.position.set(A.x, y, z);
      plane.rotation.set(pitch, 0, 0);
      plane.visible = z < 5000;
    });
  }

  const bridgeSide = mats.concrete.clone(); bridgeSide.side = THREE.DoubleSide;
  B.flush(Object.assign(Object.create(mats), { roadDeck: mats.road, runway: runwayMat(mats), apron: mats.concrete, bridgeSide }), grp);
  return { update: (dt, t) => updaters.forEach((f) => f(dt, t)) };
}

let _runway = null;
function runwayMat(mats) {
  if (_runway) return _runway;
  _runway = mats.asphalt.clone(); _runway.color = new THREE.Color('#6f6f72');
  return _runway;
}

// Simple procedural airliner: fuselage, wings, tail, engines. Nose points to +z.
function airliner(rng) {
  const g = new THREE.Group();
  const white = new THREE.MeshStandardMaterial({ color: '#f2f3f5', roughness: 0.35, metalness: 0.2 });
  const livery = new THREE.MeshStandardMaterial({ color: rng.pick(['#1d4e89', '#b3202a', '#0f7a5c', '#d98e04']), roughness: 0.4 });
  const dark = new THREE.MeshStandardMaterial({ color: '#2b2f36', roughness: 0.5, metalness: 0.5 });
  const glass = new THREE.MeshStandardMaterial({ color: '#111820', roughness: 0.1, metalness: 0.6 });
  const add = (geo, mat, x, y, z, rx = 0, ry = 0, rz = 0) => { const m = new THREE.Mesh(geo, mat); m.position.set(x, y, z); m.rotation.set(rx, ry, rz); m.castShadow = true; g.add(m); return m; };
  add(new THREE.CylinderGeometry(2, 2, 30, 20), white, 0, 3.4, 0, Math.PI / 2);
  add(new THREE.SphereGeometry(2, 20, 12, 0, Math.PI * 2, 0, Math.PI / 2).scale(1, 2.2, 1), white, 0, 3.4, 15, Math.PI / 2);
  add(new THREE.ConeGeometry(2, 8, 20), white, 0, 3.9, -19, -Math.PI / 2 - 0.08);
  add(new THREE.BoxGeometry(0.2, 0.7, 26), livery, 1.98, 3.7, 0); add(new THREE.BoxGeometry(0.2, 0.7, 26), livery, -1.98, 3.7, 0);
  add(new THREE.BoxGeometry(3.2, 0.5, 1.2), glass, 0, 4.4, 17.4, -0.4);
  const wing = new THREE.BoxGeometry(17, 0.35, 4.5).translate(8.5, 0, 0);
  add(wing, white, 1.5, 2.4, 1, 0, -0.45, 0.06); add(wing, white, -1.5, 2.4, 1, 0, Math.PI + 0.45, -0.06);
  const tail = new THREE.BoxGeometry(6, 0.25, 2.5).translate(3, 0, 0);
  add(tail, white, 0.5, 4.4, -19.5, 0, -0.5, 0); add(tail, white, -0.5, 4.4, -19.5, 0, Math.PI + 0.5, 0);
  add(new THREE.BoxGeometry(0.35, 7, 4).translate(0, 3.5, 0), livery, 0, 5, -20.5, -0.5);
  for (const s of [-1, 1]) add(new THREE.CylinderGeometry(1.1, 0.9, 4.5, 16), dark, s * 6, 1.6, 3.3, Math.PI / 2);
  for (const [x, z] of [[0, 12], [-2.2, -1], [2.2, -1]]) add(new THREE.CylinderGeometry(0.5, 0.5, 0.4, 10), dark, x, 0.5, z, 0, 0, Math.PI / 2);
  return g;
}

// Minimap layer for the region (drawn before the city).
export function drawRegion(g, X, PPM) {
  const R = (x0, z0, x1, z1, c) => { g.fillStyle = c; g.fillRect(X(x0), X(z0), (x1 - x0) * PPM, (z1 - z0) * PPM); };
  g.fillStyle = '#2f6d93'; g.beginPath(); g.moveTo(X(-3000), X(3000));
  for (let x = -3000; x <= 3000; x += 20) g.lineTo(X(x), X(coastZ(x) + 8));
  g.lineTo(X(3000), X(3000)); g.closePath(); g.fill();
  g.fillStyle = '#d8c48f'; g.beginPath();
  for (let a = 0; a <= Math.PI * 2 + 0.01; a += 0.05) { const r = islandR(a); g.lineTo(X(ISLAND.x + Math.cos(a) * r), X(ISLAND.z + Math.sin(a) * r)); }
  g.fill();
  g.fillStyle = '#3d5233'; g.beginPath();
  for (let a = 0; a <= Math.PI * 2 + 0.01; a += 0.05) { const r = islandR(a) - 40; g.lineTo(X(ISLAND.x + Math.cos(a) * r), X(ISLAND.z + Math.sin(a) * r)); }
  g.fill();
  g.fillStyle = '#2f6d93'; g.beginPath(); g.arc(X(LAKE.x), X(LAKE.z), LAKE.r * PPM, 0, 7); g.fill();
  const road = '#8b8f94';
  R(BRIDGE.x - 7, SEA_ROAD.z0, BRIDGE.x + 7, ISLE_ROAD.z1, road);
  R(AIR_ROAD.x0, -7, AIR_ROAD.x1, 7, road);
  R(TOWN.x - TOWN.half - 7, TOWN.z - TOWN.half - 7, TOWN.x + TOWN.half + 7, TOWN.z + TOWN.half + 7, road);
  const A = AIRPORT; R(A.x - A.w / 2, A.z0, A.x + A.w / 2, A.z1, '#55585c');
  R(A.apron[0], A.apron[2], A.apron[1], A.apron[3], '#9a9890');
  R(A.apron[1], -150, A.apron[1] + 42, 150, '#c9ccd2');
}
