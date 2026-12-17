import * as THREE from 'three';
import { FACADE_W, FACADE_H } from './textures.js';

// Accumulates static geometry for one material so a whole city block becomes one draw call.
export class MeshBuilder {
  constructor() { this.pos = []; this.nrm = []; this.uv = []; this.idx = []; }

  quad(a, b, c, d, n, uvs) { // a,b,c,d counter-clockwise seen from the normal side
    const base = this.pos.length / 3;
    for (const p of [a, b, c, d]) this.pos.push(p[0], p[1], p[2]);
    for (let i = 0; i < 4; i++) this.nrm.push(n[0], n[1], n[2]);
    for (const t of uvs) this.uv.push(t[0], t[1]);
    this.idx.push(base, base + 1, base + 2, base, base + 2, base + 3);
  }

  // Four vertical walls of an axis-aligned box; UVs in facade tiles so windows keep real size.
  walls(x0, x1, y0, y1, z0, z1, uw = FACADE_W, vh = FACADE_H) {
    const v0 = y0 / vh, v1 = y1 / vh;
    const W = (x1 - x0) / uw, D = (z1 - z0) / uw;
    this.quad([x0, y0, z1], [x1, y0, z1], [x1, y1, z1], [x0, y1, z1], [0, 0, 1], [[0, v0], [W, v0], [W, v1], [0, v1]]);
    this.quad([x1, y0, z0], [x0, y0, z0], [x0, y1, z0], [x1, y1, z0], [0, 0, -1], [[0, v0], [W, v0], [W, v1], [0, v1]]);
    this.quad([x1, y0, z1], [x1, y0, z0], [x1, y1, z0], [x1, y1, z1], [1, 0, 0], [[0, v0], [D, v0], [D, v1], [0, v1]]);
    this.quad([x0, y0, z0], [x0, y0, z1], [x0, y1, z1], [x0, y1, z0], [-1, 0, 0], [[0, v0], [D, v0], [D, v1], [0, v1]]);
  }

  top(x0, x1, y, z0, z1, scale = 8) {
    this.quad([x0, y, z1], [x1, y, z1], [x1, y, z0], [x0, y, z0], [0, 1, 0],
      [[x0 / scale, z1 / scale], [x1 / scale, z1 / scale], [x1 / scale, z0 / scale], [x0 / scale, z0 / scale]]);
  }

  // Solid box with world-scaled UVs on every face (for props: walls, canopies, containers).
  box(x0, x1, y0, y1, z0, z1, scale = 4) {
    this.walls(x0, x1, y0, y1, z0, z1, scale, scale);
    this.top(x0, x1, y1, z0, z1, scale);
  }

  // Merge an arbitrary BufferGeometry transformed by a Matrix4.
  geometry(geo, matrix) {
    const g = geo.index ? geo.toNonIndexed() : geo.clone();
    g.applyMatrix4(matrix);
    const base = this.pos.length / 3;
    const p = g.attributes.position.array, n = g.attributes.normal.array, t = g.attributes.uv?.array;
    for (let i = 0; i < p.length; i++) { this.pos.push(p[i]); this.nrm.push(n[i]); }
    for (let i = 0; i < p.length / 3; i++) { this.uv.push(t ? t[i * 2] : 0, t ? t[i * 2 + 1] : 0); this.idx.push(base + i); }
  }

  build(material) {
    if (!this.idx.length) return null;
    const g = new THREE.BufferGeometry();
    g.setAttribute('position', new THREE.Float32BufferAttribute(this.pos, 3));
    g.setAttribute('normal', new THREE.Float32BufferAttribute(this.nrm, 3));
    g.setAttribute('uv', new THREE.Float32BufferAttribute(this.uv, 2));
    g.setIndex(this.idx);
    g.computeBoundingSphere();
    const m = new THREE.Mesh(g, material);
    m.castShadow = m.receiveShadow = true;
    return m;
  }
}

// One builder per material name, flushed into a group.
export class BuilderSet {
  constructor() { this.map = new Map(); }
  get(name) { let b = this.map.get(name); if (!b) this.map.set(name, (b = new MeshBuilder())); return b; }
  flush(materials, group) {
    for (const [name, b] of this.map) { const m = b.build(materials[name]); if (m) group.add(m); }
    this.map.clear();
  }
}
